import { readFileSync } from "node:fs";
import { scaleStep } from "../../src/etapes.js";
import { parseAnswer, safeNotes, type RecipeContext } from "../../src/repondreQuestion.js";
import { parseEatingProfile } from "../../src/model.js";
import { describe, expect, it } from "vitest";
import { filterPhotoAnswer } from "../../src/analyserPhoto.js";
import { cleanInstallation, matchLabels, parseAppliance } from "../../src/assistantCuisine.js";
import { FakeProvider } from "../../src/ia/fake.js";
import { askAi } from "../../src/ia/provider.js";
import { requireOwnPhoto } from "../../src/photos.js";
import { analysePhotoPrompt, structureRecipePrompt } from "../../src/prompts/index.js";
import { seedAppliances, seedIngredients } from "../../src/seedData.js";
import { cleanStructuredRecipe } from "../../src/structurerRecette.js";

const list = new Map(seedIngredients().map((i) => [i.id, i]));
const catalogue = seedAppliances();

describe("liste fermée", () => {
  it("ne garde que les ingrédients connus, sans doublon, triés, avec leur zone", () => {
    const result = filterPhotoAnswer({
      ingredients: [{ id: "oignon", confiance: 0.5 }, { id: "licorne", confiance: 1 }, { id: "tomate", confiance: 0.9 },
        { id: "oignon", confiance: 0.7 }, { id: "ail", confiance: 0.1 }, null, { id: 3 }],
      horsListe: 2,
    }, list);
    expect(result.ingredients).toEqual([
      { ingredientId: "tomate", zone: "garde_manger", confiance: 0.9 },
      { ingredientId: "oignon", zone: "garde_manger", confiance: 0.7 },
    ]);
    expect(result.ignores).toBe(5);
  });
  it("une liste vide est une réponse valide", () => {
    expect(filterPhotoAnswer({ ingredients: [], horsListe: 0 }, list)).toEqual({ ingredients: [], ignores: 0 });
  });
  it("les consignes contiennent toute la liste et interdisent d'inventer", () => {
    const prompt = analysePhotoPrompt(list.values());
    for (const id of list.keys()) expect(prompt).toContain(`${id} : `);
    expect(prompt).toContain("Ne propose ni plat ni recette");
    expect(structureRecipePrompt(list.values())).toContain("Ne devine pas");
  });
});

describe("appel au modèle", () => {
  const request = { task: "analyse_photo" as const, instructions: "", schema: {} };
  const parse = (v: unknown) => filterPhotoAnswer(v, list);
  it("réessaie une fois une réponse illisible", async () => {
    const ai = new FakeProvider({ analyse_photo: ["pas du json", { ingredients: [], horsListe: 0 }] });
    await expect(askAi(ai, request, parse)).resolves.toEqual({ ingredients: [], ignores: 0 });
    expect(ai.requests).toHaveLength(2);
  });
  it("abandonne après deux réponses illisibles", async () => {
    const ai = new FakeProvider({ analyse_photo: ["x", { autre: 1 }] });
    await expect(askAi(ai, request, parse)).rejects.toMatchObject({ code: "unavailable", details: { raison: "ia_indisponible" } });
  });
  it("ne réessaie pas une panne", async () => {
    const ai = new FakeProvider({ analyse_photo: [new Error("503")] });
    await expect(askAi(ai, request, parse)).rejects.toMatchObject({ code: "unavailable" });
    expect(ai.requests).toHaveLength(1);
  });
});

