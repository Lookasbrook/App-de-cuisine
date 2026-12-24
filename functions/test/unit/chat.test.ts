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
  recipes, all: recipes, cuisines: [{ id: "senegal", nom: "Sénégal", nom_en: "Senegal" }], ingredients, stamps: new Map(), eating: parseEatingProfile(preferences),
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
    ["Je n’aime pas le poisson", "exclure", ["poisson_blanc", "poisson_entier", "poisson_seche", "sardines_conserve", "sauce_poisson", "saumon", "thon_conserve", "thon_frais"]],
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

describe("suite de la conversation, moteur de démonstration", () => {
  const photo = [{ role: "ribo" as const, texte: "Voici.", ingredients: ["poulet_cuisses", "oignon"] }];
  it("« avec ça » parle de la photo", () => {
    const reply = say("Que cuisiner avec ça ?", "fr", { historique: photo });
    expect(reply.plats.length).toBeGreaterThan(0);
    for (const id of reply.plats) expect(recipes.find((r) => r.id === id)!.ingredients.some((i) => ["poulet_cuisses", "oignon"].includes(i.ingredientId))).toBe(true);
    expect(say("What can I cook with this?", "en", { historique: photo }).plats).toEqual(reply.plats);
  });
  it("« une autre idée » ne remontre pas les mêmes plats", () => {
    const first = say("On mange quoi ?").plats;
    const next = say("Une autre idée de plat ?", "fr", { historique: [{ role: "ribo", texte: "Voici.", plats: first }] }).plats;
    expect(next.length).toBeGreaterThan(0);
    expect(next.filter((id) => first.includes(id))).toEqual([]);
  });
  it("ce qui va périmer passe d'abord", () => {
    const reply = say("Qu'est-ce qui va périmer ?", "fr", { aUtiliserVite: ["oignon"] });
    expect(reply.message).toContain("oignon");
    expect(reply.plats.length).toBeGreaterThan(0);
  });
});

