import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { FieldValue } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import { doc, getDoc } from "firebase/firestore";
import { changeCook, readDashboard, setAgent, setCuisineVisible } from "../../src/admin.js";
import { consumeQuota } from "../../src/quota.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { deleteAccount } from "../../src/supprimerCompte.js";
import { processApplication } from "../../src/traiterCandidature.js";
import { closeSessions, session } from "./session.js";
import { BUCKET, adminDb, clearFirestore } from "./setup.js";

const [USER, ADMIN, SENEGAL, QUEBEC_COOK] = ["demo-utilisateur", "demo-admin", "seed-ressource-senegal", "seed-ressource-quebec"];
const db = adminDb();
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

const journal = async () => (await db.collection("journalAdmin").get()).docs.map((d) => d.data());

describe("lireTableauAdmin", () => {
  it("compte candidatures, contributions à approuver, signalements, recettes, comptes et appels IA", async () => {
    await db.doc(`candidatures/${USER}`).set({ nom: "Awa", pays: "Mali", cuisine: "Malienne", exempleDePlat: "x", statut: "nouvelle", auteurId: USER });
    await db.doc("candidatures/vieille").set({ nom: "B", statut: "refusee" });
    await db.collection("contributions").add({ type: "note", statut: "en_attente", auteurId: QUEBEC_COOK });
    await db.collection("contributions").add({ type: "note", statut: "approuvee", auteurId: QUEBEC_COOK });
    const recipe = (await db.collection("recettes").where("cuisineId", "==", "senegal").limit(1).get()).docs[0]!;
    await db.collection("signalements").add({ cuisineId: "senegal", recetteId: recipe.id, statut: "nouveau" });
    await db.collection("signalements").add({ cuisineId: "senegal", recetteId: recipe.id, statut: "resolu" });
    await db.doc("recettes/essai").set({ cuisineId: "senegal", statut: "brouillon", titre: "Essai" });
    await consumeQuota(db, USER, "analyserPhoto");

    const all = (await db.collection("recettes").get()).docs;
    const board = await readDashboard(db, ADMIN);
    expect(board).toMatchObject({ candidatures: 1, aApprouver: 1, signalements: 1, comptes: 4, brouillons: all.filter((d) => d.get("statut") === "brouillon").length });
    expect(board.validees).toBe(all.filter((d) => d.get("statut") === "validee").length);
    expect(board.ia).toMatchObject({ agentActif: true, aujourdhui: 1, hier: 0 });
    const senegal = board.cuisines.find((c) => c.id === "senegal")!;
    expect(senegal).toMatchObject({ signalements: 1, brouillons: 1, ressources: 1, actif: true });
    expect(senegal.validees).toBe(all.filter((d) => d.get("cuisineId") === "senegal" && d.get("statut") === "validee").length);
  });
  it("réservé à l'admin, y compris depuis l'app", async () => {
    for (const uid of [USER, SENEGAL]) await expect(readDashboard(db, uid)).rejects.toMatchObject({ code: "permission-denied" });
    await expect((await session("utilisateur@demo.test")).call("lireTableauAdmin", {})).rejects.toMatchObject({ code: "functions/permission-denied" });
    await expect((await session(null)).call("lireTableauAdmin", {})).rejects.toMatchObject({ code: "functions/unauthenticated" });
    const board = (await (await session("admin@demo.test")).call("lireTableauAdmin", {})) as { comptes: number };
    expect(board.comptes).toBe(4);
  });
});

