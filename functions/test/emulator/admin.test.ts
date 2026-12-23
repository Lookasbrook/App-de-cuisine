import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { readDashboard, setAgent } from "../../src/admin.js";
import { consumeQuota } from "../../src/quota.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { processApplication } from "../../src/traiterCandidature.js";
import { closeSessions, session } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const [USER, ADMIN, SENEGAL] = ["demo-utilisateur", "demo-admin", "seed-ressource-senegal"];
const db = adminDb();
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

const journal = async () => (await db.collection("journalAdmin").get()).docs.map((d) => d.data());

describe("lireTableauAdmin", () => {
  it("compte candidatures, signalements, recettes, comptes et appels IA", async () => {
    await db.doc(`candidatures/${USER}`).set({ nom: "Awa", pays: "Mali", cuisine: "Malienne", exempleDePlat: "x", statut: "nouvelle", auteurId: USER });
    await db.doc("candidatures/vieille").set({ nom: "B", statut: "refusee" });
    const recipe = (await db.collection("recettes").where("cuisineId", "==", "senegal").limit(1).get()).docs[0]!;
    await db.collection("signalements").add({ cuisineId: "senegal", recetteId: recipe.id, statut: "nouveau" });
    await db.collection("signalements").add({ cuisineId: "senegal", recetteId: recipe.id, statut: "resolu" });
    await db.doc("recettes/essai").set({ cuisineId: "senegal", statut: "brouillon", titre: "Essai" });
    await consumeQuota(db, USER, "analyserPhoto");

    const all = (await db.collection("recettes").get()).docs;
    const board = await readDashboard(db, ADMIN);
    expect(board).toMatchObject({ candidatures: 1, signalements: 1, comptes: 4, brouillons: all.filter((d) => d.get("statut") === "brouillon").length });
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
    expect(await journal()).toEqual([expect.objectContaining({ action: "accepter_candidature", cible: USER, details: { nom: "Awa", cuisineId: "senegal", nouvelle: false } })]);
    await db.doc("candidatures/autre").set({ nom: "Bob", statut: "nouvelle", auteurId: "autre" });
    await processApplication(db, ADMIN, { candidatureId: "autre", decision: "refuser" });
    expect((await journal()).map((l) => l.action).sort()).toEqual(["accepter_candidature", "refuser_candidature"]);
  });
});
