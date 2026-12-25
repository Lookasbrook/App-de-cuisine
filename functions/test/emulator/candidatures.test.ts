import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { processApplication } from "../../src/traiterCandidature.js";
import { closeSessions, session } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const USER = "demo-utilisateur";
const db = adminDb();
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

describe("traiterCandidature", () => {
  const apply = () => db.doc(`candidatures/${USER}`).set({ nom: "Awa", pays: "Mali", cuisine: "Malienne", exempleDePlat: "Tiguadèguèna", statut: "nouvelle", auteurId: USER });
  const newCuisine = { nom: "Côte d'Ivoire", pays: "Côte d'Ivoire", drapeau: "🇨🇮" };
  it("accepter donne le rôle et ouvre une cuisine qui attendait sa première cuisinière", async () => {
    await apply();
    await db.doc("cuisines/senegal").update({ actif: false, ressourcesIds: ["seed-ressource-senegal"] });
    await db.doc("cuisines/senegal").update({ ressourcesIds: [] });
    expect(await processApplication(db, "demo-admin", { candidatureId: USER, decision: "accepter", cuisineId: "senegal" })).toEqual({ statut: "acceptee", cuisineId: "senegal" });
    expect((await db.doc(`users/${USER}`).get()).data()).toMatchObject({ nom: "Utilisateur démo", roles: { ressource: ["senegal"] } });
    expect((await db.doc("cuisines/senegal").get()).data()).toMatchObject({ actif: true, nom: "Sénégal", ressourcesIds: [USER] });
    await expect(processApplication(db, "demo-admin", { candidatureId: USER, decision: "refuser" })).rejects.toMatchObject({ code: "failed-precondition" });
  });
  it("accepter avec une cuisine nouvelle", async () => {
    await apply();
    const result = await processApplication(db, "demo-admin", { candidatureId: USER, decision: "accepter", nouvelleCuisine: newCuisine });
    expect(result.cuisineId).toBe("cote_d_ivoire");
    expect((await db.doc("cuisines/cote_d_ivoire").get()).data()).toMatchObject({ ...newCuisine, actif: true, ressourcesIds: [USER] });
  });
  it("refuser ne donne aucun rôle", async () => {
    await apply();
    await processApplication(db, "demo-admin", { candidatureId: USER, decision: "refuser" });
    expect((await db.doc(`users/${USER}`).get()).get("roles")).toBeUndefined();
  });
  it("réservé à l'admin ; cuisine ou candidature absente refusée", async () => {
    await apply();
    for (const uid of [USER, "seed-ressource-senegal"]) {
      await expect(processApplication(db, uid, { candidatureId: USER, decision: "accepter", cuisineId: "senegal" })).rejects.toMatchObject({ code: "permission-denied" });
    }
    await expect(processApplication(db, "demo-admin", { candidatureId: USER, decision: "accepter", cuisineId: "mars" })).rejects.toMatchObject({ code: "not-found" });
    await expect(processApplication(db, "demo-admin", { candidatureId: "absent", decision: "refuser" })).rejects.toMatchObject({ code: "not-found" });
    await expect(processApplication(db, "demo-admin", { candidatureId: "a/b", decision: "refuser" })).rejects.toMatchObject({ code: "invalid-argument" });
  });
  it("l'app ne peut pas se faire passer pour l'admin", async () => {
    const user = await session("utilisateur@demo.test");
    await expect(user.call("traiterCandidature", { candidatureId: "x", decision: "refuser" })).rejects.toMatchObject({ code: "functions/permission-denied" });
    await expect((await session(null)).call("traiterCandidature", {})).rejects.toMatchObject({ code: "functions/unauthenticated" });
  });
});
