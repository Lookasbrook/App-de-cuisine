import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { suggestDishes } from "../../src/proposerPlats.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { closeSessions, session } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const USER = "demo-utilisateur";
const db = adminDb();
const pantry = (ids: string[]) =>
  db.doc(`users/${USER}/cuisine/articles`).set({ articles: Object.fromEntries(ids.map((id) => [id, { zone: "frigo", peremption: null }])) });
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

describe("proposerPlats", () => {
  it("allergie aux arachides : le mafé n'est jamais proposé, et l'écart est compté", async () => {
    await pantry(["beurre_arachide", "oignon", "concentre_tomate"]);
    const before = await suggestDishes(db, USER, "senegal");
    expect(before.plats.map((p) => p.recetteId)).toContain("mafe-boeuf");
    await db.doc(`users/${USER}`).set({ preferences: { allergies: ["arachides"], regime: "tout" } }, { merge: true });
    const after = await suggestDishes(db, USER, "senegal");
    expect(after.plats.map((p) => p.recetteId)).not.toContain("mafe-boeuf");
    expect(after.ecartes).toBeGreaterThanOrEqual(1);
    const all = await suggestDishes(db, USER, null);
    expect(all.plats.map((p) => p.recetteId)).not.toContain("mafe-boeuf");
  });
  it("végétarien : aucun plat avec viande ou poisson obligatoire", async () => {
    await db.doc(`users/${USER}`).set({ preferences: { regime: "vegetarien" } }, { merge: true });
    const { plats } = await suggestDishes(db, USER, null);
    const recipes = new Map((await db.collection("recettes").get()).docs.map((d) => [d.id, d.data()]));
    const ingredients = new Map((await db.collection("ingredients").get()).docs.map((d) => [d.id, d.data()]));
    for (const p of plats) {
      for (const i of recipes.get(p.recetteId)!.ingredients as { ingredientId: string; optionnel: boolean }[]) {
        if (!i.optionnel) expect(ingredients.get(i.ingredientId)?.animal ?? null, `${p.recetteId} : ${i.ingredientId}`).toBeNull();
      }
    }
  });
  it("lit la cuisine de l'utilisateur et classe les plats", async () => {
    await pantry(["farine_ble", "oeuf", "lait", "beurre", "sel"]);
    const { plats, aucuneRecettePourCuisine } = await suggestDishes(db, USER, "quebec");
    expect(plats.map((p) => p.recetteId)[0]).toBe("crepes");
    expect(plats).toHaveLength(3);
    expect(aucuneRecettePourCuisine).toBe(false);
  });
  it("cuisine vide : des plats quand même, tout en manquant", async () => {
    const { plats } = await suggestDishes(db, "personne", null);
    expect(plats).toHaveLength(3);
    expect(plats[0]!.manquants.length).toBeGreaterThan(0);
  });
  it("cuisine vide : les idées changent d'un tirage à l'autre, jamais au hasard des allergies", async () => {
    await db.doc("users/personne").set({ preferences: { allergies: ["arachides"], regime: "tout" } });
    const draw = async (value: number) => (await suggestDishes(db, "personne", null, new Date(), () => value)).plats.map((p) => p.recetteId);
    expect(await draw(0)).toEqual(await draw(0));
    expect(await draw(0)).not.toEqual(await draw(0.5));
    for (const value of [0, 0.25, 0.5, 0.75, 0.99]) {
      for (const id of await draw(value)) expect(["mafe-boeuf", "sauce-arachide-cameroun"]).not.toContain(id);
    }
  });
  it("un brouillon n'est jamais proposé", async () => {
    await db.doc("recettes/crepes").update({ statut: "brouillon" });
    await pantry(["farine_ble", "oeuf", "lait", "beurre", "sel"]);
    const { plats } = await suggestDishes(db, USER, null);
    expect(plats.map((p) => p.recetteId)).not.toContain("crepes");
  });
  it("aucune recette dans la cuisine : le dit et propose la plus proche", async () => {
    const senegal = await db.collection("recettes").where("cuisineId", "==", "senegal").get();
    for (const doc of senegal.docs) await doc.ref.update({ statut: "brouillon" });
    const result = await suggestDishes(db, USER, "senegal");
    expect(result.aucuneRecettePourCuisine).toBe(true);
    expect(result.plats).toHaveLength(1);
    expect(result.plats[0]!.cuisineId).not.toBe("senegal");
  });
  it("cuisine inactive : introuvable, et ses recettes ne sortent pas", async () => {
    await db.doc("cuisines/senegal").update({ actif: false });
    await expect(suggestDishes(db, USER, "senegal")).rejects.toMatchObject({ code: "not-found" });
    const { plats } = await suggestDishes(db, USER, null);
    expect(plats.length).toBeGreaterThan(0);
    expect(plats.some((p) => p.cuisineId === "senegal")).toBe(false);
  });
  it("tient compte de l'équipement, y compris personnel", async () => {
    await pantry(["pomme_de_terre", "boeuf_hache", "oignon", "mais_creme", "mais_grains", "lait", "beurre", "sel", "poivre_noir"]);
    const config = { typeCuisine: "studio", zones: [], appareilsPerso: [{ id: "perso_x", nom: "Mini-four", type: "cuisson", fonctions: ["cuire_four"] }] };
    await db.doc(`users/${USER}/cuisine/config`).set({ ...config, equipement: ["plaque"] });
    const without = (await suggestDishes(db, USER, "quebec")).plats.find((p) => p.recetteId === "pate-chinois")!;
    expect(without.fonctionsManquantes).toEqual(["cuire_four"]);
    await db.doc(`users/${USER}/cuisine/config`).set({ ...config, equipement: ["plaque", "perso_x"] });
    const withOven = (await suggestDishes(db, USER, "quebec")).plats[0]!;
    expect(withOven).toMatchObject({ recetteId: "pate-chinois", fonctionsManquantes: [] });
  });
  it("répond à l'app, et exige un compte", async () => {
    const user = await session("utilisateur@demo.test");
    expect(await user.call("proposerPlats", { cuisineId: "senegal" })).toMatchObject({ aucuneRecettePourCuisine: false });
    await expect(user.call("proposerPlats", { cuisineId: "a/b" })).rejects.toMatchObject({ code: "functions/invalid-argument" });
    await expect((await session(null)).call("proposerPlats", {})).rejects.toMatchObject({ code: "functions/unauthenticated" });
  });
});