describe("réponse du modèle", () => {
  it("ne laisse passer ni recette écrite par le modèle, ni id technique, ni allergie coupée", () => {
    const read = (message: string, actions: unknown[] = []) => parseReply({ message, plats: [], suggestions: [], actions }, table(), []);
    for (const bad of ["Mélange 250 ml de lait", "Ajoute 2 cuillères de sel", "1. Coupe l'oignon\n2. Fais-le revenir", "Cuis à 180 °C", "Add 2 cups of flour"]) {
      expect(read(bad).message, bad).toContain("Pas encore de recette validée");
    }
    for (const good of ["Environ 40 g de protéines par portion.", "Prêt en 30 minutes, il manque 2 ingrédients.", "J’ai 3 classiques pour toi."]) expect(read(good).message).toBe(good);
    expect(read("Il te manque poulet_cuisses.").message).not.toContain("_");
    const buy = (id: string) => ({ type: "ajouter_courses", ids: [id] });
    expect(read("À confirmer.", [buy("oignon"), buy("tomate"), buy("ail"), { type: "allergie", ids: ["lait"] }]).actions[0]).toEqual({ type: "allergie", ids: ["lait"] });
  });
  it("laisse passer une liste de plats connus, jamais une liste d'étapes", () => {
    const t = table();
    const [a, b] = t.recipes.map((r) => r.titre) as [string, string];
    const read = (message: string) => parseReply({ message, plats: [], suggestions: [], actions: [] }, t, []).message;
    for (const good of [`1. ${a}\n2. ${b}`, `Pour ce soir :\n1) ${a} (45 min)\n2) ${b}.`]) expect(read(good)).toBe(good);
    for (const bad of [
      `1. ${a}\n2. Coupe l'oignon`, `1. ${a} : fais revenir l'oignon\n2. ${b}`, "1. Oignon\n2. Poulet", "1. Pizza licorne\n2. Tarte au dragon",
      `1. ${a}\n2. ${b} avec 250 ml de lait de coco`, "Ajoute 200 g de riz", "Add 1.5 kg of flour",
    ]) expect(read(bad), bad).toContain("Pas encore de recette validée");
    expect(read("Environ 40 g de protéines par portion.")).toContain("40 g");
    const start = Date.now();
    for (const long of [" ".repeat(50_000), "9 ".repeat(25_000), "min ".repeat(15_000)]) read(`1. a${long}x\n2. b${long}y`);
    expect(Date.now() - start).toBeLessThan(500);
  });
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

describe("outils de l'agent", () => {
  const swappable = [...ingredients.values()].find((i) => i.substituts.length > 1)!;
  it("remplacer : seulement les substituts vérifiés, sans ce que la personne évite", () => {
    const all = parseAction({ type: "remplacer", valeur: swappable.id, options: [{ ingredientId: "inventé" }] }, table());
    expect(all).toMatchObject({ type: "remplacer", valeur: swappable.id });
    const options = (a: typeof all) => (a?.type === "remplacer" ? a.options.map((o) => o.ingredientId) : []);
    expect(options(all).sort()).toEqual(swappable.substituts.map((s) => s.ingredientId).sort());
    const avoided = swappable.substituts[0]!.ingredientId;
    const t = table({ exclus: [avoided] });
    t.context.unsafe = new Set([avoided]);
    expect(options(parseAction({ type: "remplacer", valeur: swappable.id }, t))).not.toContain(avoided);
    expect(parseAction({ type: "remplacer", valeur: "licorne" }, table())).toBeNull();
  });
  it("courses d'un plat : ce qui manque est calculé ici, pas par le modèle", () => {
    const guacamole = recipes.find((r) => r.id === "guacamole")!;
    const needed = guacamole.ingredients.filter((i) => !i.optionnel).map((i) => i.ingredientId);
    const action = parseAction({ type: "courses_plat", valeur: "guacamole", ids: ["porc_filet"] }, table({}, { avocat: { zone: "frigo" } }));
    expect(action).toEqual({ type: "ajouter_courses", ids: needed.filter((id) => id !== "avocat") });
    expect(parseAction({ type: "courses_plat", valeur: "inventé" }, table())).toBeNull();
  });
  it("commencer un plat : seulement un plat validé", () => {
    expect(parseAction({ type: "ouvrir", valeur: "cuisiner:guacamole" }, table())).toEqual({ type: "ouvrir", valeur: "cuisiner:guacamole" });
    expect(parseAction({ type: "ouvrir", valeur: "cuisiner:pizza" }, table())).toBeNull();
  });
  it("une allergie annoncée : ni remplacement ni plat à commencer dans la même réponse", () => {
    const reply = parseReply({ message: "Voici.", plats: [], suggestions: [], actions: [
      { type: "remplacer", valeur: swappable.id }, { type: "ouvrir", valeur: "cuisiner:mafe-boeuf" }, { type: "allergie", ids: ["arachides"] },
    ] }, table(), []);
    expect(reply.actions).toEqual([{ type: "allergie", ids: ["arachides"] }]);
  });
  it.each([
    ["allergie", { type: "allergie", ids: ["arachides"] }], ["régime", { type: "regime", valeur: "vegetarien" }], ["exclusion", { type: "exclure", ids: ["oignon"] }],
  ])("%s annoncée : ni plat ni achat choisis avant, et la phrase ne les promet pas", (_, change) => {
    const t = table();
    const ranked = rankRecipes(t.recipes, t.context, 3).map((s) => ({ ...s, aRetirer: [] }));
    const buy = { type: "ajouter_courses", ids: ["beurre_arachide"] };
    const reply = parseReply({ message: "Essaie le mafé !", plats: [ranked[0]!.recetteId], suggestions: [], actions: [buy, buy, buy, change] }, t, ranked);
    expect(reply).toMatchObject({ plats: [], actions: [change] });
    expect(reply.message).toContain("Confirme d’abord");
  });
  it("quantités écrites par le modèle : poids sans « de », litres, liste à puces", () => {
    const read = (message: string) => parseReply({ message, plats: [], suggestions: [], actions: [] }, table(), []).message;
    for (const bad of ["Mix 200 g flour and an egg", "Take 2 lb chicken", "Verse 1,5 L d’eau", "Add 2 liters of water", "Il faut :\n- 2 oignons\n- 3 tomates"]) expect(read(bad), bad).toContain("Pas encore de recette validée");
    for (const good of ["Environ 40 g de protéines par portion, avec du poulet.", "About 40 g protein with chicken.", "Voici 3 plats avec du poulet."]) expect(read(good)).toBe(good);
  });
  it("démonstration : l'intention passe avant le nom du plat", () => {
    const liste = [...ingredients.values()].map((i) => ({ id: i.id, noms: [i.nom, ...i.synonymes], remplacants: i.substituts.map((s) => s.ingredientId) }));
    expect(say("Je n’aime pas le guacamole").plats).not.toContain("guacamole");
    expect(say("Remplacer la lime du guacamole", "fr", { liste }).actions).toEqual([{ type: "remplacer", valeur: "lime" }]);
    expect(say("Par quoi remplacer le beurre dans une recette avec du lait de coco ?", "fr", { liste }).actions).toEqual([{ type: "remplacer", valeur: "beurre" }]);
    expect(say("Le guacamole dans ma cuisine").actions).toEqual([]);
  });
  it("démonstration : un plat par son nom, ses courses, un remplacement", () => {
    const liste = [...ingredients.values()].map((i) => ({ id: i.id, noms: [i.nom, ...i.synonymes], remplacants: i.substituts.map((s) => s.ingredientId) }));
    expect(say("Il me manque quoi pour le yassa ?").actions).toEqual([{ type: "courses_plat", valeur: "yassa-poulet" }]);
    expect(say("On commence le guacamole").actions).toEqual([{ type: "ouvrir", valeur: "cuisiner:guacamole" }]);
    expect(say(`Par quoi remplacer : ${swappable.nom} ?`, "fr", { liste }).actions).toEqual([{ type: "remplacer", valeur: swappable.id }]);
    expect(say("Une recette avec du poulet").actions).toEqual([]);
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
