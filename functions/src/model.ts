import { CACHE_MS, remember } from "./cache.js";
import type { Firestore } from "firebase-admin/firestore";

export const LEVELS = ["equivalent", "proche", "depannage"] as const;
export type SubstituteLevel = (typeof LEVELS)[number];
export const ZONES = ["frigo", "congelateur", "garde_manger", "epices"] as const;
export type Zone = (typeof ZONES)[number];
export const UNITS = ["g", "ml", "unite", "c_a_soupe", "c_a_the", "pincee"] as const;
export type Unit = (typeof UNITS)[number];
export const DIFFICULTIES = ["facile", "moyen", "difficile"] as const;
export type Difficulty = (typeof DIFFICULTIES)[number];
export const COOKING_FUNCTIONS = [
  "cuire_four", "cuire_plaque", "mijoter", "rechauffer", "frire_air",
  "cuire_pression", "cuire_riz", "mixer", "hacher", "griller",
] as const;

export interface Ingredient {
  id: string;
  nom: string;
  /** English name, shown when the person chose English (translation to be checked by a person). */
  nom_en?: string;
  synonymes: string[];
  rayon: "supermarche" | "epicerie_specialisee";
  zoneParDefaut: Zone;
  substituts: { ingredientId: string; niveau: SubstituteLevel }[];
  /** Where to buy it, in one or two short sentences: on every spice (`epices`) and on what is hard to find. */
  ouTrouver?: string;
  ouTrouver_en?: string;
  /** Health Canada priority allergens it contains. */
  allergenes?: string[];
  /** viande, porc, poisson or fruits_de_mer, for diets. */
  animal?: string | null;
}

export type Diet = "tout" | "sans_porc" | "pescetarien" | "vegetarien";

/** What the person said about how they eat (users/{uid}.preferences). */
export interface EatingProfile {
  allergies: Set<string>;
  regime: Diet;
  cuisines: Set<string>;
  /** Ingredient ids the person does not eat, for any other reason: excluded exactly like an allergen. */
  exclus: Set<string>;
  objectif: Goal;
}

/** No weight-loss goal: that belongs with a health professional. */
export const GOALS = ["equilibre", "prise_de_masse"] as const;
export type Goal = (typeof GOALS)[number];
export const DIETS = ["tout", "sans_porc", "pescetarien", "vegetarien"] as const;

/** The allergens the app lets people pick (Health Canada's priority allergens). */
export const ALLERGENS = [
  "arachides", "fruits_a_coque", "sesame", "lait", "oeufs", "poisson",
  "crustaces_mollusques", "soja", "ble", "moutarde", "sulfites",
] as const;

/**
 * Fails closed: a field that is present but unreadable is treated as the strictest answer
 * (every allergen, vegetarian), never as "no restriction". `malformed` says it happened, for the logs.
 */
export function parseEatingProfile(value: unknown): EatingProfile & { malformed: boolean } {
  const p = (typeof value === "object" && value !== null ? value : {}) as Record<string, unknown>;
  let malformed = false;
  let allergies: Set<string>;
  if (p.allergies === undefined || p.allergies === null) {
    allergies = new Set();
  } else if (Array.isArray(p.allergies) && p.allergies.every((a) => isOneOf(ALLERGENS, a))) {
    allergies = new Set(p.allergies as string[]);
  } else {
    malformed = true;
    allergies = new Set(ALLERGENS);
  }
  let regime: Diet = "tout";
  if (p.regime !== undefined && p.regime !== null) {
    if (isOneOf(DIETS, p.regime)) regime = p.regime;
    else {
      malformed = true;
      regime = "vegetarien";
    }
  }
  let exclus = new Set<string>();
  if (Array.isArray(p.exclus) && p.exclus.every((id) => typeof id === "string")) {
    exclus = new Set(p.exclus as string[]);
  } else if (p.exclus !== undefined && p.exclus !== null) {
    // Which ingredients were meant is unknown: only the strictest profile is sure to leave them out.
    malformed = true;
    allergies = new Set(ALLERGENS);
    regime = "vegetarien";
  }
  return {
    allergies, regime, cuisines: new Set(strings(p.cuisines)), exclus,
    objectif: isOneOf(GOALS, p.objectif) ? p.objectif : "equilibre", malformed,
  };
}

export function dietExcludes(regime: Diet, animal: string | null | undefined): boolean {
  switch (regime) {
    case "tout": return false;
    case "sans_porc": return animal === "porc";
    case "pescetarien": return animal === "viande" || animal === "porc";
    case "vegetarien": return animal != null;
  }
}

/** True when this person must not eat it. */
export function unsafeFor(ingredient: Ingredient | undefined, profile: EatingProfile): boolean {
  // Fail closed here too: an ingredient missing from the list could be one they excluded.
  if (profile.exclus.size > 0 && (!ingredient || profile.exclus.has(ingredient.id))) return true;
  const restricted = profile.allergies.size > 0 || profile.regime !== "tout";
  if (!restricted) return false;
  // Fail closed: an ingredient whose tags were never checked is not offered to someone with a restriction.
  if (!ingredient) return true;
  if (profile.allergies.size > 0 && !Array.isArray(ingredient.allergenes)) return true;
  if (profile.regime !== "tout" && ingredient.animal === undefined) return true;
  return (ingredient.allergenes ?? []).some((a) => profile.allergies.has(a)) || dietExcludes(profile.regime, ingredient.animal);
}

