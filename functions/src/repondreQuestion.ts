import { FieldValue, Timestamp, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asId, asObject, asText, database, fail, montrealDay, requireUid } from "./common.js";
import { scaleStep } from "./etapes.js";
import { aiProvider, aiSecrets, usesDemoAi } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { isOneOf, loadIngredients, parseEatingProfile, parsePantry, strings, unsafeFor, type EatingProfile, type Ingredient } from "./model.js";
import { PROMPT_VERSION, answerQuestionPrompt } from "./prompts/index.js";
import { withQuota } from "./quota.js";

type Lang = "fr" | "en";
const LANGS = ["fr", "en"] as const;
/** Questions wait this long for a cook's review, then Firestore's TTL deletes them. */
export const QUESTION_TTL_DAYS = 60;
/** The notes sent to the model: the most recent first. */
export const MAX_NOTES = 30;

export interface Step {
  texte: string;
  texte_en?: string;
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
  /** Seconds of the timer to offer. The app only starts it when the person taps it. */
  minuteur?: number;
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
    minuteur: { type: ["integer", "null"] },
  },
  required: ["reponse", "etape", "horsFiche", "notesUtilisees"],
};

/** From ten seconds to four hours. */
const TIMER = { min: 10, max: 4 * 3600 };

export function parseAnswer(value: unknown, steps: number, noteIds: Set<string>): AgentAnswer {
  const raw = value as Record<string, unknown>;
  const reponse = typeof raw?.reponse === "string" ? raw.reponse.trim() : "";
  if (!reponse || typeof raw.horsFiche !== "boolean") throw new Error("réponse invalide");
  const etape = Number.isInteger(raw.etape) && (raw.etape as number) >= 0 && (raw.etape as number) < steps ? (raw.etape as number) : null;
  const timer = Number.isInteger(raw.minuteur) ? raw.minuteur as number : 0;
  return {
    ...(timer >= TIMER.min && timer <= TIMER.max ? { minuteur: timer } : {}),
    reponse: reponse.slice(0, 600),
    etape,
    horsFiche: raw.horsFiche,
    notesUtilisees: [...new Set(strings(raw.notesUtilisees))].filter((id) => noteIds.has(id)),
  };
}

export function parseSteps(value: unknown): Step[] {
  return (Array.isArray(value) ? value : [])
    .map((s: { texte?: unknown; texte_en?: unknown; minuteur?: unknown }) => ({
      ...(typeof s?.texte_en === "string" && s.texte_en ? { texte_en: s.texte_en } : {}),
      texte: typeof s?.texte === "string" ? s.texte : "",
      minuteur: typeof s?.minuteur === "number" ? s.minuteur : null,
    }))
    .filter((s) => s.texte);
}

/**
 * A cook's notes on this version of the recipe: once she edits it, notes written for the old steps stop counting.
 * Only what the admin approved, or notes from before approvals existed, which have no status.
 */
export async function loadNotes(db: Firestore, recipeId: string, version?: unknown): Promise<Note[]> {
  // Fetch a bounded window before filtering by version so stale notes cannot crowd out current ones without scanning unbounded history.
  const snapshot = await db.collection(`recettes/${recipeId}/notes`).orderBy("creeLe", "desc").limit(MAX_NOTES * 4).get();
  return snapshot.docs.filter((d) => {
    if ((d.get("statut") ?? "approuvee") !== "approuvee") return false;
    const noted = d.get("versionRecette");
    return noted === undefined || noted === null || version === undefined || noted === version;
  }).map((d) => ({
    id: d.id,
    texte: String(d.get("texte") ?? ""),
    etape: Number.isInteger(d.get("etape")) ? (d.get("etape") as number) : null,
  })).filter((n) => n.texte).slice(0, MAX_NOTES);
}

export interface RecipeContext {
  titre: string;
  cuisineId: string;
  data: Record<string, unknown>;
  steps: Step[];
  notes: Note[];
  /** The catalogue, for names and checked substitutes. */
  list: Map<string, Ingredient>;
}

/** What changes from one person to the next. */
export interface Asker {
  /** The servings being cooked; the recipe's own when null. */
  portions?: number | null;
  /** Substitutes this person must not eat are left out. It is never sent to the model. */
  eating?: EatingProfile | null;
  /** The last questions and answers on this recipe, so that « et après ? » makes sense. */
  historique?: { question: string; reponse: string }[];
  /** What this person has at home and can eat, by ingredient id. Null when their kitchen is empty: nothing is known then. */
  atHome?: Set<string> | null;
}

/** What is in the kitchen, not out of date, and safe for this person. */
export function usableAtHome(articles: unknown, list: Map<string, Ingredient>, eating: EatingProfile, today: string): Set<string> | null {
  const pantry = parsePantry(articles);
  if (pantry.size === 0) return null;
  return new Set([...pantry].filter(([id, item]) =>
    (item.peremption === null || item.peremption >= today) && !unsafeFor(list.get(id), eating)).map(([id]) => id));
}

/** Only a validated recipe: a draft never leaves Firestore towards a user. */
export async function loadRecipeContext(db: Firestore, recipeId: string): Promise<RecipeContext> {
  const snapshot = await db.doc(`recettes/${recipeId}`).get();
  const data = snapshot.data();
  if (!data || data.statut !== "validee") throw fail("introuvable", "Cette recette n'existe plus.");
  const [notes, list] = await Promise.all([loadNotes(db, recipeId, data.version), loadIngredients(db)]);
  return { titre: String(data.titre ?? ""), cuisineId: String(data.cuisineId ?? ""), data, steps: parseSteps(data.etapes), notes, list };
}

