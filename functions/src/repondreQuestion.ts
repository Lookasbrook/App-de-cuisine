import { FieldValue, Timestamp, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asId, asObject, asText, database, fail, requireUid } from "./common.js";
import { aiProvider, aiSecrets, usesDemoAi } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { isOneOf, strings } from "./model.js";
import { PROMPT_VERSION, answerQuestionPrompt } from "./prompts/index.js";
import { consumeQuota, refundQuota } from "./quota.js";

type Lang = "fr" | "en";
const LANGS = ["fr", "en"] as const;
/** Questions wait this long for a cook's review, then Firestore's TTL deletes them. */
export const QUESTION_TTL_DAYS = 60;
/** The notes sent to the model: the most recent first. */
export const MAX_NOTES = 30;

export interface Step {
  texte: string;
  minuteur: number | null;
}
export interface Note {
  id: string;
  texte: string;
  etape: number | null;
}
export interface AgentAnswer {
  reponse: string;
  /** Index of the step the answer comes from, from 0. */
  etape: number | null;
  horsFiche: boolean;
  notesUtilisees: string[];
}
export interface AskResult extends AgentAnswer {
  questionId: string | null;
}

export interface Deps {
  db: Firestore;
  ai: () => AiProvider;
}

const SCHEMA = {
  type: "object",
  properties: {
    reponse: { type: "string" },
    etape: { type: ["integer", "null"] },
    horsFiche: { type: "boolean" },
    notesUtilisees: { type: "array", items: { type: "string" } },
  },
  required: ["reponse", "etape", "horsFiche", "notesUtilisees"],
};

export function parseAnswer(value: unknown, steps: number, noteIds: Set<string>): AgentAnswer {
  const raw = value as Record<string, unknown>;
  const reponse = typeof raw?.reponse === "string" ? raw.reponse.trim() : "";
  if (!reponse || typeof raw.horsFiche !== "boolean") throw new Error("réponse invalide");
  const etape = Number.isInteger(raw.etape) && (raw.etape as number) >= 0 && (raw.etape as number) < steps ? (raw.etape as number) : null;
  return {
    reponse: reponse.slice(0, 600),
    etape,
    horsFiche: raw.horsFiche,
    notesUtilisees: [...new Set(strings(raw.notesUtilisees))].filter((id) => noteIds.has(id)),
  };
}

export function parseSteps(value: unknown): Step[] {
  return (Array.isArray(value) ? value : [])
    .map((s: { texte?: unknown; minuteur?: unknown }) => ({
      texte: typeof s?.texte === "string" ? s.texte : "",
      minuteur: typeof s?.minuteur === "number" ? s.minuteur : null,
    }))
    .filter((s) => s.texte);
}

/** The cooks' validated notes on a recipe, newest first. */
/** A cook's notes on this version of the recipe: once she edits it, notes written for the old steps stop counting. */
export async function loadNotes(db: Firestore, recipeId: string, version?: unknown): Promise<Note[]> {
  const snapshot = await db.collection(`recettes/${recipeId}/notes`).orderBy("creeLe", "desc").limit(MAX_NOTES).get();
  return snapshot.docs.filter((d) => {
    const noted = d.get("versionRecette");
    return noted === undefined || noted === null || version === undefined || noted === version;
  }).map((d) => ({
    id: d.id,
    texte: String(d.get("texte") ?? ""),
    etape: Number.isInteger(d.get("etape")) ? (d.get("etape") as number) : null,
  })).filter((n) => n.texte);
}

export interface RecipeContext {
  titre: string;
  cuisineId: string;
  data: Record<string, unknown>;
  steps: Step[];
  notes: Note[];
}

/** Only a validated recipe: a draft never leaves Firestore towards a user. */
export async function loadRecipeContext(db: Firestore, recipeId: string): Promise<RecipeContext> {
  const snapshot = await db.doc(`recettes/${recipeId}`).get();
  const data = snapshot.data();
  if (!data || data.statut !== "validee") throw fail("introuvable", "Cette recette n'existe plus.");
  return { titre: String(data.titre ?? ""), cuisineId: String(data.cuisineId ?? ""), data, steps: parseSteps(data.etapes), notes: await loadNotes(db, recipeId, data.version) };
}