export interface RecipeIngredient {
  ingredientId: string;
  quantite: number;
  unite: Unit;
  optionnel: boolean;
}

export interface Recipe {
  id: string;
  titre: string;
  titre_en?: string;
  cuisineId: string;
  temps: number;
  niveau: Difficulty;
  fonctionsRequises: string[];
  ingredients: RecipeIngredient[];
  portionsDeBase: number;
  /** Asset path (assets/photos/…) or https URL of the dish photo; null when the cook has not added one. */
  photo: string | null;
}

export interface Appliance {
  id: string;
  nom: string;
  nom_en?: string;
  type: "cuisson" | "preparation";
  fonctions: string[];
}

export interface PantryItem {
  zone: string;
  peremption: string | null;
}

export function isOneOf<T extends string>(values: readonly T[], value: unknown): value is T {
  return typeof value === "string" && (values as readonly string[]).includes(value);
}

export function strings(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((v): v is string => typeof v === "string") : [];
}

/** When each document was last changed, by path: tells whether what is in memory is still true. */
export type Stamps = Map<string, FirebaseFirestore.Timestamp>;
export const stamps = (docs: FirebaseFirestore.QueryDocumentSnapshot[]): Stamps => new Map(docs.map((d) => [d.ref.path, d.updateTime]));

async function readIngredients(db: Firestore): Promise<{ ingredients: Map<string, Ingredient>; stamps: Stamps }> {
  const { docs } = await db.collection("ingredients").get();
  return { ingredients: new Map(docs.map((d) => [d.id, { ...(d.data() as Omit<Ingredient, "id">), id: d.id }])), stamps: stamps(docs) };
}

/** Always read again: allergies are decided on it. */
export const loadIngredients = async (db: Firestore): Promise<Map<string, Ingredient>> => (await readIngredients(db)).ingredients;

/** From memory. Whoever uses it checks the stamps of what is about to be shown. */
export const rememberedIngredients = (db: Firestore) => remember(db, "ingredients", CACHE_MS.catalogue, () => readIngredients(db));

export const loadAppliances = (db: Firestore): Promise<Appliance[]> => remember(db, "appareils", CACHE_MS.catalogue, async () => {
  const snapshot = await db.collection("appareils").get();
  return snapshot.docs.map((d) => ({ ...(d.data() as Omit<Appliance, "id">), id: d.id }));
});

/** Security rules cannot check list items, so a malformed recipe is dropped here. */
export function parseRecipe(id: string, data: Record<string, unknown>): Recipe | null {
  const { titre, cuisineId, temps, niveau, ingredients } = data;
  if (typeof titre !== "string" || typeof cuisineId !== "string" || typeof temps !== "number") return null;
  if (!isOneOf(DIFFICULTIES, niveau) || !Array.isArray(ingredients)) return null;
  const parsed: RecipeIngredient[] = [];
  for (const raw of ingredients as Partial<RecipeIngredient>[]) {
    if (typeof raw?.ingredientId !== "string") return null;
    parsed.push({
      ingredientId: raw.ingredientId,
      quantite: typeof raw.quantite === "number" ? raw.quantite : 0,
      unite: isOneOf(UNITS, raw.unite) ? raw.unite : "unite",
      optionnel: raw.optionnel === true,
    });
  }
  if (!parsed.some((i) => !i.optionnel)) return null;
  const english = typeof data.titre_en === "string" && data.titre_en.trim() ? { titre_en: data.titre_en } : {};
  return { id, titre, ...english, cuisineId, temps, niveau, fonctionsRequises: strings(data.fonctionsRequises), ingredients: parsed, photo: parsePhoto(data.photo),
    portionsDeBase: typeof data.portionsDeBase === "number" && data.portionsDeBase > 0 ? data.portionsDeBase : 4 };
}

/** Only app assets or https images: never an arbitrary scheme. */
export function parsePhoto(value: unknown): string | null {
  if (typeof value !== "string") return null;
  return /^assets\/photos\/[a-z0-9-]+\.jpg$/.test(value) || /^https:\/\/\S+$/.test(value) ? value : null;
}

export function parsePantry(value: unknown): Map<string, PantryItem> {
  const pantry = new Map<string, PantryItem>();
  if (typeof value !== "object" || value === null) return pantry;
  for (const [id, raw] of Object.entries(value as Record<string, Partial<PantryItem> | null>)) {
    const day = raw?.peremption;
    pantry.set(id, {
      zone: typeof raw?.zone === "string" ? raw.zone : "garde_manger",
      peremption: typeof day === "string" && /^\d{4}-\d{2}-\d{2}$/.test(day) ? day : null,
    });
  }
  return pantry;
}
