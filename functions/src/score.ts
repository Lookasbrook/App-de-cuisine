import { addDays } from "./common.js";
import type { Ingredient, PantryItem, Recipe, SubstituteLevel } from "./model.js";

/** Formula documented in docs/FUNCTIONS_API.md. No AI here. */
const LEVEL_VALUE: Record<SubstituteLevel, number> = { equivalent: 0.9, proche: 0.7, depannage: 0.4 };
const MISSING_EQUIPMENT_FACTOR = 0.5;
const EXPIRY_WINDOW_DAYS = 3;
const EXPIRY_BONUS = 0.1;
const MAX_EXPIRY_BONUS = 0.2;

export interface Suggestion {
  recetteId: string;
  cuisineId: string;
  titre: string;
  photo: string | null;
  temps: number;
  niveau: string;
  faisabilite: number;
  score: number;
  aUtiliserVite: string[];
  manquants: string[];
  remplaces: { ingredientId: string; par: string; niveau: SubstituteLevel }[];
  fonctionsManquantes: string[];
}

export interface ScoringContext {
  ingredients: Map<string, Ingredient>;
  pantry: Map<string, PantryItem>;
  /** Cooking functions the user has, or null when equipment was never declared. */
  functions: Set<string> | null;
  today: string;
  /** Ingredients this person must not eat: never counted as owned, never offered as a substitute. */
  unsafe?: Set<string>;
}

const round = (value: number) => Math.round(value * 1000) / 1000;

export function scoreRecipe(recipe: Recipe, context: ScoringContext): Suggestion {
  const { pantry, today } = context;
  const usable = (id: string) => {
    const item = pantry.get(id);
    if (context.unsafe?.has(id)) return false;
    return item !== undefined && (item.peremption === null || item.peremption >= today);
  };
  const requested = new Set(recipe.ingredients.map((i) => i.ingredientId));
  const required = [...new Set(recipe.ingredients.filter((i) => !i.optionnel).map((i) => i.ingredientId))];
  const used = new Set([...requested].filter(usable));

  // Best levels are served first; one pantry item replaces one ingredient only.
  const candidates = required
    .filter((id) => !usable(id))
    .flatMap((id) => (context.ingredients.get(id)?.substituts ?? []).map((s) => ({ id, by: s.ingredientId, level: s.niveau })))
    .filter((c) => usable(c.by) && !requested.has(c.by))
    .sort((a, b) => LEVEL_VALUE[b.level] - LEVEL_VALUE[a.level]);
  const replaced = new Map<string, { par: string; niveau: SubstituteLevel }>();
  for (const { id, by, level } of candidates) {
    if (replaced.has(id) || used.has(by)) continue;
    replaced.set(id, { par: by, niveau: level });
    used.add(by);
  }

  const total = required.reduce((sum, id) => {
    const substitute = replaced.get(id);
    return sum + (usable(id) ? 1 : substitute ? LEVEL_VALUE[substitute.niveau] : 0);
  }, 0);
  const feasibility = total / required.length;
  const limit = addDays(today, EXPIRY_WINDOW_DAYS);
  const expiring = [...used].filter((id) => {
    const day = pantry.get(id)?.peremption;
    return day != null && day <= limit;
  });
  const missingFunctions = context.functions
    ? recipe.fonctionsRequises.filter((f) => !context.functions!.has(f))
    : [];
  const bonus = Math.min(MAX_EXPIRY_BONUS, expiring.length * EXPIRY_BONUS);

  return {
    recetteId: recipe.id,
    cuisineId: recipe.cuisineId,
    titre: recipe.titre,
    photo: recipe.photo,
    temps: recipe.temps,
    niveau: recipe.niveau,
    faisabilite: round(feasibility),
    score: round(feasibility * (missingFunctions.length > 0 ? MISSING_EQUIPMENT_FACTOR : 1) + bonus),
    aUtiliserVite: expiring,
    manquants: required.filter((id) => !usable(id) && !replaced.has(id)),
    remplaces: [...replaced].map(([ingredientId, s]) => ({ ingredientId, ...s })),
    fonctionsManquantes: missingFunctions,
  };
}

/** Small nudge for the cuisines the person loves: feasibility still decides. */
const FAVOURITE_BONUS = 0.05;

export function rankRecipes(recipes: Recipe[], context: ScoringContext, limit = 3, favourites: Set<string> = new Set()): Suggestion[] {
  return recipes
    .map((recipe) => scoreRecipe(recipe, context))
    .map((s) => (favourites.has(s.cuisineId) ? { ...s, score: round(s.score + FAVOURITE_BONUS) } : s))
    .sort((a, b) =>
      b.score - a.score || a.manquants.length - b.manquants.length || a.temps - b.temps || a.recetteId.localeCompare(b.recetteId))
    .slice(0, limit);
}
