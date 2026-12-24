import { readFileSync } from "node:fs";
import type { Appliance, Ingredient, Recipe } from "./model.js";

export interface SeedRecipe extends Recipe {
  portionsDeBase: number;
  /** What the dish is, how it tastes and where it comes from: one or two sentences. */
  description?: string;
  description_en?: string;
  astuce?: string;
  astuce_en?: string;
  etapes: { texte: string; texte_en?: string; minuteur: number | null }[];
  statut: "validee" | "brouillon";
  validee_par: string | null;
  validee_par_nom: string | null;
  version: number;
}
export interface SeedCuisine {
  id: string; nom: string; pays: string; drapeau: string; actif: boolean; ressourcesIds: string[];
}

const read = <T>(name: string): T =>
  JSON.parse(readFileSync(new URL(`../../seed/${name}.json`, import.meta.url), "utf8")) as T;

export const seedIngredients = () => read<Ingredient[]>("ingredients");
export const seedAppliances = () => read<Appliance[]>("appareils");
export const seedCuisines = () => read<SeedCuisine[]>("cuisines");
export const seedRecipes = () => read<SeedRecipe[]>("recettes");
