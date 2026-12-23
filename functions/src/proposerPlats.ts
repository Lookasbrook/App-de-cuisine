import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions";
import { onCall } from "firebase-functions/v2/https";
import { CACHE_MS, forget, remember } from "./cache.js";
import { CALLABLE, asId, asObject, database, fail, montrealDay, requireUid } from "./common.js";
import { loadAppliances, parseEatingProfile, parsePantry, parseRecipe, rememberedIngredients, stamps, strings, unsafeFor, type Appliance, type EatingProfile, type Ingredient, type Recipe, type Stamps } from "./model.js";
import { rankRecipes, scoreRecipe, type ScoringContext, type Suggestion } from "./score.js";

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
  /** When the dishes, countries and ingredients above were last changed. */
  stamps: Stamps;
}

/** Validated dishes of open cuisines, the same for everybody. */
const loadDishes = (db: Firestore) => remember(db, "recettes", CACHE_MS.recettes, async () => {
  const [cuisines, validated] = await Promise.all([
    db.collection("cuisines").where("actif", "==", true).get(),
    db.collection("recettes").where("statut", "==", "validee").get(),
  ]);
  const active = new Set(cuisines.docs.map((d) => d.id));
  return {
    stamps: stamps([...cuisines.docs, ...validated.docs]),
    cuisines: cuisines.docs.map((d) => ({ id: d.id, nom: String(d.get("nom") ?? d.id), nom_en: typeof d.get("nom_en") === "string" ? d.get("nom_en") as string : null })),
    all: validated.docs.map((d) => parseRecipe(d.id, d.data())).filter((r): r is Recipe => r !== null && active.has(r.cuisineId)),
  };
});

/**
 * The memory may be a few minutes old, and a cook may have taken a dish back or corrected an allergen since.
 * Compares what is about to be shown with the database. When anything has changed, forgets it all: the caller starts again.
 */
export async function outdated(db: Firestore, table: Table, dishes: string[], ingredients: string[] = []): Promise<boolean> {
  const recipes = table.recipes.filter((r) => dishes.includes(r.id));
  const paths = new Set([
    ...recipes.flatMap((r) => [`recettes/${r.id}`, `cuisines/${r.cuisineId}`, ...r.ingredients.map((i) => `ingredients/${i.ingredientId}`)]),
    ...ingredients.map((id) => `ingredients/${id}`),
  ]);
  if (paths.size === 0) return false;
  const now = await db.getAll(...[...paths].map((path) => db.doc(path)));
  const changed = now.some((d) => d.updateTime?.toMillis() !== table.stamps.get(d.ref.path)?.toMillis());
  if (changed) for (const key of ["recettes", "ingredients"]) forget(db, key);
  return changed;
}

/** Everything needed to suggest a dish to this person. A draft or an unsafe dish never gets into `recipes`. */
export async function loadTable(db: Firestore, uid: string, now: Date = new Date()): Promise<Table> {
  const [{ cuisines, all, stamps: dishStamps }, { ingredients, stamps: ingredientStamps }, catalogue, config, articles, user] = await Promise.all([
    loadDishes(db),
    rememberedIngredients(db),
    loadAppliances(db),
    db.doc(`users/${uid}/cuisine/config`).get(),
    db.doc(`users/${uid}/cuisine/articles`).get(),
    db.doc(`users/${uid}`).get(),
  ]);
  const eating = parseEatingProfile(user.get("preferences"));
  if (eating.malformed) logger.warn("préférences illisibles, filtrage le plus strict appliqué", { uid });
  // A dish whose required ingredient is unsafe for this person is never offered; an optional one is left out of it.
  const safe = (r: Recipe) => r.ingredients.every((i) => i.optionnel || !unsafeFor(ingredients.get(i.ingredientId), eating));
  return {
    all,
    recipes: all.filter(safe),
    cuisines,
    stamps: new Map([...dishStamps, ...ingredientStamps]),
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

/** From 0 included to 1 excluded, like Math.random. Tests give their own, so that they always draw the same dishes. */
export type Random = () => number;

export async function suggestDishes(
  db: Firestore, uid: string, cuisineId: string | null, now: Date = new Date(), random: Random = Math.random,
): Promise<SuggestionsResult> {
  const table = await loadTable(db, uid, now);
  const result = suggest(table, cuisineId, random);
  if (!(await outdated(db, table, result.plats.map((s) => s.recetteId)))) return result;
  return suggest(await loadTable(db, uid, now), cuisineId, random);
}

/**
 * Ideas for an empty kitchen: every score would be zero, so the ranking would always give the same dishes. A new draw each time,
 * from different countries when it can. `recipes` must already be safe for this person.
 */
function drawDishes(recipes: Recipe[], context: ScoringContext, goal: EatingProfile["objectif"], random: Random, limit = 3): Suggestion[] {
  let dishes = recipes.map((r) => scoreRecipe(r, context));
  if (goal === "prise_de_masse") {
    dishes = dishes.sort((a, b) => b.proteines - a.proteines).slice(0, Math.max(limit, Math.ceil(dishes.length / 2)));
  }
  for (let i = dishes.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [dishes[i], dishes[j]] = [dishes[j]!, dishes[i]!];
  }
  const seen = new Set<string>();
  const rank = new Map<string, number>(dishes.map((d): [string, number] => {
    const again = seen.has(d.cuisineId);
    seen.add(d.cuisineId);
    // What this kitchen cannot cook comes last, then a second dish from the same country. The sort keeps the drawn order.
    return [d.recetteId, (d.fonctionsManquantes.length > 0 ? 2 : 0) + (again ? 1 : 0)];
  }));
  return dishes.sort((a, b) => rank.get(a.recetteId)! - rank.get(b.recetteId)!).slice(0, limit);
}

export function suggest(table: Table, cuisineId: string | null, random: Random = Math.random): SuggestionsResult {
  const { recipes, all, context, eating } = table;
  if (cuisineId !== null && !table.cuisines.some((c) => c.id === cuisineId)) throw fail("introuvable", "Cette cuisine n'est pas disponible.");
  const inCuisine = (list: Recipe[]) => (cuisineId === null ? list : list.filter((r) => r.cuisineId === cuisineId));
  const chosen = inCuisine(recipes);
  const ecartes = inCuisine(all).length - chosen.length;
  if (chosen.length > 0) {
    const favourites = cuisineId === null ? eating.cuisines : new Set<string>();
    const plats = context.pantry.size === 0
      ? drawDishes(chosen, context, eating.objectif, random)
      : rankRecipes(chosen, context, 3, favourites, eating.objectif);
    return { plats: withRemovals(table, plats), aucuneRecettePourCuisine: false, ecartes };
  }
  // Never invent: say there is nothing, and offer the closest validated recipe.
  return { plats: withRemovals(table, rankRecipes(recipes, context, 1)), aucuneRecettePourCuisine: cuisineId !== null, ecartes };
}

export const proposerPlats = onCall({ ...CALLABLE, maxInstances: 10 }, async (request) => {
  const uid = requireUid(request);
  const { cuisineId } = asObject(request.data);
  return suggestDishes(database(), uid, cuisineId == null ? null : asId(cuisineId, "cuisineId"));
});
