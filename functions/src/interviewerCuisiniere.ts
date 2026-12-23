import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asId, asObject, asText, database, fail, readRoles, requireUid } from "./common.js";
import { aiProvider, aiSecrets, usesDemoAi } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { isOneOf, loadIngredients, type Ingredient } from "./model.js";
import { cookInterviewPrompt } from "./prompts/index.js";
import { withQuota } from "./quota.js";
import { loadNotes, parseSteps } from "./repondreQuestion.js";

export const RUBRIQUES = ["ingredients", "cuisson", "assaisonnement", "conservation"] as const;
export type InterviewRubrique = (typeof RUBRIQUES)[number];

const MAX_HISTORY = 10;

export interface InterviewTurnResult {
  question: string;
  noteProposee: string | null;
  etape: number | null;
  modifierRecette: boolean;
  raisonModification: string | null;
  versionRecette: number;
  demo: boolean;
}

export interface SaveNoteResult {
  noteId: string;
  versionRecette: number;
  /** A cook's note waits for the admin before the AI reads it. */
  statut: "approuvee" | "en_attente";
}

/** Fifteen minutes of fast dictation, in characters: a little more than the 15 000 the app lets through. */
const MAX_REPONSE = 16_000;

const SCHEMA = {
  type: "object",
  properties: {
    question: { type: "string" },
    noteProposee: { type: ["string", "null"] },
    etape: { type: ["integer", "null"] },
    modifierRecette: { type: "boolean" },
    raisonModification: { type: ["string", "null"] },
  },
  required: ["question", "noteProposee", "etape", "modifierRecette", "raisonModification"],
};

export function parseInterviewReply(value: unknown, stepCount: number): Omit<InterviewTurnResult, "versionRecette" | "demo"> {
  const raw = value as Record<string, unknown>;
  const question = typeof raw?.question === "string" ? raw.question.trim().slice(0, 400) : "";
  const modifierRecette = raw?.modifierRecette === true;
  const noteRaw = typeof raw?.noteProposee === "string" ? raw.noteProposee.trim().slice(0, 500) : "";
  const noteProposee = !modifierRecette && noteRaw ? noteRaw : null;
  const raisonRaw = typeof raw?.raisonModification === "string" ? raw.raisonModification.trim().slice(0, 400) : "";
  const raisonModification = modifierRecette && raisonRaw ? raisonRaw : null;
  const etape = Number.isInteger(raw?.etape) && (raw.etape as number) >= 0 && (raw.etape as number) < stepCount
    ? (raw.etape as number)
    : null;
  return { question, noteProposee, etape, modifierRecette, raisonModification };
}

function parseHistory(raw: unknown): { question: string; reponse: string }[] {
  if (!Array.isArray(raw)) return [];
  return raw.slice(-MAX_HISTORY).flatMap((item) => {
    const o = item as { question?: unknown; reponse?: unknown } | null;
    if (typeof o?.question !== "string" || typeof o?.reponse !== "string") return [];
    return [{ question: o.question.trim().slice(0, 300), reponse: o.reponse.trim().slice(0, 1200) }];
  });
}

/** The ids of the ingredients written in a recipe. */
export function declaredIngredientIds(value: unknown): Set<string> {
  return new Set(
    (Array.isArray(value) ? value as Record<string, unknown>[] : [])
      .map((i) => i?.ingredientId)
      .filter((id): id is string => typeof id === "string"),
  );
}

/** Normalizes French text for accent-, ligature-, and apostrophe-insensitive word matching. */
function normalizeText(value: string): string {
  return value
    .toLowerCase()
    .replace(/[’‘]/g, "'")
    .replace(/œ/g, "oe")
    .replace(/æ/g, "ae")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "");
}

/**
 * Checks whether a free-text note names an allergen-tagged catalogue ingredient that is NOT declared in the recipe.
 * Matches all catalogue names longest-first in a single pass so e.g. declared "beurre" cannot mask undeclared
 * "beurre d'arachide", while declared "beurre d'arachide" still consumes its span before undeclared "beurre".
 */
