import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asObject, asText, database, fail, requireUid } from "./common.js";
import { aiProvider, aiSecrets, usesDemoAi } from "./ia/config.js";
import type { ChatContent } from "./ia/demoChat.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { ALLERGENS, DIETS, GOALS, isOneOf, strings } from "./model.js";
import { PROMPT_VERSION, chatPrompt } from "./prompts/index.js";
import { loadTable, withRemovals, type SafeSuggestion, type Table } from "./proposerPlats.js";
import { consumeQuota, refundQuota } from "./quota.js";
import { rankRecipes } from "./score.js";

const MAX_DISHES_SENT = 60;
const MAX_HISTORY = 8;
const MAX_IDS = 15;
export const SCREENS = ["photo", "cuisine", "courses", "explorer", "profil"] as const;

/** What Ribo may prepare. Nothing is done here: the app does it once the person has tapped. */
export type ChatAction =
  | { type: "ajouter_courses" | "ajouter_cuisine" | "retirer_cuisine" | "exclure" | "allergie"; ids: string[] }
  | { type: "regime" | "objectif" | "ouvrir"; valeur: string };

export interface ChatReply {
  message: string;
  plats: SafeSuggestion[];
  actions: ChatAction[];
  suggestions: string[];
}

const SCHEMA = {
  type: "object",
  properties: {
    message: { type: "string" },
    plats: { type: "array", items: { type: "string" } },
    actions: {
      type: "array",
      items: {
        type: "object",
        properties: {
          type: { type: "string", enum: ["ajouter_courses", "ajouter_cuisine", "retirer_cuisine", "exclure", "allergie", "regime", "objectif", "ouvrir"] },
          ids: { type: "array", items: { type: "string" } },
          valeur: { type: "string" },
        },
        required: ["type"],
      },
    },
    suggestions: { type: "array", items: { type: "string" } },
  },
  required: ["message", "plats", "actions", "suggestions"],
};

/** Closed lists are enforced here, whatever the model answers. An action that would change nothing is dropped. */
export function parseAction(raw: unknown, table: Table): ChatAction | null {
  const { type, ids, valeur } = (raw ?? {}) as Record<string, unknown>;
  const { ingredients, context, eating } = table;
  const list = (keep: (id: string) => boolean) => [...new Set(strings(ids))].filter(keep).slice(0, MAX_IDS);
  const known = (id: string) => ingredients.has(id);
  const withIds = (kind: Extract<ChatAction, { ids: string[] }>["type"], kept: string[]) => (kept.length > 0 ? { type: kind, ids: kept } : null);
  switch (type) {
    case "ajouter_courses": return withIds(type, list(known));
    case "ajouter_cuisine": return withIds(type, list((id) => known(id) && !context.pantry.has(id)));
    case "retirer_cuisine": return withIds(type, list((id) => context.pantry.has(id)));
    case "exclure": return withIds(type, list((id) => known(id) && !eating.exclus.has(id)));
    case "allergie": return withIds(type, list((id) => isOneOf(ALLERGENS, id) && !eating.allergies.has(id)));
    case "regime": return isOneOf(DIETS, valeur) && valeur !== eating.regime ? { type, valeur } : null;
    case "objectif": return isOneOf(GOALS, valeur) && valeur !== eating.objectif ? { type, valeur } : null;
    case "ouvrir": {
      if (typeof valeur !== "string") return null;
      const country = valeur.startsWith("pays:") ? valeur.slice(5) : null;
      return isOneOf(SCREENS, valeur) || (country !== null && table.cuisines.some((c) => c.id === country)) ? { type, valeur } : null;
    }
    default: return null;
  }
}

