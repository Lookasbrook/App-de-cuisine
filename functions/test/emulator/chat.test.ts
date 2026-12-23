import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { CACHE_MS } from "../../src/cache.js";
import { chat } from "../../src/discuterAvecRibo.js";
import { FakeProvider } from "../../src/ia/fake.js";
import { suggestDishes } from "../../src/proposerPlats.js";
import { DAILY_LIMITS, consumeQuota } from "../../src/quota.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { runSearchTests } from "../../src/testsRecherche.js";
import { addDays, montrealDay } from "../../src/common.js";
import { analysePhoto } from "../../src/analyserPhoto.js";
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
  it("une recette retirée ne sort plus, même gardée en mémoire", async () => {
    CACHE_MS.recettes = 60_000;
    try {
      const first = (await suggestDishes(db, USER, null)).plats.map((p) => p.recetteId);
      await db.doc(`recettes/${first[0]}`).update({ statut: "brouillon" });
      const next = (await suggestDishes(db, USER, null)).plats.map((p) => p.recetteId);
      expect(next).not.toContain(first[0]);
      expect(next).toHaveLength(3);
      const kept = next[0]!;
      await db.doc(`recettes/${kept}`).update({ statut: "brouillon" });
      const ai = new FakeProvider({ discuter: [{ message: "Goûte ce plat !", plats: [kept, next[1]], actions: [], suggestions: [] }] });
      const reply = await say("Un plat ?", ai);
      expect(reply.plats.map((p) => p.recetteId)).toEqual([next[1]]);
      expect(reply.message).toContain("Ouvre un plat");
    } finally {
      CACHE_MS.recettes = 0;
    }
  });
  it("un allergène corrigé par une cuisinière compte tout de suite, malgré la mémoire", async () => {
    await prefer({ allergies: ["sesame"] });
    Object.assign(CACHE_MS, { recettes: 60_000, catalogue: 60_000 });
    try {
      const [first, second] = (await suggestDishes(db, USER, null)).plats.map((p) => p.recetteId);
      const parts = (await db.doc(`recettes/${first}`).get()).get("ingredients") as { ingredientId: string; optionnel?: boolean }[];
      const others = new Set(((await db.doc(`recettes/${second}`).get()).get("ingredients") as { ingredientId: string }[]).map((i) => i.ingredientId));
      const own = parts.find((i) => !i.optionnel && !others.has(i.ingredientId))!.ingredientId;
      await db.doc(`ingredients/${own}`).update({ allergenes: ["sesame"] });
      const ai = new FakeProvider({ discuter: [{ message: "Goûte ça !", plats: [first, second], actions: [{ type: "ajouter_courses", ids: [own] }], suggestions: [] }] });
      const reply = await say("Un plat ?", ai);
      expect(reply.plats.map((p) => p.recetteId)).toEqual([second]);
      expect(reply.actions).toEqual([]);
      await db.doc(`ingredients/${own}`).update({ allergenes: [] });
      await suggestDishes(db, USER, null);
      await db.doc(`ingredients/${own}`).update({ allergenes: ["sesame"] });
      expect((await suggestDishes(db, USER, null)).plats.map((p) => p.recetteId)).not.toContain(first);
    } finally {
      Object.assign(CACHE_MS, { recettes: 0, catalogue: 0 });
    }
  });
  it("proposerPlats respecte aussi les ingrédients exclus", async () => {
    await prefer({ exclus: ["boeuf_hache"] });
    const result = await suggestDishes(db, USER, "quebec");
    expect(result.plats.map((p) => p.recetteId)).not.toContain("pate-chinois");
    expect(result.ecartes).toBeGreaterThan(0);
  });
  it("envoie ce qui va périmer, les plats et la photo déjà vus, sans rien d'interdit", async () => {
    await prefer({ allergies: ["arachides"] });
    const day = (n: number) => addDays(montrealDay(), n);
    await db.doc(`users/${USER}/cuisine/articles`).set({ articles: {
      oignon: { zone: "frigo", peremption: day(2) }, carotte: { zone: "frigo", peremption: day(20) },
      tomate: { zone: "frigo", peremption: day(-1) }, beurre_arachide: { zone: "frigo", peremption: day(1) },
    } });
    const ai = new FakeProvider();
    await say("Et avec ça ?", ai, { historique: [{ role: "ribo", texte: "Voici.", plats: ["yassa-poulet", "mafe-boeuf", "licorne"], ingredients: ["oignon", "beurre_arachide", "licorne"] }] });
    const sent = JSON.parse(ai.requests[0]!.content!) as { aUtiliserVite: string[]; historique: object[] };
    expect(sent.aUtiliserVite).toEqual(["oignon"]);
    expect(sent.historique).toEqual([{ role: "ribo", texte: "Voici.", plats: ["yassa-poulet"], ingredients: ["oignon"] }]);
  });
  it("la grille de questions passe avec l'IA de démonstration", async () => {
    expect((await runSearchTests(db, new FakeProvider(), USER)).echecs).toEqual([]);
  });
  it("plafond du jour pour tout le monde : plus aucun appel, photo comprise", async () => {
    await db.doc("config/app").set({ plafondIaParJour: 4 });
    const ai = new FakeProvider();
    await say("Un plat ?", ai);
    await say("Un plat ?", ai);
    await expect(say("Un plat ?", ai)).rejects.toMatchObject({ details: { raison: "agent_coupe" } });
    const photo = analysePhoto({ db, bucket: () => ({}) as never, ai: () => ai }, "autre", { image: `/9j/${"A".repeat(40)}` });
    await expect(photo).rejects.toMatchObject({ details: { raison: "agent_coupe" }, message: expect.stringContaining("Coche tes ingrédients") });
    expect(ai.requests).toHaveLength(2);
  });
  it("des comptes neufs ne coupent pas l'IA pour les autres", async () => {
    await db.doc("config/app").set({ plafondIaParJour: 4 });
    // Seen from two days later, the seeded person is an established account; the others have no profile yet.
    const later = new Date(Date.now() + 2 * 86_400_000);
    const use = (uid: string) => consumeQuota(db, uid, "discuterAvecRibo", later);
    await use("neuf-1");
    await use("neuf-2");
    await expect(use("neuf-3")).rejects.toMatchObject({ details: { raison: "agent_coupe" } });
    await use(USER);
    await use(USER);
    await expect(use(USER)).rejects.toMatchObject({ details: { raison: "agent_coupe" } });
  });
  it("une photo ratée est rendue à la personne", async () => {
    const ai = new FakeProvider({ analyse_photo: [new Error("panne")] });
    await expect(analysePhoto({ db, bucket: () => ({}) as never, ai: () => ai }, USER, { image: `/9j/${"A".repeat(40)}` })).rejects.toMatchObject({ code: "unavailable" });
    expect((await db.collection("quotas").where("rendus", "==", 1).get()).docs[0]!.get("n")).toBe(0);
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
