import { describe, expect, it } from "vitest";
import { addDays, montrealDay } from "../../src/common.js";
import { parsePantry, parseRecipe, type Ingredient, type Recipe } from "../../src/model.js";
import { rankRecipes, scoreRecipe, type ScoringContext } from "../../src/score.js";
import { seedAppliances, seedIngredients, seedRecipes } from "../../src/seedData.js";

const TODAY = "2026-12-21";
const ingredients = new Map<string, Ingredient>(seedIngredients().map((i) => [i.id, i]));
const context = (articles: Record<string, string | null>, functions: string[] | null = null): ScoringContext => ({
  ingredients,
  pantry: parsePantry(Object.fromEntries(Object.entries(articles).map(([id, peremption]) => [id, { zone: "frigo", peremption }]))),
  functions: functions && new Set(functions),
  today: TODAY,
});
const recipe = (ids: string[], extra: Partial<Recipe> = {}): Recipe => ({
  id: "r", titre: "R", cuisineId: "quebec", temps: 30, niveau: "facile", fonctionsRequises: [], portionsDeBase: 4, photo: null,
  ingredients: ids.map((id) => ({ ingredientId: id.replace("?", ""), quantite: 1, unite: "g", optionnel: id.endsWith("?") })),
  ...extra,
});

describe("score d'une recette", () => {
  it("tout présent = 1, rien = 0", () => {
    expect(scoreRecipe(recipe(["oignon", "ail"]), context({ oignon: null, ail: null })).faisabilite).toBe(1);
    expect(scoreRecipe(recipe(["oignon", "ail"]), context({}))).toMatchObject({ faisabilite: 0, score: 0, manquants: ["oignon", "ail"] });
  });
  it("un ingrédient optionnel absent ne compte pas", () => {
    expect(scoreRecipe(recipe(["oignon", "paprika?"]), context({ oignon: null }))).toMatchObject({ faisabilite: 1, manquants: [] });
  });
  it("prend le meilleur substitut présent", () => {
    const result = scoreRecipe(recipe(["citron"]), context({ vinaigre_blanc: null, lime: null }));
    expect(result.faisabilite).toBe(0.9);
    expect(result.remplaces).toEqual([{ ingredientId: "citron", par: "lime", niveau: "equivalent" }]);
  });
  it("un article ne remplace qu'un ingrédient", () => {
    // poulet_entier can replace cuisses (equivalent); it must not also count elsewhere.
    const result = scoreRecipe(recipe(["boeuf_hache", "porc_hache"]), context({ dinde_hachee: null }));
    expect(result.remplaces).toHaveLength(1);
    expect(result.manquants).toHaveLength(1);
  });
  it("un article demandé par la recette n'est pas aussi un substitut", () => {
    const result = scoreRecipe(recipe(["oignon", "echalote"]), context({ oignon: null }));
    expect(result).toMatchObject({ remplaces: [], manquants: ["echalote"], faisabilite: 0.5 });
  });
  it("péremption : hier absent, aujourd'hui et dans 3 jours à utiliser vite, dans 4 jours normal", () => {
    const one = (day: string) => scoreRecipe(recipe(["oignon"]), context({ oignon: day }));
    expect(one(addDays(TODAY, -1))).toMatchObject({ faisabilite: 0, manquants: ["oignon"] });
    expect(one(TODAY)).toMatchObject({ score: 1.1, aUtiliserVite: ["oignon"] });
    expect(one(addDays(TODAY, 3)).score).toBe(1.1);
    expect(one(addDays(TODAY, 4))).toMatchObject({ score: 1, aUtiliserVite: [] });
  });
  it("le bonus de péremption est plafonné à 0,2", () => {
    const all = { oignon: TODAY, ail: TODAY, carotte: TODAY };
    expect(scoreRecipe(recipe(["oignon", "ail", "carotte"]), context(all)).score).toBe(1.2);
  });
  it("équipement manquant : score divisé par deux ; non déclaré : aucun effet", () => {
    const oven = recipe(["oignon"], { fonctionsRequises: ["cuire_four"] });
    expect(scoreRecipe(oven, context({ oignon: null }, ["mijoter"]))).toMatchObject({ score: 0.5, fonctionsManquantes: ["cuire_four"] });
    expect(scoreRecipe(oven, context({ oignon: null })).score).toBe(1);
  });
  it("ignore un ingrédient de cuisine qui n'existe plus dans la liste", () => {
    expect(scoreRecipe(recipe(["oignon"]), context({ disparu: null, oignon: null })).faisabilite).toBe(1);
  });
});

