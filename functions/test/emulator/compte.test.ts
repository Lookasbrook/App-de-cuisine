import { getAuth } from "firebase-admin/auth";
import { getStorage } from "firebase-admin/storage";
import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { deleteAccount, deleteLogin } from "../../src/supprimerCompte.js";
import { closeSessions } from "./session.js";
import { BUCKET, adminDb, clearFirestore } from "./setup.js";

const USER = "demo-utilisateur";
const OTHER = "seed-ressource-senegal";
const db = adminDb();
const bucket = getStorage().bucket(BUCKET);
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

describe("supprimerCompte", () => {
  it("efface ce qui appartient à la personne, garde les recettes et les signalements sans son uid", async () => {
    await db.doc(`users/${USER}/cuisine/articles`).set({ articles: { oeuf: { zone: "frigo" } } });
    await db.doc(`users/${USER}/cuisine/config`).set({ equipement: ["four"] });
    await db.doc(`candidatures/${USER}`).set({ nom: "U", statut: "refusee", auteurId: USER });
    await db.doc(`quotas/${USER}_analyserPhoto_2026-12-21`).set({ n: 3 });
    await db.doc(`quotas/${OTHER}_analyserPhoto_2026-12-21`).set({ n: 1 });
    const report = await db.collection("signalements").add({ recetteId: "yassa-poulet", message: "Trop salé.", auteurId: USER, statut: "nouveau" });
    await db.doc("cuisines/senegal").update({ ressourcesIds: [OTHER, USER] });
    await db.doc("recettes/yassa-poulet").update({ validee_par: USER });
    await bucket.file(`photos/${USER}/frigo.jpg`).save(Buffer.from("image"));
    await bucket.file(`photos/${OTHER}/frigo.jpg`).save(Buffer.from("image"));
    const deletedLogins: string[] = [];

    expect(await deleteAccount({ db, bucket: () => bucket, deleteLogin: async (uid) => void deletedLogins.push(uid) }, USER))
      .toEqual({ supprime: true });

    for (const path of [`users/${USER}`, `users/${USER}/cuisine/articles`, `users/${USER}/cuisine/config`, `candidatures/${USER}`]) {
      expect((await db.doc(path).get()).exists, path).toBe(false);
    }
    expect((await bucket.file(`photos/${USER}/frigo.jpg`).exists())[0]).toBe(false);
    expect(deletedLogins).toEqual([USER]);
    // What belongs to others or to the cuisine stays.
    expect((await report.get()).data()).toEqual({ recetteId: "yassa-poulet", message: "Trop salé.", statut: "nouveau" });
    expect((await db.doc("cuisines/senegal").get()).get("ressourcesIds")).toEqual([OTHER]);
    expect((await db.doc("recettes/yassa-poulet").get()).data()).toMatchObject({ statut: "validee", validee_par: null });
    expect((await db.doc(`users/${OTHER}`).get()).exists).toBe(true);
    expect((await db.doc(`quotas/${OTHER}_analyserPhoto_2026-12-21`).get()).exists).toBe(true);
    // Today's quota stays until its TTL: deleting the account must not reset it.
    expect((await db.doc(`quotas/${USER}_analyserPhoto_2026-12-21`).get()).exists).toBe(true);
    expect((await bucket.file(`photos/${OTHER}/frigo.jpg`).exists())[0]).toBe(true);
  });

  it("retire l'uid des contributions envoyées ou traitées, et des notes approuvées", async () => {
    await db.doc("contributions/envoyee").set({ type: "recette", auteurId: USER, statut: "en_attente" });
    await db.doc("contributions/traitee").set({ type: "note", auteurId: OTHER, traiteePar: USER, statut: "approuvee" });
    await db.doc("recettes/yassa-poulet/notes/n1").set({ texte: "Émince finement.", auteurId: OTHER, approuveePar: USER });
    await deleteAccount({ db, bucket: () => bucket, deleteLogin: async () => {} }, USER);
    expect((await db.doc("contributions/envoyee").get()).get("auteurId")).toBeNull();
    expect((await db.doc("contributions/traitee").get()).data()).toMatchObject({ auteurId: OTHER, traiteePar: null });
    expect((await db.doc("recettes/yassa-poulet/notes/n1").get()).data()).toMatchObject({ auteurId: OTHER, approuveePar: null });
  });

  it("efface les notes en étoiles de la personne, sur toutes les recettes, et garde celles des autres", async () => {
    for (const recipe of ["yassa-poulet", "crepes"]) await db.doc(`recettes/${recipe}/avis/${USER}`).set({ note: 5 });
    await db.doc(`recettes/yassa-poulet/avis/${OTHER}`).set({ note: 3 });
    await deleteAccount({ db, bucket: () => bucket, deleteLogin: async () => {} }, USER);
    for (const recipe of ["yassa-poulet", "crepes"]) {
      expect((await db.doc(`recettes/${recipe}/avis/${USER}`).get()).exists, recipe).toBe(false);
    }
    expect((await db.doc(`recettes/yassa-poulet/avis/${OTHER}`).get()).get("note")).toBe(3);
  });

  it("un compte sans données se supprime aussi", async () => {
    const deletedLogins: string[] = [];
    await deleteAccount({ db, bucket: () => bucket, deleteLogin: async (uid) => void deletedLogins.push(uid) }, "nouveau-venu");
    expect(deletedLogins).toEqual(["nouveau-venu"]);
  });
  it("supprimer deux fois réussit : la réponse a pu se perdre la première fois", async () => {
    const { uid } = await getAuth().createUser({});
    await deleteLogin(uid);
    await expect(deleteLogin(uid)).resolves.toBeUndefined();
  });
});
