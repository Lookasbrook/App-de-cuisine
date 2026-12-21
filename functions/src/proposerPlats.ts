import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asId, asObject, database, fail, montrealDay, requireUid } from "./common.js";
import { loadAppliances, loadIngredients, parsePantry, parseRecipe, strings, type Appliance, type Recipe } from "./model.js";
import { rankRecipes, type ScoringContext, type Suggestion } from "./score.js";

export interface SuggestionsResult {
  plats: Suggestion[];
  aucuneRecettePourCuisine: boolean;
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
  const [cuisines, validated, ingredients, catalogue, config, articles] = await Promise.all([
    db.collection("cuisines").where("actif", "==", true).get(),
    db.collection("recettes").where("statut", "==", "validee").get(),
    loadIngredients(db),
    loadAppliances(db),
    db.doc(`users/${uid}/cuisine/config`).get(),
    db.doc(`users/${uid}/cuisine/articles`).get(),
  ]);
  const active = new Set(cuisines.docs.map((d) => d.id));
  if (cuisineId !== null && !active.has(cuisineId)) throw fail("introuvable", "Cette cuisine n'est pas disponible.");

  const context: ScoringContext = {
    ingredients,
    pantry: parsePantry(articles.get("articles")),
    functions: ownedFunctions(config, catalogue),
    today: montrealDay(now),
  };
  const recipes = validated.docs
    .map((d) => parseRecipe(d.id, d.data()))
    .filter((r): r is Recipe => r !== null && active.has(r.cuisineId));
  const chosen = cuisineId === null ? recipes : recipes.filter((r) => r.cuisineId === cuisineId);
  if (chosen.length > 0) return { plats: rankRecipes(chosen, context), aucuneRecettePourCuisine: false };
  // Never invent: say there is nothing, and offer the closest validated recipe.
  return { plats: rankRecipes(recipes, context, 1), aucuneRecettePourCuisine: cuisineId !== null };
}

export const proposerPlats = onCall({ region: REGION }, async (request) => {
  const uid = requireUid(request);
  const { cuisineId } = asObject(request.data);
  return suggestDishes(database(), uid, cuisineId == null ? null : asId(cuisineId, "cuisineId"));
});
