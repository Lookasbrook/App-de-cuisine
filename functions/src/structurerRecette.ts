import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asId, asObject, asText, database, fail, readRoles, requireUid } from "./common.js";
import { aiProvider, aiSecrets } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import {
  COOKING_FUNCTIONS, DIFFICULTIES, UNITS, isOneOf, loadIngredients, strings,
  type Difficulty, type Ingredient, type Unit,
} from "./model.js";
import { PROMPT_VERSION, structureRecipePrompt } from "./prompts/index.js";
import { withQuota } from "./quota.js";

export interface StructuredRecipe {
  fiche: {
    titre: string | null;
    portionsDeBase: number | null;
    temps: number | null;
    niveau: Difficulty | null;
    fonctionsRequises: string[];
    ingredients: { ingredientId: string; quantite: number | null; unite: Unit | null; optionnel: boolean }[];
    etapes: { texte: string; minuteur: number | null }[];
  };
  aCompleter: string[];
  nonReconnus: string[];
}

const nullable = (type: string) => ({ type: [type, "null"] });
const SCHEMA = {
  type: "object",
  properties: {
    titre: nullable("string"),
    portionsDeBase: nullable("integer"),
    temps: nullable("integer"),
    niveau: nullable("string"),
    fonctionsRequises: { type: "array", items: { type: "string", enum: [...COOKING_FUNCTIONS] } },
    ingredients: {
      type: "array",
      items: {
        type: "object",
        properties: { id: { type: "string" }, quantite: nullable("number"), unite: nullable("string"), optionnel: { type: "boolean" } },
        required: ["id", "quantite", "unite", "optionnel"],
      },
    },
    etapes: {
      type: "array",
      items: {
        type: "object",
        properties: { texte: { type: "string" }, minuteur: nullable("integer") },
        required: ["texte", "minuteur"],
      },
    },
    nonReconnus: { type: "array", items: { type: "string" } },
  },
  required: ["titre", "portionsDeBase", "temps", "niveau", "fonctionsRequises", "ingredients", "etapes", "nonReconnus"],
};

const integer = (value: unknown, min: number, max: number) =>
  typeof value === "number" && Number.isInteger(value) && value >= min && value <= max ? value : null;

export function cleanStructuredRecipe(answer: unknown, list: Map<string, Ingredient>): StructuredRecipe {
  const raw = answer as Record<string, unknown>;
  if (!Array.isArray(raw.ingredients) || !Array.isArray(raw.etapes)) throw new Error("fiche incomplète");
  const unknown = strings(raw.nonReconnus);
  const ingredients: StructuredRecipe["fiche"]["ingredients"] = [];
  for (const item of raw.ingredients as Record<string, unknown>[]) {
    if (typeof item?.id !== "string") continue;
    if (!list.has(item.id)) unknown.push(item.id);
    else if (!ingredients.some((i) => i.ingredientId === item.id)) {
      ingredients.push({
        ingredientId: item.id,
        quantite: typeof item.quantite === "number" && item.quantite > 0 ? item.quantite : null,
        unite: isOneOf(UNITS, item.unite) ? item.unite : null,
        optionnel: item.optionnel === true,
      });
    }
  }
  const title = typeof raw.titre === "string" ? raw.titre.trim().slice(0, 120) : "";
  const fiche = {
    titre: title || null,
    portionsDeBase: integer(raw.portionsDeBase, 1, 50),
    temps: integer(raw.temps, 1, 1440),
    niveau: isOneOf(DIFFICULTIES, raw.niveau) ? raw.niveau : null,
    fonctionsRequises: strings(raw.fonctionsRequises).filter((f) => isOneOf(COOKING_FUNCTIONS, f)),
    ingredients: ingredients.slice(0, 60),
    etapes: (raw.etapes as Record<string, unknown>[])
      .filter((e) => typeof e?.texte === "string" && e.texte.trim() !== "")
      .map((e) => ({ texte: String(e.texte).trim(), minuteur: integer(e.minuteur, 1, 86_400) }))
      .slice(0, 40),
  };
  const missing = (["titre", "portionsDeBase", "temps", "niveau"] as const).filter((k) => fiche[k] === null) as string[];
  if (fiche.ingredients.length === 0 || fiche.ingredients.some((i) => i.quantite === null || i.unite === null)) missing.push("ingredients");
  if (fiche.etapes.length === 0) missing.push("etapes");
  return { fiche, aCompleter: missing, nonReconnus: [...new Set(unknown)].slice(0, 60) };
}

export async function structureRecipe(
  deps: { db: Firestore; ai: () => AiProvider }, uid: string, data: unknown,
): Promise<StructuredRecipe> {
  const input = asObject(data);
  const cuisineId = asId(input.cuisineId, "cuisineId");
  const text = asText(input.texte, "texte", 20, 15_000);
  const roles = await readRoles(deps.db, uid);
  if (!roles.admin && !roles.ressource.includes(cuisineId)) throw fail("role_requis", "Réservé à la personne ressource de cette cuisine.");
  return withQuota(deps.db, uid, "structurerRecette", async () => {
    const list = await loadIngredients(deps.db);
    const result = await askAi(
      deps.ai(),
      {
        task: "structurer_recette", instructions: structureRecipePrompt(list.values()),
        content: `<explication>\n${text}\n</explication>`, schema: SCHEMA,
      },
      (answer) => cleanStructuredRecipe(answer, list),
    );
    console.info("recette_structuree", { version: PROMPT_VERSION, aCompleter: result.aCompleter.length });
    return result;
  });
}

export const structurerRecette = onCall(
  { ...CALLABLE, secrets: aiSecrets, timeoutSeconds: 90, maxInstances: 5 },
  (request) => {
    const uid = requireUid(request);
    return structureRecipe({ db: database(), ai: aiProvider }, uid, request.data);
  },
);