describe("panne passagère", () => {
  const request = { task: "analyse_photo" as const, instructions: "Consigne.", schema: {} };
  const parse = (v: unknown) => filterPhotoAnswer(v, list);
  const busy = () => Object.assign(new Error("surchargé"), { status: 503 });
  const ok = { ingredients: [], horsListe: 0 };
  it("réessaie une fois quand le modèle est surchargé, puis abandonne", async () => {
    const quick = { now: Date.now, pauseMs: 0 };
    const once = new FakeProvider({ analyse_photo: [busy(), ok] });
    await expect(askAi(once, request, parse, quick)).resolves.toMatchObject({ ignores: 0 });
    const twice = new FakeProvider({ analyse_photo: [busy(), busy(), ok] });
    await expect(askAi(twice, request, parse, quick)).rejects.toMatchObject({ code: "unavailable" });
    expect(twice.requests).toHaveLength(2);
    const denied = new FakeProvider({ analyse_photo: [Object.assign(new Error("clé"), { status: 403 }), ok] });
    await expect(askAi(denied, request, parse, quick)).rejects.toMatchObject({ code: "unavailable" });
    expect(denied.requests).toHaveLength(1);
  });
  it("s'arrête avant que la fonction soit coupée, et borne chaque appel", async () => {
    let now = 0;
    const timeouts: number[] = [];
    const slow = { generate: async (_: unknown, ms: number) => { timeouts.push(ms); now += 45_000; return "pas du json"; } };
    await expect(askAi(slow, request, parse, { now: () => now, pauseMs: 0 })).rejects.toMatchObject({ code: "unavailable" });
    expect(timeouts).toEqual([30_000]);
  });
});

describe("photo : chemin", () => {
  it("accepte seulement sa propre photo", () => {
    expect(requireOwnPhoto("photos/u1/a-1.jpg", "u1")).toBe("photos/u1/a-1.jpg");
    for (const bad of ["photos/u2/a.jpg", "photos/u1/../u2/a.jpg", "photos/u1/..", "photos/u1/", "autre/u1/a.jpg", "photos/u1/a/b.jpg", null, 3]) {
      expect(() => requireOwnPhoto(bad, "u1"), String(bad)).toThrow();
    }
  });
});

describe("structurerRecette", () => {
  it("ne devine rien : ce qui manque est à compléter", () => {
    const result = cleanStructuredRecipe({
      titre: "Thiou", portionsDeBase: null, temps: 0, niveau: "expert", fonctionsRequises: ["voler", "mijoter"],
      ingredients: [{ id: "oignon", quantite: null, unite: "poignée" }, { id: "baobab", quantite: 1, unite: "g" }],
      etapes: [{ texte: " Coupe. ", minuteur: -3 }, { texte: "" }], nonReconnus: [],
    }, list);
    expect(result.fiche).toMatchObject({ portionsDeBase: null, temps: null, niveau: null, fonctionsRequises: ["mijoter"] });
    expect(result.fiche.ingredients).toEqual([{ ingredientId: "oignon", quantite: null, unite: null, optionnel: false }]);
    expect(result.fiche.etapes).toEqual([{ texte: "Coupe.", minuteur: null }]);
    expect(result.aCompleter).toEqual(["portionsDeBase", "temps", "niveau", "ingredients"]);
    expect(result.nonReconnus).toEqual(["baobab"]);
  });
});

describe("assistant : fonctions pures", () => {
  it("reconnaît les libellés sans IA", () => {
    const choices = catalogue.map((a) => ({ id: a.id, libelle: a.nom }));
    expect(matchLabels("un four et une mijoteuse", choices)).toEqual(["four", "mijoteuse"]);
    expect(matchLabels("j'ai un four", choices)).toEqual(["four"]);
    expect(matchLabels("j'ai une plaque de cuisson", choices)).toEqual(["plaque"]);
    expect(matchLabels("four solaire", choices)).toEqual([]);
  });
  it("reconnaît aussi les libellés anglais", () => {
    const choices = catalogue.map((a) => ({ id: a.id, libelle: a.nom_en ?? a.nom }));
    expect(matchLabels("an oven and a slow cooker", choices)).toEqual(["four", "mijoteuse"]);
    expect(matchLabels("I have a stovetop", choices)).toEqual(["plaque"]);
  });
  it("nettoie l'état envoyé par l'app", () => {
    expect(cleanInstallation({
      typeCuisine: "chateau", equipement: ["four", "four", "inconnu", "perso_wok"], zones: ["cave", "epices", "frigo"],
      appareilsPerso: [{ id: "perso_wok", nom: "Wok", type: "x", fonctions: ["cuire_plaque", "voler"] }, { id: "four", nom: "Faux four" }],
    }, catalogue)).toEqual({
      typeCuisine: null, equipement: ["four", "perso_wok"], zones: ["frigo", "epices"],
      appareilsPerso: [{ id: "perso_wok", nom: "Wok", type: "cuisson", fonctions: ["cuire_plaque"] }],
    });
    expect(cleanInstallation("n'importe quoi", catalogue).equipement).toEqual([]);
  });
  it("un appareil inconnu devient personnel, avec des fonctions de la liste", () => {
    expect(parseAppliance({ reconnu: true, catalogueId: null, nom: "Gaufrier électrique", type: "cuisson", fonctions: ["griller", "voler"] }, catalogue))
      .toEqual({ id: "perso_gaufrier_electrique", nom: "Gaufrier électrique", type: "cuisson", fonctions: ["griller"] });
    expect(parseAppliance({ reconnu: true, catalogueId: "four" }, catalogue)?.id).toBe("four");
    expect(parseAppliance({ reconnu: false }, catalogue)).toBeNull();
  });
});

