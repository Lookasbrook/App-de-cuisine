import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asId, asObject, database, fail, montrealDay, requireUid } from "./common.js";
import { loadAppliances, loadIngredients, parseEatingProfile, parsePantry, parseRecipe, strings, unsafeFor, type Appliance, type Recipe } from "./model.js";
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

export async function suggestDishes(
  db: Firestore, uid: string, cuisineId: string | null, now: Date = new Date(),
): Promise<SuggestionsResult> {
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
  if (eating.malformed) logger.warn("proposerPlats: préférences illisibles, filtrage le plus strict appliqué", { uid });
  const active = new Set(cuisines.docs.map((d) => d.id));
  if (cuisineId !== null && !active.has(cuisineId)) throw fail("introuvable", "Cette cuisine n'est pas disponible.");

  const context: ScoringContext = {
    ingredients,
    pantry: parsePantry(articles.get("articles")),
    functions: ownedFunctions(config, catalogue),
    today: montrealDay(now),
    unsafe: new Set([...ingredients.keys()].filter((id) => unsafeFor(ingredients.get(id), eating))),
  };
  const all = validated.docs
    .map((d) => parseRecipe(d.id, d.data()))
    .filter((r): r is Recipe => r !== null && active.has(r.cuisineId));
  // A dish whose required ingredient is unsafe for this person is never offered; an optional one is left out of it.
  const safe = (r: Recipe) => r.ingredients.every((i) => i.optionnel || !unsafeFor(ingredients.get(i.ingredientId), eating));
  const recipes = all.filter(safe);
  const byId = new Map(recipes.map((r) => [r.id, r]));
  const withRemovals = (plats: Suggestion[]) => plats.map((s) => ({
    ...s,
    aRetirer: (byId.get(s.recetteId)?.ingredients ?? [])
      .filter((i) => i.optionnel && unsafeFor(ingredients.get(i.ingredientId), eating)).map((i) => i.ingredientId),
  }));
  const inCuisine = (list: Recipe[]) => (cuisineId === null ? list : list.filter((r) => r.cuisineId === cuisineId));
  const chosen = inCuisine(recipes);
  const ecartes = inCuisine(all).length - chosen.length;
  if (chosen.length > 0) {
    return { plats: withRemovals(rankRecipes(chosen, context, 3, cuisineId === null ? eating.cuisines : new Set())), aucuneRecettePourCuisine: false, ecartes };
  }
  // Never invent: say there is nothing, and offer the closest validated recipe.
  return { plats: withRemovals(rankRecipes(recipes, context, 1)), aucuneRecettePourCuisine: cuisineId !== null, ecartes };
}

export const proposerPlats = onCall({ region: REGION }, async (request) => {
  const uid = requireUid(request);
  const { cuisineId } = asObject(request.data);
  return suggestDishes(database(), uid, cuisineId == null ? null : asId(cuisineId, "cuisineId"));
});