export function parseReply(value: unknown, table: Table, ranked: SafeSuggestion[]): ChatReply {
  const raw = value as Record<string, unknown>;
  const message = typeof raw?.message === "string" ? raw.message.trim() : "";
  if (!message) throw new Error("réponse invalide");
  const byId = new Map(ranked.map((s) => [s.recetteId, s]));
  return {
    message: message.slice(0, 700),
    plats: [...new Set(strings(raw.plats))].map((id) => byId.get(id)).filter((s): s is SafeSuggestion => s !== undefined).slice(0, 3),
    actions: (Array.isArray(raw.actions) ? raw.actions : []).map((a) => parseAction(a, table)).filter((a): a is ChatAction => a !== null).slice(0, 3),
    suggestions: strings(raw.suggestions).map((s) => s.trim()).filter((s) => s && s.length <= 60).slice(0, 3),
  };
}

function parseHistory(value: unknown): ChatContent["historique"] {
  return (Array.isArray(value) ? value : []).slice(-MAX_HISTORY).flatMap((m: { role?: unknown; texte?: unknown } | null) =>
    isOneOf(["moi", "ribo"] as const, m?.role) && typeof m?.texte === "string" ? [{ role: m.role, texte: m.texte.slice(0, 500) }] : []);
}

export async function chat(deps: { db: Firestore; ai: () => AiProvider }, uid: string, data: unknown): Promise<ChatReply> {
  const input = asObject(data);
  const message = asText(input.message, "message", 1, 500);
  const langue = input.langue === "en" ? "en" as const : "fr" as const;
  const [table, config] = await Promise.all([loadTable(deps.db, uid), deps.db.doc("config/app").get()]);
  if (config.get("agentActif") === false) throw fail("agent_coupe", "Ribo fait une pause. Tu peux toujours explorer les plats.");
  const ranked = withRemovals(table, rankRecipes(table.recipes, table.context, MAX_DISHES_SENT, table.eating.cuisines, table.eating.objectif));
  const needs = new Map(table.recipes.map((r) => [r.id, r.ingredients.map((i) => i.ingredientId)]));
  // The person's allergies and diet stay on the server: the dishes sent are already the ones they can eat.
  const content: ChatContent = {
    message, langue, historique: parseHistory(input.historique),
    plats: ranked.map((s) => ({
      id: s.recetteId, titre: s.titre, cuisineId: s.cuisineId, temps: s.temps, faisabilite: s.faisabilite, manquants: s.manquants,
      proteines: s.proteines, ingredients: needs.get(s.recetteId) ?? [],
    })),
    frigo: [...table.context.pantry.keys()].filter((id) => table.ingredients.has(id)),
    cuisines: table.cuisines.map((c) => ({ id: c.id, noms: [c.nom, ...(c.nom_en ? [c.nom_en] : [])] })),
    objectif: table.eating.objectif,
    liste: [...table.ingredients.values()].map((i) => ({ id: i.id, noms: [i.nom, i.nom_en ?? i.nom, ...i.synonymes] })),
  };
  await consumeQuota(deps.db, uid, "discuterAvecRibo");
  try {
    const reply = await askAi(
      deps.ai(), { task: "discuter", instructions: chatPrompt(langue), content: JSON.stringify(content), schema: SCHEMA },
      (value) => parseReply(value, table, ranked),
    );
    // Never the words exchanged: only what is needed to follow quality.
    console.info("ribo_chat", { version: PROMPT_VERSION, plats: reply.plats.length, actions: reply.actions.map((a) => a.type) });
    return reply;
  } catch (error) {
    await refundQuota(deps.db, uid, "discuterAvecRibo").catch((e: unknown) => console.error("quota_refund", { error: (e as Error).name }));
    throw error;
  }
}

export const discuterAvecRibo = onCall(
  { region: REGION, secrets: aiSecrets, timeoutSeconds: 60, memory: "512MiB", maxInstances: 10 },
  async (request) => {
    const uid = requireUid(request);
    if (asObject(request.data).reveil === true) return { message: "", plats: [], actions: [], suggestions: [], demo: usesDemoAi() };
    return { ...(await chat({ db: database(), ai: aiProvider }, uid, request.data)), demo: usesDemoAi() };
  },
);