export function findUndeclaredAllergenIngredient(
  texte: string,
  recipeIngredientIds: Set<string>,
  ingredientsMap: Map<string, Ingredient>,
): string | null {
  const byName = new Map<string, Ingredient[]>();
  for (const ingredient of ingredientsMap.values()) {
    for (const raw of [ingredient.nom, ingredient.nom_en ?? "", ...ingredient.synonymes]) {
      const norm = normalizeText(raw.trim());
      if (norm.length < 3) continue;
      let list = byName.get(norm);
      if (!list) {
        list = [];
        byName.set(norm, list);
      }
      if (!list.includes(ingredient)) list.push(ingredient);
    }
  }
  const entries = [...byName.entries()].sort((a, b) => b[0].length - a[0].length);
  let remaining = normalizeText(texte);

  for (const [name, matches] of entries) {
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    // Allow simple French/English plural suffix (s/x) on the matched term.
    const pattern = new RegExp(`(^|[^a-z0-9])${escaped}[sx]?(?=[^a-z0-9]|$)`, "gi");
    if (!pattern.test(remaining)) continue;
    const isDeclared = matches.some((m) => recipeIngredientIds.has(m.id));
    if (!isDeclared) {
      const allergen = matches.find((m) => m.allergenes && m.allergenes.length > 0);
      if (allergen) return allergen.nom;
    }
    remaining = remaining.replace(pattern, "$1 ");
  }
  return null;
}

export async function runCookInterview(
  deps: { db: Firestore; ai: () => AiProvider; demo?: boolean },
  uid: string,
  data: unknown,
): Promise<InterviewTurnResult> {
  const input = asObject(data);
  const recipeId = asId(input.recipeId, "recipeId");
  const rubrique = input.rubrique;
  if (!isOneOf(RUBRIQUES, rubrique)) throw fail("entree_invalide", "Rubrique invalide.");
  const reponse = typeof input.reponse === "string" && input.reponse.trim()
    ? asText(input.reponse, "reponse", 1, MAX_REPONSE)
    : null;
  const questionCourante = typeof input.questionCourante === "string" && input.questionCourante.trim()
    ? input.questionCourante.trim().slice(0, 400)
    : null;
  const historique = parseHistory(input.historique);

  const [roles, recipeSnap] = await Promise.all([readRoles(deps.db, uid), deps.db.doc(`recettes/${recipeId}`).get()]);
  const recipe = recipeSnap.data();
  if (!recipe || recipe.statut !== "validee") {
    throw fail("introuvable", "Publie d’abord cette recette avant de l’affiner avec l’IA.");
  }
  const cuisineId = String(recipe.cuisineId ?? "");
  if (!roles.admin && !roles.ressource.includes(cuisineId)) {
    throw fail("role_requis", "Seule une cuisinière de cette cuisine peut affiner cette recette.");
  }
  const version = typeof recipe.version === "number" ? recipe.version : 1;

  return withQuota(deps.db, uid, "interviewerCuisiniere", async () => {
    const [notes, ingredientsMap] = await Promise.all([loadNotes(deps.db, recipeId, version), loadIngredients(deps.db)]);
    const steps = parseSteps(recipe.etapes);
    const ingredients = (Array.isArray(recipe.ingredients) ? recipe.ingredients as Record<string, unknown>[] : [])
      .filter((i) => typeof i?.ingredientId === "string")
      .map((i) => ({
        nom: ingredientsMap.get(i.ingredientId as string)?.nom ?? (i.ingredientId as string),
        quantite: i.quantite ?? null,
        unite: i.unite ?? null,
        optionnel: i.optionnel === true,
      }));
    const payload = JSON.stringify({
      titre: String(recipe.titre ?? ""),
      rubrique,
      ingredients,
      // The interview is in French: the English copy of each step would only double the text.
      etapes: steps.map(({ texte, minuteur }) => ({ texte, minuteur })),
      astuce: typeof recipe.astuce === "string" ? recipe.astuce : null,
      notesExistantes: notes.map((n) => ({ texte: n.texte, etape: n.etape })),
      historique,
      questionCourante,
      reponse,
    });
    const parsed = await askAi(
      deps.ai(),
      { task: "interviewer_cuisiniere", instructions: cookInterviewPrompt(rubrique), content: payload, schema: SCHEMA },
      (value) => parseInterviewReply(value, steps.length),
    );
    return { ...parsed, versionRecette: version, demo: deps.demo ?? false };
  });
}

