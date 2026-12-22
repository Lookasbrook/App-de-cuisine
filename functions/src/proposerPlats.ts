import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asId, asObject, database, fail, montrealDay, requireUid } from "./common.js";
import { loadAppliances, loadIngredients, parseEatingProfile, parsePantry, parseRecipe, strings, unsafeFor, type Appliance, type EatingProfile, type Ingredient, type Recipe } from "./model.js";
import { rankRecipes, type ScoringContext, type Suggestion } from "./score.js";

export interface SuggestionsResult {
  plats: (Suggestion & { aRetirer: string[] })[];
  aucuneRecettePourCuisine: boolean;
  /** Dishes left out because of the person's allergies or diet. */
  ecartes: number;
}

function ownedFunctions(config: FirebaseFirestore.DocumentSnapshot, catalogue: Appliance[]): Set<string> | null {
  const owned = strings(config.get("equipement"));
  if (owned.length === 0) return null;
  const custom = (config.get("appareilsPerso") ?? []) as Appliance[];
  const all = new Map([...catalogue, ...(Array.isArray(custom) ? custom : [])].map((a) => [a.id, a]));
  return new Set(owned.flatMap((id) => strings(all.get(id)?.fonctions)));
}

export interface Table {
  /** Validated dishes of open cuisines that this person can eat. */
  recipes: Recipe[];
  /** The same, before allergies and diet. */
  all: Recipe[];
  cuisines: { id: string; nom: string; nom_en: string | null }[];
  ingredients: Map<string, Ingredient>;
  context: ScoringContext;
  eating: EatingProfile;
}

/** Everything needed to suggest a dish to this person. A draft or an unsafe dish never gets into `recipes`. */
export async function loadTable(db: Firestore, uid: string, now: Date = new Date()): Promise<Table> {
  const [cuisines, validated, ingredients, catalogue, config, articles, user] = await Promise.all([
    db.collection("cuisines").where("actif", "==", true).get(),
    db.collection("recettes").where("statut", "==", "validee").get(),
    loadIngredients(db),
    loadAppliances(db),
    db.doc(`users/${uid}/cuisine/config`).get(),
    db.doc(`users/${uid}/cuisine/articles`).get(),
    db.doc(`users/${uid}`).get(),
  ]);
  const eating = parseEatingProfile(user.get("preferences"));
  if (eating.malformed) logger.warn("préférences illisibles, filtrage le plus strict appliqué", { uid });
  const active = new Set(cuisines.docs.map((d) => d.id));
  const all = validated.docs
    .map((d) => parseRecipe(d.id, d.data()))
    .filter((r): r is Recipe => r !== null && active.has(r.cuisineId));
  // A dish whose required ingredient is unsafe for this person is never offered; an optional one is left out of it.
  const safe = (r: Recipe) => r.ingredients.every((i) => i.optionnel || !unsafeFor(ingredients.get(i.ingredientId), eating));
  return {
    all,
    recipes: all.filter(safe),
    cuisines: cuisines.docs.map((d) => ({ id: d.id, nom: String(d.get("nom") ?? d.id), nom_en: typeof d.get("nom_en") === "string" ? d.get("nom_en") as string : null })),
    ingredients,
    eating,
    context: {
      ingredients,
      pantry: parsePantry(articles.get("articles")),
      functions: ownedFunctions(config, catalogue),
      today: montrealDay(now),
      unsafe: new Set([...ingredients.keys()].filter((id) => unsafeFor(ingredients.get(id), eating))),
    },
  };
}

export type SafeSuggestion = Suggestion & { aRetirer: string[] };

/** Names the optional ingredients this person must leave out of each dish. */
export function withRemovals(table: Table, plats: Suggestion[]): SafeSuggestion[] {
  const byId = new Map(table.recipes.map((r) => [r.id, r]));
  return plats.map((s) => ({
    ...s,
    aRetirer: (byId.get(s.recetteId)?.ingredients ?? [])
      .filter((i) => i.optionnel && unsafeFor(table.ingredients.get(i.ingredientId), table.eating)).map((i) => i.ingredientId),
  }));
}

export async function suggestDishes(
  db: Firestore, uid: string, cuisineId: string | null, now: Date = new Date(),
): Promise<SuggestionsResult> {
  const table = await loadTable(db, uid, now);
  const { recipes, all, context, eating } = table;
  if (cuisineId !== null && !table.cuisines.some((c) => c.id === cuisineId)) throw fail("introuvable", "Cette cuisine n'est pas disponible.");
  const inCuisine = (list: Recipe[]) => (cuisineId === null ? list : list.filter((r) => r.cuisineId === cuisineId));
  const chosen = inCuisine(recipes);
  const ecartes = inCuisine(all).length - chosen.length;
  if (chosen.length > 0) {
    const favourites = cuisineId === null ? eating.cuisines : new Set<string>();
    return { plats: withRemovals(table, rankRecipes(chosen, context, 3, favourites, eating.objectif)), aucuneRecettePourCuisine: false, ecartes };
  }
  // Never invent: say there is nothing, and offer the closest validated recipe.
  return { plats: withRemovals(table, rankRecipes(recipes, context, 1)), aucuneRecettePourCuisine: cuisineId !== null, ecartes };
}

export const proposerPlats = onCall({ region: REGION, maxInstances: 10 }, async (request) => {
  const uid = requireUid(request);
  const { cuisineId } = asObject(request.data);
  return suggestDishes(database(), uid, cuisineId == null ? null : asId(cuisineId, "cuisineId"));
});
