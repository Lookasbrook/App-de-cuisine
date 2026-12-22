import { describe, expect, it } from "vitest";
import { COOKING_FUNCTIONS, DIFFICULTIES, LEVELS, UNITS, ZONES, parsePhoto, parseRecipe } from "../../src/model.js";
import { seedAppliances, seedCuisines, seedIngredients, seedRecipes } from "../../src/seedData.js";
import { isDevProject } from "../../src/common.js";

const ingredients = seedIngredients();
const ids = new Set(ingredients.map((i) => i.id));

describe("données de départ", () => {
  it("contient 150 ingrédients uniques, 2 cuisines et 5 recettes", () => {
    expect(ingredients).toHaveLength(150);
    expect(ids.size).toBe(150);
    expect(seedCuisines()).toHaveLength(2);
    expect(seedRecipes()).toHaveLength(5);
  });

  it("chaque ingrédient a une zone, un rayon et des substituts existants", () => {
    for (const i of ingredients) {
      expect(ZONES, i.id).toContain(i.zoneParDefaut);
      expect(["supermarche", "epicerie_specialisee"], i.id).toContain(i.rayon);
      for (const s of i.substituts) {
        expect(ids.has(s.ingredientId), `${i.id} -> ${s.ingredientId}`).toBe(true);
        expect(s.ingredientId).not.toBe(i.id);
        expect(LEVELS).toContain(s.niveau);
      }
    }
  });

  it("chaque recette n'utilise que la liste fermée et des fonctions connues", () => {
    const cuisines = new Set(seedCuisines().map((c) => c.id));
    for (const r of seedRecipes()) {
      expect(parseRecipe(r.id, { ...r }), r.id).not.toBeNull();
      expect(cuisines.has(r.cuisineId)).toBe(true);
      expect(DIFFICULTIES).toContain(r.niveau);
      for (const i of r.ingredients) {
        expect(ids.has(i.ingredientId), `${r.id} -> ${i.ingredientId}`).toBe(true);
        expect(UNITS).toContain(i.unite);
        expect(i.quantite).toBeGreaterThan(0);
      }
      for (const f of r.fonctionsRequises) expect(COOKING_FUNCTIONS).toContain(f);
    }
  });

  it("le catalogue n'utilise que des fonctions de cuisson connues", () => {
    for (const a of seedAppliances()) for (const f of a.fonctions) expect(COOKING_FUNCTIONS).toContain(f);
  });
});

describe("photo des plats", () => {
  it("chaque recette de départ a une photo présente dans l'app", async () => {
    const { existsSync } = await import("node:fs");
    for (const r of seedRecipes()) {
      const photo = parseRecipe(r.id, { ...r })?.photo;
      expect(photo, r.id).toMatch(/^assets\/photos\//);
      expect(existsSync(`../${photo}`), `${r.id} : ${photo}`).toBe(true);
    }
  });

  it("n'accepte qu'un asset de l'app ou une image https", () => {
    expect(parsePhoto("assets/photos/crepes.jpg")).toBe("assets/photos/crepes.jpg");
    expect(parsePhoto("https://exemple.ca/plat.jpg")).toBe("https://exemple.ca/plat.jpg");
    expect(parsePhoto("http://exemple.ca/plat.jpg")).toBeNull();
    expect(parsePhoto("javascript:alert(1)")).toBeNull();
    expect(parsePhoto("assets/../secret.jpg")).toBeNull();
    expect(parsePhoto(42)).toBeNull();
  });
  it("les recettes de démo validées ne vont que sur un projet de développement", () => {
    expect(isDevProject("app-cuisine-dev-4c96")).toBe(true);
    expect(isDevProject("app-cuisine-dev")).toBe(true);
    expect(isDevProject("app-cuisine")).toBe(false);
    expect(isDevProject("app-cuisine-prod")).toBe(false);
    expect(isDevProject("devoirs-app")).toBe(false);
  });
});