export async function saveInterviewNote(db: Firestore, uid: string, data: unknown): Promise<SaveNoteResult> {
  const input = asObject(data);
  const recipeId = asId(input.recipeId, "recipeId");
  const rubrique = input.rubrique;
  if (!isOneOf(RUBRIQUES, rubrique)) throw fail("entree_invalide", "Rubrique invalide.");
  const texte = asText(input.texte, "texte", 5, 600);
  const question = typeof input.question === "string" ? input.question.trim().slice(0, 400) : "";
  const expectedVersion = typeof input.versionRecette === "number" ? input.versionRecette : null;
  const etape = input.etape == null ? null : (Number.isInteger(input.etape) ? input.etape as number : -1);
  if (etape !== null && (etape < 0 || etape > 39)) throw fail("entree_invalide", "Étape invalide.");

  const [roles, authorSnap, ingredientsMap] = await Promise.all([
    readRoles(db, uid),
    db.doc(`users/${uid}`).get(),
    loadIngredients(db),
  ]);
  const author = authorSnap.get("nom");

  return db.runTransaction(async (transaction) => {
    const recipeRef = db.doc(`recettes/${recipeId}`);
    const recipeSnap = await transaction.get(recipeRef);
    const recipe = recipeSnap.data();
    if (!recipe || recipe.statut !== "validee") {
      throw fail("introuvable", "Cette recette n’est plus publiée.");
    }
    const cuisineId = String(recipe.cuisineId ?? "");
    if (!roles.admin && !roles.ressource.includes(cuisineId)) {
      throw fail("role_requis", "Seule une cuisinière de cette cuisine peut documenter cette recette.");
    }
    if (findUndeclaredAllergenIngredient(texte, declaredIngredientIds(recipe.ingredients), ingredientsMap)) {
      throw fail(
        "entree_invalide",
        "Cette note mentionne un ingrédient allergène absent de la fiche : ajoute-le dans la recette.",
      );
    }
    const currentVersion = typeof recipe.version === "number" ? recipe.version : 1;
    if (expectedVersion !== null && expectedVersion !== currentVersion) {
      throw fail("deja_traitee", "La recette a été modifiée pendant l’entretien. Rouvre l’entretien pour enregistrer sur la nouvelle version.");
    }
    const stepCount = parseSteps(recipe.etapes).length;
    if (etape !== null && etape >= stepCount) {
      throw fail("entree_invalide", "Étape invalide.");
    }
    const noteRef = db.collection(`recettes/${recipeId}/notes`).doc();
    const statut = roles.admin ? "approuvee" as const : "en_attente" as const;
    const shared = {
      texte,
      question,
      rubrique,
      etape,
      cuisineId,
      versionRecette: currentVersion,
      auteurId: uid,
      auteurNom: typeof author === "string" ? author.slice(0, 80) : null,
      statut,
      creeLe: FieldValue.serverTimestamp(),
    };
    transaction.set(noteRef, { ...shared, source: "interview" });
    if (!roles.admin) {
      transaction.set(db.doc(`contributions/${noteRef.id}`), {
        ...shared, type: "note", noteId: noteRef.id, recetteId: recipeId, recetteTitre: String(recipe.titre ?? ""),
      });
    }
    return { noteId: noteRef.id, versionRecette: currentVersion, statut };
  });
}

export const interviewerCuisiniere = onCall(
  { ...CALLABLE, secrets: aiSecrets, timeoutSeconds: 60, memory: "512MiB", maxInstances: 10 },
  (request) => runCookInterview({ db: database(), ai: aiProvider, demo: usesDemoAi() }, requireUid(request), request.data),
);

export const enregistrerNoteRecette = onCall(
  { ...CALLABLE, timeoutSeconds: 30, maxInstances: 10 },
  (request) => saveInterviewNote(database(), requireUid(request), request.data),
);