describe("reglerAgent", () => {
  it("couper l'agent arrête le prochain appel IA, et l'action est au journal", async () => {
    const state = await setAgent(db, ADMIN, { agentActif: false });
    expect(state.agentActif).toBe(false);
    await expect(consumeQuota(db, USER, "analyserPhoto")).rejects.toMatchObject({ details: { raison: "agent_coupe" } });
    // Ceiling 4: a day-old account shares half of it, so its third call is refused.
    await setAgent(db, ADMIN, { agentActif: true, plafondIaParJour: 4 });
    await consumeQuota(db, USER, "analyserPhoto");
    await consumeQuota(db, USER, "analyserPhoto");
    await expect(consumeQuota(db, USER, "analyserPhoto")).rejects.toMatchObject({ details: { raison: "agent_coupe" } });
    const lines = await journal();
    expect(lines).toHaveLength(2);
    expect(lines.map((l) => l.details.apres)).toEqual(expect.arrayContaining([{ agentActif: false }, { agentActif: true, plafondIaParJour: 4 }]));
    expect(lines[0]).toMatchObject({ action: "regler_agent", auteurId: ADMIN, auteurNom: "Admin démo" });
    expect((await readDashboard(db, ADMIN)).journal).toHaveLength(2);
  });
  it("refuse les valeurs hors bornes et les non-admins", async () => {
    for (const bad of [{}, { agentActif: "non" }, { plafondIaParJour: -1 }, { plafondIaParJour: 1.5 }, { plafondIaParJour: 100_001 }, null]) {
      await expect(setAgent(db, ADMIN, bad)).rejects.toMatchObject({ code: "invalid-argument" });
    }
    await expect(setAgent(db, SENEGAL, { agentActif: false })).rejects.toMatchObject({ code: "permission-denied" });
    await expect((await session("utilisateur@demo.test")).call("reglerAgent", { agentActif: false })).rejects.toMatchObject({ code: "functions/permission-denied" });
    expect((await db.doc("config/app").get()).get("agentActif")).not.toBe(false);
    expect(await journal()).toHaveLength(0);
  });
});

describe("traiterCandidature au journal", () => {
  it("accepter et refuser laissent chacun une ligne", async () => {
    await db.doc(`candidatures/${USER}`).set({ nom: "Awa", statut: "nouvelle", auteurId: USER });
    await processApplication(db, ADMIN, { candidatureId: USER, decision: "accepter", cuisineId: "senegal" });
    expect(await journal()).toEqual([expect.objectContaining({ action: "accepter_candidature", cible: USER, details: { nom: "Awa", cuisineId: "senegal", nouvelle: false, affichee: false } })]);
    await db.doc("candidatures/autre").set({ nom: "Bob", statut: "nouvelle", auteurId: "autre" });
    await processApplication(db, ADMIN, { candidatureId: "autre", decision: "refuser" });
    expect((await journal()).map((l) => l.action).sort()).toEqual(["accepter_candidature", "refuser_candidature"]);
  });
});

describe("modifierCuisine", () => {
  it("masquer puis afficher, au journal ; une cuisine sans cuisinière ne s'affiche pas", async () => {
    expect(await setCuisineVisible(db, ADMIN, { cuisineId: "senegal", actif: false })).toEqual({ cuisineId: "senegal", actif: false });
    expect((await db.doc("cuisines/senegal").get()).get("actif")).toBe(false);
    await setCuisineVisible(db, ADMIN, { cuisineId: "senegal", actif: true });
    expect((await journal()).map((l) => l.action).sort()).toEqual(["afficher_cuisine", "masquer_cuisine"]);
    await db.doc("cuisines/vide").set({ nom: "Vide", actif: false, ressourcesIds: [] });
    await expect(setCuisineVisible(db, ADMIN, { cuisineId: "vide", actif: true })).rejects.toMatchObject({ code: "failed-precondition" });
    await expect(setCuisineVisible(db, ADMIN, { cuisineId: "mars", actif: true })).rejects.toMatchObject({ code: "not-found" });
    await expect(setCuisineVisible(db, ADMIN, { cuisineId: "senegal", actif: "oui" })).rejects.toMatchObject({ code: "invalid-argument" });
    await expect(setCuisineVisible(db, SENEGAL, { cuisineId: "senegal", actif: false })).rejects.toMatchObject({ code: "permission-denied" });
  });
});

