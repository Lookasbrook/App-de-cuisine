import { describe, expect, it } from "vitest";
import { parseInlineImage } from "../../src/analyserPhoto.js";
import { parseAction, parseReply } from "../../src/discuterAvecRibo.js";
import { demoChat, named, type ChatContent } from "../../src/ia/demoChat.js";
import { parseEatingProfile, parsePantry, parseRecipe, unsafeFor, type Recipe } from "../../src/model.js";
import type { Table } from "../../src/proposerPlats.js";
import { proteinPerServing } from "../../src/proteines.js";
import { rankRecipes } from "../../src/score.js";
import { seedIngredients, seedRecipes } from "../../src/seedData.js";

const ingredients = new Map(seedIngredients().map((i) => [i.id, i]));
const recipes = seedRecipes().map((r) => parseRecipe(r.id, r as unknown as Record<string, unknown>)).filter((r): r is Recipe => r !== null);
const table = (preferences: unknown = {}, pantry: Record<string, unknown> = {}): Table => ({
  recipes, all: recipes, cuisines: [{ id: "senegal", nom: "Sénégal", nom_en: "Senegal" }], ingredients, eating: parseEatingProfile(preferences),
  context: { ingredients, pantry: parsePantry(pantry), functions: null, today: "2026-12-22" },
});
const say = (message: string, langue: "fr" | "en" = "fr", extra: Partial<ChatContent> = {}) => demoChat({
  message, langue, historique: [], frigo: [], objectif: "equilibre",
  plats: rankRecipes(recipes, table().context, 60).map((s) => ({ ...s, id: s.recetteId, ingredients: recipes.find((r) => r.id === s.recetteId)!.ingredients.map((i) => i.ingredientId) })),
  cuisines: [{ id: "senegal", noms: ["Sénégal", "Senegal"] }],
  liste: [...ingredients.values()].map((i) => ({ id: i.id, noms: [i.nom, i.nom_en ?? i.nom, ...i.synonymes] })),
  ...extra,
});

describe("Ribo, moteur de démonstration", () => {
  it("reconnaît les ingrédients, le nom le plus long d'abord", () => {
    const list = [...ingredients.values()].map((i) => ({ id: i.id, noms: [i.nom, ...i.synonymes] }));
    expect(named("du beurre d’arachide et des oignons", list).sort()).toEqual(["beurre_arachide", "oignon"]);
  });
  it.each([
    ["J’ai des tomates et des oignons", "ajouter_cuisine", ["oignon", "tomate"]],
    ["jai du riz et du poulet", "ajouter_cuisine", ["poulet_cuisses", "riz_long"]],
    ["J’ai du riz basmati", "ajouter_cuisine", ["riz_basmati"]],
    ["Je n’aime pas le poisson", "exclure", ["poisson_blanc", "poisson_entier", "poisson_seche", "sardines_conserve", "sauce_poisson", "saumon", "thon_conserve"]],
    ["Ajoute des carottes à ma liste de courses", "ajouter_courses", ["carotte"]],
    ["Je n’ai plus de tomates", "retirer_cuisine", ["tomate"]],
    ["Je n’aime pas les champignons", "exclure", ["champignon"]],
    ["Je suis allergique aux arachides", "allergie", ["arachides"]],
  ])("%s → %s", (message, type, ids) => {
    const action = say(message).actions.find((a) => a.type === type);
    expect([...(action?.ids ?? [])].sort()).toEqual(ids);
  });
  it("prise de masse : objectif proposé et plats triés par protéines", () => {
    const reply = say("Je veux prendre de la masse");
    expect(reply.actions).toEqual([{ type: "objectif", valeur: "prise_de_masse" }]);
    const grams = reply.plats.map((id) => proteinPerServing(recipes.find((r) => r.id === id)!));
    expect(grams).toEqual([...grams].sort((a, b) => b - a));
    expect(reply.message).toContain("environ");
  });
  it("ne retire jamais une allergie, ne fait pas de régime pour maigrir", () => {
    expect(say("Je ne suis plus allergique au lait").actions).toEqual([{ type: "ouvrir", valeur: "profil" }]);
    expect(say("Je veux maigrir")).toMatchObject({ plats: [], actions: [] });
  });
  it("un pays, une envie, en anglais, hors sujet", () => {
    expect(say("Un plat du Sénégal").actions).toEqual([{ type: "ouvrir", valeur: "pays:senegal" }]);
    expect(say("What can I eat tonight?", "en").plats).toHaveLength(3);
    expect(say("Quelle est la capitale du Pérou")).toMatchObject({ plats: [], actions: [] });
    expect(say("Que cuisiner ?", "fr", { plats: [] }).message).toContain("Pas encore");
  });
});

