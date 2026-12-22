import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { chat } from "../../src/discuterAvecRibo.js";
import { FakeProvider } from "../../src/ia/fake.js";
import { suggestDishes } from "../../src/proposerPlats.js";
import { DAILY_LIMITS, consumeQuota } from "../../src/quota.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { closeSessions } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const USER = "demo-utilisateur";
const db = adminDb();
afterAll(closeSessions);
beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});
const say = (message: unknown, ai = new FakeProvider(), more: object = {}) => chat({ db, ai: () => ai }, USER, { message, langue: "fr", ...more });
const prefer = (preferences: object) => db.doc(`users/${USER}`).set({ preferences }, { merge: true });

describe("discuterAvecRibo", () => {
  it("propose des plats validés, et n'écrit rien dans la cuisine", async () => {
    const before = (await db.doc(`users/${USER}/cuisine/articles`).get()).data();
    const reply = await say("J'ai des oignons, on mange quoi ?");
    expect(reply.plats.length).toBeGreaterThan(0);
    for (const p of reply.plats) expect((await db.doc(`recettes/${p.recetteId}`).get()).get("statut")).toBe("validee");
    expect((await db.doc(`users/${USER}/cuisine/articles`).get()).data()).toEqual(before);
  });
  it("un brouillon, un plat allergène ou exclu ne part jamais vers le modèle ni vers la personne", async () => {
    await db.doc("recettes/yassa-poulet").update({ statut: "brouillon" });
    await prefer({ allergies: ["arachides"], exclus: ["boeuf_hache"] });
    const ai = new FakeProvider({ discuter: [{ message: "Tiens", plats: ["yassa-poulet", "mafe-boeuf", "pate-chinois", "crepes"], actions: [], suggestions: [] }] });
    const reply = await say("Un plat ?", ai);
    expect(reply.plats.map((p) => p.recetteId)).toEqual(["crepes"]);
    const sent = JSON.parse(ai.requests[0]!.content!) as { plats: { id: string }[] };
    expect(sent.plats.map((p) => p.id)).not.toEqual(expect.arrayContaining(["yassa-poulet"]));
    expect(sent.plats.map((p) => p.id)).not.toEqual(expect.arrayContaining(["mafe-boeuf"]));
    expect(sent.plats.map((p) => p.id)).not.toEqual(expect.arrayContaining(["pate-chinois"]));
    // Health data stays here.
    expect(Object.keys(sent)).not.toContain("allergies");
  });
  it("proposerPlats respecte aussi les ingrédients exclus", async () => {
    await prefer({ exclus: ["boeuf_hache"] });
    const result = await suggestDishes(db, USER, "quebec");
    expect(result.plats.map((p) => p.recetteId)).not.toContain("pate-chinois");
    expect(result.ecartes).toBeGreaterThan(0);
  });
  it("message vide refusé, quota, panne remboursée, interrupteur à distance", async () => {
    await expect(say("  ")).rejects.toMatchObject({ code: "invalid-argument" });
    await expect(say("Un plat ?", new FakeProvider({ discuter: [new Error("panne")] }))).rejects.toMatchObject({ code: "unavailable" });
    for (let i = 0; i < DAILY_LIMITS.discuterAvecRibo; i++) await consumeQuota(db, USER, "discuterAvecRibo");
    await expect(say("Un plat ?")).rejects.toMatchObject({ code: "resource-exhausted" });
    await db.doc("config/app").set({ agentActif: false });
    await expect(say("Un plat ?")).rejects.toMatchObject({ code: "unavailable" });
  });
});