describe("changerRessource", () => {
  const byEmail = async (email: string) => (email === "utilisateur@demo.test" ? { uid: USER, verified: true } : null);

  it("ajouter par courriel ouvre les brouillons de la cuisine ; retirer les ferme tout de suite", async () => {
    const draft = (await db.collection("recettes").where("cuisineId", "==", "senegal").limit(1).get()).docs[0]!;
    await draft.ref.update({ statut: "brouillon", validee_par: null, validee_par_nom: null });
    const user = await session("utilisateur@demo.test");
    const readDraft = () => getDoc(doc(user.store, "recettes", draft.id));
    await expect(readDraft()).rejects.toMatchObject({ code: "permission-denied" });

    await changeCook(db, ADMIN, { cuisineId: "senegal", action: "ajouter", courriel: " Utilisateur@Demo.test " }, byEmail);
    expect((await db.doc(`users/${USER}`).get()).get("roles.ressource")).toEqual(["senegal"]);
    expect((await db.doc("cuisines/senegal").get()).get("ressourcesIds")).toContain(USER);
    expect((await readDraft()).exists()).toBe(true);
    const board = await readDashboard(db, ADMIN);
    expect(board.cuisines.find((c) => c.id === "senegal")!.personnes).toEqual(
      expect.arrayContaining([{ uid: USER, nom: "Utilisateur démo" }, { uid: SENEGAL, nom: "Ressource Sénégal démo" }]),
    );

    await changeCook(db, ADMIN, { cuisineId: "senegal", action: "retirer", uid: USER });
    expect((await db.doc(`users/${USER}`).get()).get("roles.ressource")).toEqual([]);
    await expect(readDraft()).rejects.toMatchObject({ code: "permission-denied" });
    const lines = await journal();
    expect(lines.map((l) => l.action).sort()).toEqual(["ajouter_ressource", "retirer_ressource"]);
    expect(lines[0]).toMatchObject({ personneId: USER, details: { nom: "Utilisateur démo", cuisine: "Sénégal" } });
  });

  it("refuse : dernière cuisinière d'une cuisine visible, doublon, compte inconnu ou sans profil, non-admin", async () => {
    await expect(changeCook(db, ADMIN, { cuisineId: "senegal", action: "retirer", uid: SENEGAL })).rejects.toMatchObject({ code: "failed-precondition" });
    await setCuisineVisible(db, ADMIN, { cuisineId: "senegal", actif: false });
    await changeCook(db, ADMIN, { cuisineId: "senegal", action: "retirer", uid: SENEGAL });
    await changeCook(db, ADMIN, { cuisineId: "senegal", action: "ajouter", courriel: "utilisateur@demo.test" }, byEmail);
    await expect(changeCook(db, ADMIN, { cuisineId: "senegal", action: "ajouter", courriel: "utilisateur@demo.test" }, byEmail)).rejects.toMatchObject({ code: "failed-precondition" });
    await expect(changeCook(db, ADMIN, { cuisineId: "senegal", action: "ajouter", courriel: "personne@demo.test" }, byEmail)).rejects.toMatchObject({ code: "not-found" });
    await expect(changeCook(db, ADMIN, { cuisineId: "senegal", action: "ajouter", courriel: "fantome@demo.test" }, async () => ({ uid: "sans-profil", verified: true }))).rejects.toMatchObject({ code: "not-found" });
    await expect(changeCook(db, ADMIN, { cuisineId: "senegal", action: "retirer", uid: QUEBEC_COOK })).rejects.toMatchObject({ code: "not-found" });
    // Anyone can sign up with someone else's address: an unverified one is refused.
    await expect(changeCook(db, ADMIN, { cuisineId: "quebec", action: "ajouter", courriel: "x@demo.test" }, async () => ({ uid: USER, verified: false }))).rejects.toMatchObject({ code: "failed-precondition" });
    expect((await db.doc(`users/${USER}`).get()).get("roles.ressource")).toEqual(["senegal"]);
    for (const bad of [{ cuisineId: "senegal", action: "nommer", uid: USER }, { cuisineId: "senegal", action: "ajouter", courriel: "pas-un-courriel" }, { cuisineId: "a/b", action: "retirer", uid: USER }]) {
      await expect(changeCook(db, ADMIN, bad, byEmail)).rejects.toMatchObject({ code: "invalid-argument" });
    }
    await expect(changeCook(db, SENEGAL, { cuisineId: "senegal", action: "retirer", uid: USER })).rejects.toMatchObject({ code: "permission-denied" });
    await expect((await session("senegal@demo.test")).call("changerRessource", { cuisineId: "senegal", action: "retirer", uid: USER })).rejects.toMatchObject({ code: "functions/permission-denied" });
  });

  it("par l'app, l'admin trouve le compte dans Auth par son courriel", async () => {
    const admin = await session("admin@demo.test");
    await admin.call("changerRessource", { cuisineId: "quebec", action: "ajouter", courriel: "utilisateur@demo.test" });
    expect((await db.doc(`users/${USER}`).get()).get("roles.ressource")).toEqual(["quebec"]);
    await expect(admin.call("changerRessource", { cuisineId: "quebec", action: "ajouter", courriel: "inconnu@demo.test" })).rejects.toMatchObject({ code: "functions/not-found" });
  });
});

