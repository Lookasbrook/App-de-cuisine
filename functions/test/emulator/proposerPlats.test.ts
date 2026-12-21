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
  it("un brouillon n'est jamais proposé", async () => {
    await db.doc("recettes/crepes").update({ statut: "brouillon" });
    await pantry(["farine_ble", "oeuf", "lait", "beurre", "sel"]);
    const { plats } = await suggestDishes(db, USER, null);
    expect(plats.map((p) => p.recetteId)).not.toContain("crepes");
  });
  it("aucune recette dans la cuisine : le dit et propose la plus proche", async () => {
    for (const id of ["yassa-poulet", "mafe-boeuf"]) await db.doc(`recettes/${id}`).update({ statut: "brouillon" });
    const result = await suggestDishes(db, USER, "senegal");
    expect(result.aucuneRecettePourCuisine).toBe(true);
    expect(result.plats).toHaveLength(1);
    expect(result.plats[0]!.cuisineId).toBe("quebec");
  });
  it("cuisine inactive : introuvable, et ses recettes ne sortent pas", async () => {
    await db.doc("cuisines/senegal").update({ actif: false });
    await expect(suggestDishes(db, USER, "senegal")).rejects.toMatchObject({ code: "not-found" });
    const { plats } = await suggestDishes(db, USER, null);
    expect(plats.every((p) => p.cuisineId === "quebec")).toBe(true);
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