/** The model sees the recipe and the notes as data, apart from the instructions. */
export function questionContent(context: RecipeContext, currentStep: number | null, question: string, lang: Lang = "fr", asker: Asker = {}): string {
  const { data, list } = context;
  const base = typeof data.portionsDeBase === "number" && data.portionsDeBase > 0 ? data.portionsDeBase : null;
  const portions = asker.portions ?? base;
  const factor = base && portions ? portions / base : 1;
  const name = (id: string) => { const i = list.get(id); return (lang === "en" ? i?.nom_en : undefined) ?? i?.nom ?? id; };
  const available = (id: string) => (asker.atHome ? { disponible: asker.atHome.has(id) } : {});
  const ingredients = (Array.isArray(data.ingredients) ? data.ingredients as Record<string, unknown>[] : [])
    .filter((i) => typeof i?.ingredientId === "string").map((i) => {
      const id = i.ingredientId as string;
      return {
        nom: name(id),
        quantite: typeof i.quantite === "number" && i.quantite > 0 ? Math.round(i.quantite * factor * 100) / 100 : null,
        unite: i.unite ?? null, optionnel: i.optionnel === true, ...available(id),
        substituts: (list.get(id)?.substituts ?? [])
          .filter((s) => list.has(s.ingredientId) && !(asker.eating && unsafeFor(list.get(s.ingredientId), asker.eating)))
          .map((s) => ({ nom: name(s.ingredientId), niveau: s.niveau, ...available(s.ingredientId) })),
      };
    });
  return JSON.stringify({
    titre: (lang === "en" && typeof data.titre_en === "string" ? data.titre_en : "") || context.titre,
    portionsDeBase: base,
    portions,
    temps: data.temps ?? null,
    ingredients,
    etapes: context.steps.map((s) => ({ texte: scaleStep((lang === "en" ? s.texte_en : undefined) ?? s.texte, factor, lang), minuteur: s.minuteur })),
    astuce: (lang === "en" ? data.astuce_en : undefined) ?? data.astuce ?? null,
    notes: context.notes,
    etapeCourante: currentStep,
    historique: asker.historique ?? [],
    question,
  });
}

/**
 * A cook's note is free text: no list of words can prove that every food it names is safe. Someone with an allergy, a diet
 * or a food to avoid therefore gets none of them: the recipe and its checked substitutes answer, or « Signaler une erreur ».
 */
export function safeNotes(notes: Note[], eating: EatingProfile | null | undefined): Note[] {
  const restricted = eating && (eating.allergies.size > 0 || eating.exclus.size > 0 || eating.regime !== "tout");
  return restricted ? [] : notes;
}

/** Asks the model about one recipe. Shared by the app and by the agent's test list. */
export async function answer(ai: AiProvider, context: RecipeContext, currentStep: number | null, question: string, lang: Lang, asker: Asker = {}): Promise<AgentAnswer> {
  context = { ...context, notes: safeNotes(context.notes, asker.eating) };
  return askAi(
    ai,
    { task: "repondre_question", instructions: answerQuestionPrompt(lang), content: questionContent(context, currentStep, question, lang, asker), schema: SCHEMA },
    (value) => parseAnswer(value, context.steps.length, new Set(context.notes.map((n) => n.id))),
  );
}

const MAX_EXCHANGES = 3;

function parseExchanges(value: unknown): { question: string; reponse: string }[] {
  return (Array.isArray(value) ? value : []).slice(-MAX_EXCHANGES).flatMap((e: { question?: unknown; reponse?: unknown } | null) =>
    typeof e?.question === "string" && typeof e?.reponse === "string" ? [{ question: e.question.slice(0, 300), reponse: e.reponse.slice(0, 600) }] : []);
}

export async function askQuestion(deps: Deps, uid: string, data: unknown): Promise<AskResult> {
  const input = asObject(data);
  const recipeId = asId(input.recetteId, "recetteId");
  const question = asText(input.question, "question", 3, 300);
  const lang: Lang = isOneOf(LANGS, input.langue) ? input.langue : "fr";
  const [context, user, articles] = await Promise.all([
    loadRecipeContext(deps.db, recipeId), deps.db.doc(`users/${uid}`).get(), deps.db.doc(`users/${uid}/cuisine/articles`).get(),
  ]);
  const raw = input.etape;
  const currentStep = Number.isInteger(raw) && (raw as number) >= 0 && (raw as number) < context.steps.length ? (raw as number) : null;
  const portions = Number.isInteger(input.portions) && (input.portions as number) >= 1 && (input.portions as number) <= 50 ? (input.portions as number) : null;
  const eating = parseEatingProfile(user.get("preferences"));
  const asker: Asker = {
    portions, eating, historique: parseExchanges(input.historique),
    atHome: usableAtHome(articles.get("articles"), context.list, eating, montrealDay()),
  };
  const result = await withQuota(deps.db, uid, "repondreQuestion", () => answer(deps.ai(), context, currentStep, question, lang, asker));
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
  { ...CALLABLE, secrets: aiSecrets, timeoutSeconds: 60, memory: "512MiB", maxInstances: 10 },
  async (request) => ({
    ...(await askQuestion({ db: database(), ai: aiProvider }, requireUid(request), request.data)),
    // Shown in the app as « réponse de démonstration », so nobody mistakes it for the real assistant.
    demo: usesDemoAi(),
  }),
);