/** The model sees the recipe and the notes as data, apart from the instructions. */
export function questionContent(context: RecipeContext, currentStep: number | null, question: string): string {
  const { data } = context;
  return JSON.stringify({
    titre: context.titre,
    portionsDeBase: data.portionsDeBase ?? null,
    temps: data.temps ?? null,
    ingredients: data.ingredients ?? [],
    substituts: data.substituts ?? [],
    etapes: context.steps,
    notes: context.notes,
    etapeCourante: currentStep,
    question,
  });
}

/** Asks the model about one recipe. Shared by the app and by the agent's test list. */
export async function answer(ai: AiProvider, context: RecipeContext, currentStep: number | null, question: string, lang: Lang): Promise<AgentAnswer> {
  return askAi(
    ai,
    { task: "repondre_question", instructions: answerQuestionPrompt(lang), content: questionContent(context, currentStep, question), schema: SCHEMA },
    (value) => parseAnswer(value, context.steps.length, new Set(context.notes.map((n) => n.id))),
  );
}

export async function askQuestion(deps: Deps, uid: string, data: unknown): Promise<AskResult> {
  const input = asObject(data);
  const recipeId = asId(input.recetteId, "recetteId");
  const question = asText(input.question, "question", 3, 300);
  const lang: Lang = isOneOf(LANGS, input.langue) ? input.langue : "fr";
  const context = await loadRecipeContext(deps.db, recipeId);
  const raw = input.etape;
  const currentStep = Number.isInteger(raw) && (raw as number) >= 0 && (raw as number) < context.steps.length ? (raw as number) : null;
  // Remote switch, checked here because an old app or a direct call would ignore the app's own flag.
  if ((await deps.db.doc("config/app").get()).get("agentActif") === false) {
    throw fail("agent_coupe", "L'assistant fait une pause. La recette reste complète : suis les étapes.");
  }
  await consumeQuota(deps.db, uid, "repondreQuestion");
  let result: AgentAnswer;
  try {
    result = await answer(deps.ai(), context, currentStep, question, lang);
  } catch (error) {
    await refundQuota(deps.db, uid, "repondreQuestion").catch((e: unknown) => console.error("quota_refund", { error: (e as Error).name }));
    throw error;
  }
  // Kept without the author's id: the cook reviews the question, not the person.
  // A failed log must not cost the person an answer already made.
  const ref = await deps.db.collection("questionsAgent").add({
    recetteId: recipeId, recetteTitre: context.titre, cuisineId: context.cuisineId,
    etapeCourante: currentStep, question, reponse: result.reponse, etapeCitee: result.etape, horsFiche: result.horsFiche,
    notesUtilisees: result.notesUtilisees, langue: lang, versionConsignes: PROMPT_VERSION,
    statut: "a_noter", creeLe: FieldValue.serverTimestamp(),
    expireLe: Timestamp.fromMillis(Date.now() + QUESTION_TTL_DAYS * 86_400_000),
  }).catch((error: unknown) => {
    console.error("question_agent_log", { error: (error as Error).name });
    return null;
  });
  console.info("question_agent", { version: PROMPT_VERSION, horsFiche: result.horsFiche, notes: result.notesUtilisees.length });
  return { questionId: ref?.id ?? null, ...result };
}

export const repondreQuestion = onCall(
  { region: REGION, secrets: aiSecrets, timeoutSeconds: 60, memory: "512MiB", maxInstances: 10 },
  async (request) => ({
    ...(await askQuestion({ db: database(), ai: aiProvider }, requireUid(request), request.data)),
    // Shown in the app as « réponse de démonstration », so nobody mistakes it for the real assistant.
    demo: usesDemoAi(),
  }),
);