describe("dérives et cuisine sans cuisinière", () => {
  it("un uid sans profil, ou d'un seul côté, se retire quand même ; aucun profil n'est créé", async () => {
    await db.doc("cuisines/quebec").update({ ressourcesIds: FieldValue.arrayUnion("fantome") });
    await changeCook(db, ADMIN, { cuisineId: "quebec", action: "retirer", uid: "fantome" });
    expect((await db.doc("cuisines/quebec").get()).get("ressourcesIds")).not.toContain("fantome");
    expect((await db.doc("users/fantome").get()).exists).toBe(false);
    await db.doc(`users/${USER}`).update({ "roles.ressource": ["quebec"] });
    await changeCook(db, ADMIN, { cuisineId: "quebec", action: "retirer", uid: USER });
    expect((await db.doc(`users/${USER}`).get()).get("roles.ressource")).toEqual([]);
  });
  it("la seule cuisinière supprime son compte : la cuisine se masque, au journal sans son nom", async () => {
    await deleteAccount({ db, bucket: () => getStorage().bucket(BUCKET), deleteLogin: async () => {} }, SENEGAL);
    expect((await db.doc("cuisines/senegal").get()).data()).toMatchObject({ actif: false, ressourcesIds: [] });
    expect((await readDashboard(db, ADMIN)).cuisines.find((c) => c.id === "senegal")!.actif).toBe(false);
    const lines = await journal();
    expect(lines).toEqual([expect.objectContaining({ action: "masquer_cuisine", cible: "senegal", auteurNom: "Automatique" })]);
    expect(JSON.stringify(lines)).not.toContain(SENEGAL);
  });
  it("accepter une candidature n'affiche pas une cuisine que l'admin a masquée", async () => {
    await setCuisineVisible(db, ADMIN, { cuisineId: "senegal", actif: false });
    await db.doc(`candidatures/${USER}`).set({ nom: "Awa", statut: "nouvelle", auteurId: USER });
    await processApplication(db, ADMIN, { candidatureId: USER, decision: "accepter", cuisineId: "senegal" });
    expect((await db.doc("cuisines/senegal").get()).get("actif")).toBe(false);
  });
});

describe("supprimerCompte et journal", () => {
  it("une ligne d'avant personneId est retrouvée par sa cible", async () => {
    await db.collection("journalAdmin").add({ action: "refuser_candidature", cible: USER, details: { nom: "Awa" }, auteurId: ADMIN, auteurNom: "Admin démo" });
    await deleteAccount({ db, bucket: () => getStorage().bucket(BUCKET), deleteLogin: async () => {} }, USER);
    expect(await journal()).toEqual([expect.objectContaining({ cible: "", details: { nom: "Compte supprimé" } })]);
  });
  it("les lignes sur la personne et par elle restent, sans son nom ni son uid", async () => {
    await db.doc(`candidatures/${USER}`).set({ nom: "Awa", statut: "nouvelle", auteurId: USER });
    await processApplication(db, ADMIN, { candidatureId: USER, decision: "refuser" });
    await setAgent(db, ADMIN, { agentActif: true });
    await deleteAccount({ db, bucket: () => getStorage().bucket(BUCKET), deleteLogin: async () => {} }, USER);
    await deleteAccount({ db, bucket: () => getStorage().bucket(BUCKET), deleteLogin: async () => {} }, ADMIN);
    const lines = await journal();
    expect(lines).toHaveLength(2);
    expect(JSON.stringify(lines)).not.toContain(USER);
    expect(JSON.stringify(lines)).not.toContain("Awa");
    expect(JSON.stringify(lines)).not.toContain(ADMIN);
    expect(lines.find((l) => l.action === "refuser_candidature")).toMatchObject({ cible: "", details: { nom: "Compte supprimé" } });
  });
});