describe("réponse du modèle", () => {
  it("écarte plats inventés, ingrédients hors liste et écrans inconnus", () => {
    const reply = parseReply({
      message: "Voilà", plats: ["licorne-rotie"], suggestions: ["ok", "x".repeat(80)],
      actions: [
        { type: "ajouter_courses", ids: ["oignon", "licorne"] }, { type: "supprimer_compte" }, { type: "ouvrir", valeur: "/admin" },
        { type: "ouvrir", valeur: "pays:atlantide" }, { type: "allergie", ids: ["licorne"] },
      ],
    }, table(), []);
    expect(reply).toEqual({ message: "Voilà", avis: "", plats: [], suggestions: ["ok"], actions: [{ type: "ajouter_courses", ids: ["oignon"] }] });
    expect(() => parseReply({ message: "" }, table(), [])).toThrow();
  });
  it("n'ajoute jamais aux courses ce que la personne ne peut pas manger, et le dit", () => {
    const t = table({ allergies: ["arachides"] });
    t.context.unsafe = new Set([...ingredients.keys()].filter((id) => unsafeFor(ingredients.get(id), t.eating)));
    const buy = (ids: string[]) => parseReply({ message: "Je les ajoute.", plats: [], suggestions: [], actions: [{ type: "ajouter_courses", ids }] }, t, []);
    const mixed = buy(["beurre_arachide", "oignon"]);
    expect(mixed.actions).toEqual([{ type: "ajouter_courses", ids: ["oignon"] }]);
    expect(mixed.message).toBe("Je les ajoute.");
    expect(mixed.avis).toContain("à cause de ton profil : beurre d");
    const alone = buy(["beurre_arachide"]);
    expect(alone.actions).toEqual([]);
    // The message comes back in the history: it never names what the profile forbids.
    expect(alone.message).toBe("Il n’y a rien à ajouter ici.");
    expect(alone.avis).toContain("beurre d");
  });
  it("une action sans effet disparaît", () => {
    const t = table({ allergies: ["lait"], regime: "vegetarien", exclus: ["ail"], objectif: "prise_de_masse" }, { oignon: { zone: "frigo" } });
    for (const action of [
      { type: "allergie", ids: ["lait"] }, { type: "regime", valeur: "vegetarien" }, { type: "exclure", ids: ["ail"] },
      { type: "objectif", valeur: "prise_de_masse" }, { type: "ajouter_cuisine", ids: ["oignon"] }, { type: "retirer_cuisine", ids: ["ail"] },
    ]) expect(parseAction(action, t)).toBeNull();
  });
});

describe("ce que la personne ne mange pas, et son objectif", () => {
  it("un ingrédient exclu est écarté sans autre restriction ; illisible, on applique le plus strict", () => {
    const eating = parseEatingProfile({ exclus: ["champignon"] });
    expect(unsafeFor(ingredients.get("champignon"), eating)).toBe(true);
    expect(unsafeFor(ingredients.get("oignon"), eating)).toBe(false);
    expect(parseEatingProfile({ exclus: "champignon" })).toMatchObject({ malformed: true, regime: "vegetarien" });
  });
  it("la prise de masse fait monter les plats riches en protéines", () => {
    const mean = (goal: "equilibre" | "prise_de_masse") => rankRecipes(recipes, table().context, 3, new Set(), goal).reduce((s, r) => s + r.proteines, 0);
    expect(mean("prise_de_masse")).toBeGreaterThan(mean("equilibre"));
    for (const r of recipes) expect(proteinPerServing(r), r.id).toBeLessThan(90);
  });
});

describe("photo envoyée avec l'appel", () => {
  it("lit le type dans le contenu et refuse le reste", () => {
    expect(parseInlineImage(`/9j/${"A".repeat(40)}`).mimeType).toBe("image/jpeg");
    for (const bad of [undefined, "", "<svg onload=1>AAAAAAAAAAAA", "R0lGODlhAAAAAAAAAAAA", `/9j/${"A".repeat(5 * 1024 * 1024)}`]) {
      expect(() => parseInlineImage(bad)).toThrow();
    }
  });
});
