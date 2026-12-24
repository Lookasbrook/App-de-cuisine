import { simple } from "../../src/ia/demoChat.js";
import { describe, expect, it } from "vitest";
import { COOKING_FUNCTIONS, DIFFICULTIES, LEVELS, UNITS, ZONES, parsePhoto, parseRecipe } from "../../src/model.js";
import { seedAppliances, seedCuisines, seedIngredients, seedRecipes } from "../../src/seedData.js";
import { isDevProject } from "../../src/common.js";

const ingredients = seedIngredients();
const ids = new Set(ingredients.map((i) => i.id));

describe("données de départ", () => {
  it("contient 168 ingrédients uniques, 12 cuisines et 56 recettes, sans doublon", () => {
    expect(ingredients).toHaveLength(168);
    expect(ids.size).toBe(168);
    expect(seedCuisines()).toHaveLength(12);
    expect(seedRecipes()).toHaveLength(56);
    for (const key of ["id", "titre", "titre_en"] as const) {
      expect(new Set(seedRecipes().map((r) => simple(r[key]!))).size, key).toBe(56);
    }
  });

  it("chaque recette se présente en une ou deux phrases, dans les deux langues", () => {
    for (const r of seedRecipes()) {
      for (const text of [r.description, r.description_en]) {
        expect(text?.trim(), r.id).toBeTruthy();
        // The bound in firestore.rules: beyond it, a cook could not save the recipe again.
        expect(text!.length, r.id).toBeLessThanOrEqual(400);
      }
      expect(r.description, r.id).not.toBe(r.description_en);
    }
  });

  it("chaque épice dit où l'acheter, dans les deux langues", () => {
    const spices = ingredients.filter((i) => i.zoneParDefaut === "epices");
    expect(spices.length).toBeGreaterThan(0);
    for (const i of [...spices, ...ingredients.filter((x) => ["gingembre", "piment_frais", "citronnelle"].includes(x.id))]) {
      expect(i.ouTrouver?.trim(), i.id).toBeTruthy();
      expect(i.ouTrouver_en?.trim(), i.id).toBeTruthy();
    }
    for (const i of ingredients) expect(Boolean(i.ouTrouver), i.id).toBe(Boolean(i.ouTrouver_en));
  });

  it("poisson et poulet braisés : four, air fryer, poêle et barbecue, dans les deux langues", () => {
    for (const id of ["poisson-braise", "poulet-braise-burkina"]) {
      const steps = seedRecipes().find((r) => r.id === id)!.etapes;
      const [fr, en] = [steps.map((e) => e.texte).join(" "), steps.map((e) => e.texte_en).join(" ")];
      for (const word of ["Four", "Air fryer", "Poêle", "barbecue"]) expect(fr.toLowerCase(), `${id} : ${word}`).toContain(word.toLowerCase());
      for (const word of ["Oven", "Air fryer", "Pan", "barbecue"]) expect(en.toLowerCase(), `${id} : ${word}`).toContain(word.toLowerCase());
    }
  });

  it("les classiques de la diaspora sont là, chacun sur la page de son pays", () => {
    const pages = new Map((seedCuisines() as unknown as { id: string; specialites: { recetteId: string | null }[] }[]).map((c) => [c.id, c.specialites.map((s) => s.recetteId)]));
    const classics = { "spaghetti-poulet": "burkina", "riz-sauce-tomate-poulet": "burkina", "riz-saute-poulet": "cote-ivoire", "spaghetti-sardines": "cameroun", "omelette-spaghetti": "cameroun", "poulet-roti-pommes-de-terre": "senegal",
      "spaghetti-gras": "burkina", benga: "burkina", "riz-sauce-arachide": "burkina", babenda: "burkina", "riz-soumbala": "burkina", "to-sauce-oseille": "burkina", "ragout-igname": "burkina",
      "spaghetti-sauce-a-part": "cote-ivoire", "riz-sauce-tomate-boeuf": "cote-ivoire", "sauce-claire": "cote-ivoire", garba: "cote-ivoire", "foutou-sauce-graine": "cote-ivoire",
      kedjenou: "cote-ivoire", "attieke-poisson": "cote-ivoire", "poisson-braise": "cameroun", "couscous-poulet-legumes": "maroc" };
    for (const [id, cuisineId] of Object.entries(classics)) {
      expect(seedRecipes().find((r) => r.id === id)?.cuisineId, id).toBe(cuisineId);
      expect(pages.get(cuisineId), id).toContain(id);
    }
  });

  it("chaque recette a des ingrédients connus et chaque cuisine au moins 3 plats", () => {
    for (const r of seedRecipes()) for (const i of r.ingredients) expect(ids.has(i.ingredientId), `${r.id} : ${i.ingredientId}`).toBe(true);
    for (const c of seedCuisines()) expect(seedRecipes().filter((r) => r.cuisineId === c.id).length, c.id).toBeGreaterThanOrEqual(3);
  });

  it("les allergènes suivent la liste de Santé Canada", () => {
    const known = ["arachides", "fruits_a_coque", "sesame", "lait", "oeufs", "poisson", "crustaces_mollusques", "soja", "ble", "moutarde", "sulfites"];
    for (const i of ingredients) for (const a of i.allergenes ?? []) expect(known, i.id).toContain(a);
    expect(ingredients.find((i) => i.id === "beurre_arachide")?.allergenes).toEqual(["arachides"]);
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

  it("chaque fiche est complète : anglais, conseil, temps tenable, repère de cuisson des viandes à risque", () => {
    const risky = /^(poulet|dinde|porc|saucisse|boeuf_hache|poisson_(blanc|entier)|saumon)/;
    const amount = (text: string) => [...text.matchAll(/(\d+)\s?°C/g)].map((m) => m[1]);
    for (const r of seedRecipes()) {
      expect(r.titre_en && r.astuce && r.astuce_en, r.id).toBeTruthy();
      const timers = r.etapes.filter((e) => !/pendant ce temps/i.test(e.texte)).reduce((n, e) => n + (e.minuteur ?? 0), 0);
      expect(timers / 60, r.id).toBeLessThanOrEqual(r.temps);
      for (const e of r.etapes) {
        expect(e.texte_en, r.id).toBeTruthy();
        // The same temperatures in both languages: a translation must never change how food is cooked.
        expect(amount(e.texte_en!), `${r.id} : ${e.texte}`).toEqual(amount(e.texte));
      }
      if (r.ingredients.some((i) => risky.test(i.ingredientId))) {
        // The temperature inside the food, not the oven's.
        expect(r.etapes.some((e) => amount(e.texte).some((t) => Number(t) >= 63 && Number(t) < 100)), r.id).toBe(true);
      }
    }
  });

  it("chaque ingrédient de la liste sert dans une étape, sel et piment compris", () => {
    const names = new Map(ingredients.map((i) => [i.id, [i.nom, ...i.synonymes].map((n) => simple(n).trim())]));
    // Said with another word in the steps.
    const also: Record<string, string> = {
      sel: "sale", poulet_cuisses: "poulet", poulet_poitrine: "poulet", poulet_entier: "poulet", poisson_entier: "poisson", poisson_blanc: "poisson", poisson_seche: "poisson",
      boeuf_ragout: "viande", agneau_ragout: "viande", porc_filet: "porc", gingembre: "gingembre", piment_frais: "piment", piment_seche: "piment",
    };
    for (const r of seedRecipes()) {
      const steps = simple(r.etapes.map((e) => e.texte).join(" "));
      for (const id of ["sel", "piment_frais", "piment_seche", "gingembre", ...r.ingredients.map((i) => i.ingredientId).filter((i) => i in also)]) {
        if (!r.ingredients.some((i) => i.ingredientId === id)) continue;
        expect([...(names.get(id) ?? []), also[id] ?? id].some((w) => steps.includes(` ${w}`)), `${r.id} : ${id}`).toBe(true);
      }
    }
  });

  it("le catalogue n'utilise que des fonctions de cuisson connues", () => {
    for (const a of seedAppliances()) for (const f of a.fonctions) expect(COOKING_FUNCTIONS).toContain(f);
  });
});

describe("photo des plats", () => {
  it("chaque photo de recette annoncée existe dans l'app (sans photo : l'app dessine une vignette)", async () => {
    const { existsSync } = await import("node:fs");
    for (const r of seedRecipes()) {
      const photo = parseRecipe(r.id, { ...r })?.photo;
      if (photo == null) continue;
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