describe("étapes et minuteurs", () => {
  it("les quantités écrites suivent les portions, comme dans l'app", () => {
    const cases = JSON.parse(readFileSync("../test/shared/step_amounts.json", "utf8")) as { text: string; factor: number; lang: "fr" | "en"; expected: string }[];
    for (const c of cases) expect(scaleStep(c.text, c.factor, c.lang)).toBe(c.expected);
  });
  it("un minuteur hors limites est écarté", () => {
    const answer = (minuteur: unknown) => parseAnswer({ reponse: "ok", etape: 0, horsFiche: false, notesUtilisees: [], minuteur }, 3, new Set());
    expect(answer(600).minuteur).toBe(600);
    for (const bad of [null, 0, -5, 999_999, "600", 1.5]) expect(answer(bad)).not.toHaveProperty("minuteur");
  });
  it("la photo dit ce qui l'a gâchée, seulement avec un mot connu", () => {
    expect(filterPhotoAnswer({ ingredients: [], qualite: "sombre" }, new Map()).qualite).toBe("sombre");
    for (const qualite of ["bonne", "parfaite", 3]) expect(filterPhotoAnswer({ ingredients: [], qualite }, new Map())).not.toHaveProperty("qualite");
  });
});

describe("notes des cuisinières et profil", () => {
  it("une note qui propose un aliment interdit n'atteint pas la personne", () => {
    const list = new Map(seedIngredients().map((i) => [i.id, i]));
    const note = (texte: string, id = "a") => ({ id, texte, etape: null });
    const context = (notes: ReturnType<typeof note>[], ids = ["amandes"]): RecipeContext =>
      ({ titre: "x", cuisineId: "x", data: { ingredients: ids.map((ingredientId) => ({ ingredientId })) }, steps: [], notes, list });
    const swap = note("Tu peux mettre du beurre d’arachide à la place.");
    const plain = note("Remue bien.", "b");
    const eating = (p: unknown) => parseEatingProfile(p);
    expect(safeNotes(context([swap, plain]), eating({ allergies: ["arachides"] }))).toEqual([plain]);
    expect(safeNotes(context([swap, plain]), eating({ exclus: ["beurre_arachide"] }))).toEqual([plain]);
    expect(safeNotes(context([note("Avec du porc haché.")]), eating({ regime: "vegetarien" }))).toEqual([]);
    expect(safeNotes(context([swap]), eating({}))).toEqual([swap]);
    const vegetarian = eating({ regime: "vegetarien" });
    for (const bad of ["Ajoute du poulet.", "Un peu de viande hachée, c’est bon aussi.", "Remplace par des pignons.", "Ajoute du seitan.", "Add some beef."]) {
      expect(safeNotes(context([note(bad)]), vegetarian), bad).toEqual([]);
    }
    for (const bad of ["Quelques pistaches dessus.", "Sinon, une poignée de pacanes."]) expect(safeNotes(context([note(bad)], []), eating({ allergies: ["fruits_a_coque"] })), bad).toEqual([]);
    expect(safeNotes(context([note("Une boîte de thon va bien avec.")]), eating({ allergies: ["poisson"] }))).toEqual([]);
    const onion = note("Ajoute l’oignon en dernier.");
    expect(safeNotes(context([onion]), vegetarian)).toEqual([onion]);
    // Already in the recipe: the app has warned them, and the cook's advice still helps.
    const own = note("Délaye bien le beurre d’arachide.");
    expect(safeNotes(context([own], ["beurre_arachide"]), eating({ allergies: ["arachides"] }))).toEqual([own]);
  });
});