describe("critère de la tâche 5 : avec les 5 recettes, le plus faisable d'abord", () => {
  const recipes = seedRecipes().map((r) => parseRecipe(r.id, { ...r })!);
  for (const target of recipes) {
    it(`avec les ingrédients de « ${target.titre} », ce plat est premier`, () => {
      const articles = Object.fromEntries(target.ingredients.map((i) => [i.ingredientId, null]));
      const functions = seedAppliances().flatMap((a) => a.fonctions);
      const ranked = rankRecipes(recipes, context(articles, functions));
      expect(ranked).toHaveLength(3);
      expect(ranked[0]).toMatchObject({ recetteId: target.id, faisabilite: 1, manquants: [] });
      expect(ranked[0]!.faisabilite).toBeGreaterThan(ranked[1]!.faisabilite);
    });
  }
  it("à égalité : moins de manquants, puis le plus rapide, puis l'id", () => {
    const ranked = rankRecipes([recipe(["oignon"], { id: "b" }), recipe(["oignon"], { id: "a" }), recipe(["oignon"], { id: "c", temps: 10 })], context({ oignon: null }));
    expect(ranked.map((r) => r.recetteId)).toEqual(["c", "a", "b"]);
  });
});

describe("lecture défensive", () => {
  it("une fiche malformée est écartée", () => {
    expect(parseRecipe("x", { titre: "X" })).toBeNull();
    expect(parseRecipe("x", { titre: "X", cuisineId: "q", temps: 1, niveau: "facile", ingredients: [null] })).toBeNull();
    expect(parseRecipe("x", { titre: "X", cuisineId: "q", temps: 1, niveau: "facile", ingredients: [] })).toBeNull();
  });
  it("une date illisible est ignorée", () => {
    expect(parsePantry({ oignon: { zone: "frigo", peremption: "demain" }, ail: null }).get("oignon")?.peremption).toBeNull();
  });
  it("le jour change à minuit à Montréal, pas à minuit UTC", () => {
    expect(montrealDay(new Date("2026-12-21T04:59:00Z"))).toBe("2026-12-20");
    expect(montrealDay(new Date("2026-12-21T05:00:00Z"))).toBe("2026-12-21");
    expect(addDays("2026-12-30", 3)).toBe("2027-01-02");
  });
});

describe("allergies et régimes", async () => {
  const { parseEatingProfile, unsafeFor } = await import("../../src/model.js");
  const soy = parseEatingProfile({ allergies: ["soja"] });
  const unsafe = new Set([...ingredients.keys()].filter((id) => unsafeFor(ingredients.get(id), soy)));
  it("un substitut allergène n'est jamais proposé", () => {
    const result = scoreRecipe(recipe(["sauce_poisson"]), { ...context({ sauce_soya: null }), unsafe });
    expect(result.remplaces).toEqual([]);
    expect(result.manquants).toEqual(["sauce_poisson"]);
  });
  it("un ingrédient sans étiquettes est refusé dès qu'il y a une restriction", () => {
    expect(unsafeFor({ id: "x", nom: "X", synonymes: [], rayon: "supermarche", zoneParDefaut: "frigo", substituts: [] }, soy)).toBe(true);
    expect(unsafeFor(undefined, parseEatingProfile({ regime: "vegetarien" }))).toBe(true);
    expect(unsafeFor(undefined, parseEatingProfile({}))).toBe(false);
  });
  it("le régime végétarien écarte la viande et le poisson, pas les œufs", () => {
    const veg = parseEatingProfile({ regime: "vegetarien" });
    expect(unsafeFor(ingredients.get("poulet_cuisses"), veg)).toBe(true);
    expect(unsafeFor(ingredients.get("sauce_poisson"), veg)).toBe(true);
    expect(unsafeFor(ingredients.get("oeuf"), veg)).toBe(false);
  });
});

describe("profil illisible : on filtre au plus strict", () => {
  it("allergies qui ne sont pas une liste : toutes les allergies", async () => {
    const { parseEatingProfile, ALLERGENS } = await import("../../src/model.js");
    const p = parseEatingProfile({ allergies: "arachides" });
    expect(p.malformed).toBe(true);
    expect([...p.allergies].sort()).toEqual([...ALLERGENS].sort());
  });
  it("allergie inconnue ou régime inconnu : jamais « aucune restriction »", async () => {
    const { parseEatingProfile } = await import("../../src/model.js");
    expect(parseEatingProfile({ allergies: ["arachides", 3] }).allergies.size).toBe(11);
    const p = parseEatingProfile({ regime: "vegetalien" });
    expect(p.regime).toBe("vegetarien");
    expect(p.malformed).toBe(true);
  });
  it("profil vide ou absent : aucune restriction, pas d'alerte", async () => {
    const { parseEatingProfile } = await import("../../src/model.js");
    for (const v of [undefined, {}, { allergies: [], regime: "tout" }]) {
      const p = parseEatingProfile(v);
      expect(p.malformed).toBe(false);
      expect(p.allergies.size).toBe(0);
      expect(p.regime).toBe("tout");
    }
  });
});
