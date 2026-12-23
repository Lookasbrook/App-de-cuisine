import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, addDays, asObject, asText, database, requireUid } from "./common.js";
import { aiProvider, aiSecrets, usesDemoAi } from "./ia/config.js";
import { compactChat } from "./ia/chatPayload.js";
import { FAMILIES, named, simple, type ChatContent } from "./ia/demoChat.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { ALLERGENS, DIETS, GOALS, LEVELS, isOneOf, strings, type Ingredient, type SubstituteLevel } from "./model.js";
import { PROMPT_VERSION, chatPrompt } from "./prompts/index.js";
import { loadTable, outdated, withRemovals, type SafeSuggestion, type Table } from "./proposerPlats.js";
import { withQuota } from "./quota.js";
import { rankRecipes, scoreRecipe } from "./score.js";

/** How many dishes can be offered. Gemini only gets the details of the most relevant ones (ia/chatPayload.ts). */
const MAX_DISHES = 60;
const MAX_HISTORY = 8;
const MAX_IDS = 15;
const SOON_DAYS = 3;
export const SCREENS = ["photo", "cuisine", "courses", "explorer", "profil"] as const;

/** What Ribo may prepare. Nothing is done here: the app does it once the person has tapped. */
export type ChatAction =
  | { type: "ajouter_courses" | "ajouter_cuisine" | "retirer_cuisine" | "exclure" | "allergie"; ids: string[] }
  | { type: "regime" | "objectif" | "ouvrir"; valeur: string }
  /** What can stand in for `valeur`: read from the checked catalogue, never from the model. */
  | { type: "remplacer"; valeur: string; options: { ingredientId: string; niveau: SubstituteLevel }[] };

export interface ChatReply {
  message: string;
  /** What was left out because of the profile. Shown to the person, never part of the history sent to the model. */
  avis: string;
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
          type: { type: "string", enum: ["ajouter_courses", "ajouter_cuisine", "retirer_cuisine", "exclure", "allergie", "regime", "objectif", "ouvrir", "remplacer", "courses_plat"] },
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

/** The list is sent as « id=nom »: a model that copies the whole entry still means the id. */
const bareId = (id: string) => id.split("=")[0]!.trim();

/** Closed lists are enforced here, whatever the model answers. An action that would change nothing is dropped. */
export function parseAction(raw: unknown, table: Table): ChatAction | null {
  const { type, ids, valeur } = (raw ?? {}) as Record<string, unknown>;
  const { ingredients, context, eating } = table;
  const list = (keep: (id: string) => boolean) => [...new Set(strings(ids).map(bareId))].filter(keep).slice(0, MAX_IDS);
  const known = (id: string) => ingredients.has(id);
  const withIds = (kind: Extract<ChatAction, { ids: string[] }>["type"], kept: string[]) => (kept.length > 0 ? { type: kind, ids: kept } : null);
  switch (type) {
    // Never something this person must not eat, whatever the model or the message says.
    case "ajouter_courses": return withIds(type, list((id) => known(id) && !context.unsafe?.has(id)));
    case "ajouter_cuisine": return withIds(type, list((id) => known(id) && !context.pantry.has(id)));
    case "retirer_cuisine": return withIds(type, list((id) => context.pantry.has(id)));
    case "exclure": return withIds(type, list((id) => known(id) && !eating.exclus.has(id)));
    case "allergie": return withIds(type, list((id) => isOneOf(ALLERGENS, id) && !eating.allergies.has(id)));
    case "regime": return isOneOf(DIETS, valeur) && valeur !== eating.regime ? { type, valeur } : null;
    case "objectif": return isOneOf(GOALS, valeur) && valeur !== eating.objectif ? { type, valeur } : null;
    case "remplacer": {
      const asked = typeof valeur === "string" ? valeur : strings(ids)[0];
      const id = asked === undefined ? undefined : bareId(asked);
      const options = (id === undefined ? [] : ingredients.get(id)?.substituts ?? [])
        .filter((s) => known(s.ingredientId) && !context.unsafe?.has(s.ingredientId))
        .sort((a, b) => LEVELS.indexOf(a.niveau) - LEVELS.indexOf(b.niveau));
      return id !== undefined && options.length > 0 ? { type, valeur: id, options } : null;
    }
    // What a dish still needs is worked out here: the model only names the dish.
    case "courses_plat": {
      const recipe = table.recipes.find((r) => r.id === valeur);
      return recipe ? withIds("ajouter_courses", scoreRecipe(recipe, context).manquants) : null;
    }
    case "ouvrir": {
      if (typeof valeur !== "string") return null;
      const country = valeur.startsWith("pays:") ? bareId(valeur.slice(5)) : null;
      const cooking = valeur.startsWith("cuisiner:") ? bareId(valeur.slice(9)) : null;
      if (cooking !== null) return table.recipes.some((r) => r.id === cooking) ? { type, valeur: `cuisiner:${cooking}` } : null;
      if (country !== null) return table.cuisines.some((c) => c.id === country) ? { type, valeur: `pays:${country}` } : null;
      return isOneOf(SCREENS, valeur) ? { type, valeur } : null;
    }
    default: return null;
  }
}

/** Says what was left out of the shopping list, so that nothing disappears in silence. */
function leftOut(actions: unknown[], table: Table, langue: "fr" | "en"): string {
  const ids = actions.flatMap((a) => (a as { type?: unknown } | null)?.type === "ajouter_courses" ? strings((a as { ids?: unknown }).ids).map(bareId) : []);
  const names = [...new Set(ids)].filter((id) => table.context.unsafe?.has(id))
    .map((id) => table.ingredients.get(id)).filter((i) => i !== undefined).map((i) => (langue === "en" ? i.nom_en ?? i.nom : i.nom).toLowerCase());
  if (names.length === 0) return "";
  return langue === "en" ? `I left this out because of your profile: ${names.join(", ")}.` : `Je n’ajoute pas ceci, à cause de ton profil : ${names.join(", ")}.`;
}

/** An amount to cook with. « 40 g de protéines » is a fact about the dish, not an amount. */
const AMOUNT = /\d\s?(ml|cl|litres?|liters?|l|c\.\s?à|cuill\S*|tasses?|cups?|tbsp|tsp|tablespoons?|teaspoons?|°\s?[cf])(?![a-zà-ÿ’'])|\d\s?k?g\s+(de\s+|d['’]|of\s+)(?!prot)/i;
/** « 200 g flour », « 2 lb chicken » : an amount when a known ingredient follows. */
const WEIGHT = /\d\s?(?:k?g|lbs?|oz|livres?|onces?)\s+(?!(?:de |of )?prot|par |per )([^\n.;,:]{2,40})/gi;
/** « - 2 oignons » : a line of an ingredient list. */
const COUNTED = /^\s*[-•*]\s*\d+\s+([^\n]{2,60})$/;
const NUMBERED = /^\s*\d+[.)]\s+(.+)$/;
/** What is shown is far shorter: the rest is not worth reading. */
const READ = 4000;

/** « Yassa poulet (45 min). » → « Yassa poulet ». One step at a time: each is quick on any text. */
const dishName = (line: string) =>
  line.slice(0, 200).replace(/\s+/g, " ").trim().replace(/[.;,]$/, "").replace(/ ?\(\d+ ?min(utes?)?\)$/i, "").replace(/ ?[:,–—-] ?\d+ ?min(utes?)?$/i, "");

/**
 * A recipe that the model wrote itself: amounts, or numbered steps. Only a cook's validated recipe may give those.
 * A numbered list is allowed when every line is the name of a dish this person can be offered, and nothing else.
 */
function homemadeRecipe(written: string, { recipes, ingredients }: Table): boolean {
  const message = written.slice(0, READ);
  if (AMOUNT.test(message)) return true;
  const list = [...ingredients.values()].map((i) => ({ id: i.id, noms: names(i, "en") })).concat(FAMILIES.map((f) => ({ id: f.noms[0], noms: [...f.noms] })));
  const food = (words: string | undefined) => words !== undefined && named(words, list).length > 0;
  if ([...message.matchAll(WEIGHT)].slice(0, 10).some((m) => food(m[1]))) return true;
  if (message.split("\n").slice(0, 40).filter((line) => food(COUNTED.exec(line)?.[1])).length >= 2) return true;
  const lines = message.split("\n").flatMap((line) => NUMBERED.exec(line)?.[1] ?? []);
  if (lines.length < 2) return false;
  const titles = new Set(recipes.flatMap((r) => [simple(r.titre), ...(r.titre_en ? [simple(r.titre_en)] : [])]));
  return !lines.every((line) => titles.has(simple(dishName(line))));
}

/** Said in place of the model's own words when they cannot be shown. */
function instead(withDishes: boolean, langue: "fr" | "en"): string {
  if (withDishes) return langue === "en" ? "Open a dish to see its full recipe, checked by a cook." : "Ouvre un plat pour voir sa recette complète, validée par une cuisinière.";
  return langue === "en" ? "No checked recipe for this yet. The app doesn’t make them up." : "Pas encore de recette validée pour ça. L’app n’en invente pas.";
}

/** Changes to what a person must not eat, the most serious first. */
const PROTECTS: string[] = ["allergie", "regime", "exclure"];

export function parseReply(value: unknown, table: Table, ranked: SafeSuggestion[], langue: "fr" | "en" = "fr"): ChatReply {
  const raw = value as Record<string, unknown>;
  const message = typeof raw?.message === "string" ? raw.message.trim() : "";
  if (!message) throw new Error("réponse invalide");
  const asked = Array.isArray(raw.actions) ? raw.actions : [];
  // What protects the person is never the action that gets cut.
  const first = (a: unknown) => { const at = PROTECTS.indexOf((a as { type?: string } | null)?.type ?? ""); return at < 0 ? PROTECTS.length : at; };
  const actions = [...asked].sort((a, b) => first(a) - first(b)).map((a) => parseAction(a, table)).filter((a): a is ChatAction => a !== null).slice(0, 3);
  // Someone who has just named an allergy, a diet or a food to avoid: no dish, purchase or substitute chosen before that is confirmed is offered with it.
  const changing = actions.some((a) => PROTECTS.includes(a.type));
  const kept = changing
    ? actions.filter((a) => a.type !== "remplacer" && a.type !== "ajouter_courses" && !(a.type === "ouvrir" && /^(cuisiner|pays):/.test(a.valeur))) : actions;
  const notice = leftOut(asked, table, langue);
  const byId = new Map(ranked.map((s) => [s.recetteId, s]));
  const chosen = [...new Set(strings(raw.plats))].map((id) => byId.get(id)).filter((s): s is SafeSuggestion => s !== undefined).slice(0, 3);
  const plats = changing ? [] : chosen;
  const tooEarly = chosen.length > plats.length || kept.length < actions.length;
  const en = langue === "en";
  // A technical id is never shown.
  const readable = (text: string) => text.replace(/[a-z]+(?:_[a-z]+)+/g, (id) => {
    const i = table.ingredients.get(id);
    return i ? ((en ? i.nom_en : undefined) ?? i.nom).toLowerCase() : id;
  });
  const said = tooEarly
    ? en ? "Confirm this first, then ask again: the dishes will take it into account." : "Confirme d’abord, puis redemande : les plats en tiendront compte."
    : !homemadeRecipe(message, table) ? readable(message).slice(0, 700)
    : instead(plats.length > 0, langue);
  return {
    // With nothing left to confirm, the original sentence would promise something that is not there.
    message: notice === "" || kept.length > 0 ? said : langue === "en" ? "There’s nothing to add here." : "Il n’y a rien à ajouter ici.",
    avis: notice,
    plats,
    actions: kept,
    suggestions: strings(raw.suggestions).map((s) => readable(s.trim())).filter((s) => s && s.length <= 60).slice(0, 3),
  };
}

/** The name shown first, then the other words people use. The other language only when the person speaks it. */
function names(i: Ingredient, langue: "fr" | "en"): string[] {
  return langue === "en" ? [i.nom, ...new Set([i.nom_en ?? i.nom, ...i.synonymes])] : [...new Set([i.nom, ...i.synonymes])];
}

/** Dishes and ingredients come back as ids, checked again here: the app only holds them for us. */
function parseHistory(value: unknown, dish: (id: string) => boolean, ingredient: (id: string) => boolean): ChatContent["historique"] {
  return (Array.isArray(value) ? value : []).slice(-MAX_HISTORY).flatMap((m: { role?: unknown; texte?: unknown; plats?: unknown; ingredients?: unknown } | null) => {
    if (!isOneOf(["moi", "ribo"] as const, m?.role) || typeof m?.texte !== "string") return [];
    const plats = strings(m.plats).filter(dish).slice(0, 3);
    const ingredients = strings(m.ingredients).filter(ingredient).slice(0, 40);
    return [{ role: m.role, texte: m.texte.slice(0, 500), ...(plats.length > 0 ? { plats } : {}), ...(ingredients.length > 0 ? { ingredients } : {}) }];
  });
}

const rank = (table: Table) => withRemovals(table, rankRecipes(table.recipes, table.context, MAX_DISHES, table.eating.cuisines, table.eating.objectif));

/** Everything the answer may rest on. The person's allergies and diet stay on the server: the dishes here are already the ones they can eat. */
export function chatContent(table: Table, ranked: SafeSuggestion[], message: string, langue: "fr" | "en", historique: unknown = []): ChatContent {
  const safe = (id: string) => !table.context.unsafe?.has(id);
  const { pantry, today } = table.context;
  const shown = new Set(ranked.map((s) => s.recetteId));
  const soon = addDays(today, SOON_DAYS);
  const needs = new Map(table.recipes.map((r) => [r.id, r.ingredients.map((i) => i.ingredientId).filter(safe)]));
  const swaps = (i: Ingredient) => {
    const remplacants = i.substituts.map((s) => s.ingredientId).filter((id) => table.ingredients.has(id) && safe(id));
    return remplacants.length > 0 ? { remplacants } : {};
  };
  return {
    liste: [...table.ingredients.values()].map((i) => ({ id: i.id, noms: names(i, langue), ...swaps(i) })),
    cuisines: table.cuisines.map((c) => ({ id: c.id, noms: [...new Set([c.nom, ...(c.nom_en ? [c.nom_en] : [])])] })),
    plats: ranked.map((s) => ({
      id: s.recetteId, titre: (langue === "en" ? s.titre_en : undefined) ?? s.titre, cuisineId: s.cuisineId, temps: s.temps, faisabilite: s.faisabilite, manquants: s.manquants,
      appareilsManquants: s.fonctionsManquantes,
      proteines: s.proteines, ingredients: needs.get(s.recetteId) ?? [],
    })),
    frigo: [...pantry.keys()].filter((id) => table.ingredients.has(id) && safe(id)),
    aUtiliserVite: [...pantry].filter(([id, i]) => i.peremption !== null && i.peremption >= today && i.peremption <= soon && table.ingredients.has(id) && safe(id)).map(([id]) => id),
    objectif: table.eating.objectif, langue,
    historique: parseHistory(historique, (id) => shown.has(id), (id) => table.ingredients.has(id) && safe(id)),
    message,
  };
}

export async function chat(deps: { db: Firestore; ai: () => AiProvider }, uid: string, data: unknown): Promise<ChatReply> {
  const input = asObject(data);
  const message = asText(input.message, "message", 1, 500);
  const langue = input.langue === "en" ? "en" as const : "fr" as const;
  // The door comes first: once the day is used up, a call costs no reading either.
  return withQuota(deps.db, uid, "discuterAvecRibo", async () => {
    const table = await loadTable(deps.db, uid);
    const ranked = rank(table);
    const shown = new Set(ranked.map((s) => s.recetteId));
    const content = chatContent(table, ranked, message, langue, input.historique);
    let written: unknown;
    let reply = await askAi(
      deps.ai(), { task: "discuter", instructions: chatPrompt(langue), content: JSON.stringify(compactChat(content)), demoContent: content, schema: SCHEMA },
      (value) => { written = value; return parseReply(value, table, ranked, langue); },
    );
    const bought = reply.actions.flatMap((a) => (a.type === "ajouter_courses" ? a.ids : []));
    const offered = reply.actions.flatMap((a) => (a.type === "remplacer" ? [a.valeur, ...a.options.map((o) => o.ingredientId)] : []));
    const opened = reply.actions.flatMap((a) => (a.type === "ouvrir" && a.valeur.startsWith("cuisiner:") ? [a.valeur.slice(9)] : []));
    // The list « ce qui manque pour ce plat » is read from its recipe: that recipe counts too.
    const planned = ((written as { actions?: unknown } | undefined)?.actions as ({ type?: unknown; valeur?: unknown } | null)[] | undefined ?? [])
      .flatMap((a) => (a?.type === "courses_plat" && typeof a.valeur === "string" && shown.has(a.valeur) ? [a.valeur] : []));
    if (await outdated(deps.db, table, [...reply.plats.map((p) => p.recetteId), ...opened, ...planned], [...bought, ...offered])) {
      // The same answer, read again with what is true now: what is no longer validated or safe falls out.
      const before = { plats: reply.plats.length, actions: reply.actions.length };
      const fresh = await loadTable(deps.db, uid);
      reply = parseReply(written, fresh, rank(fresh), langue);
      // The sentence may praise the dish that was just taken back.
      if (reply.plats.length < before.plats) reply.message = instead(reply.plats.length > 0, langue);
      else if (reply.actions.length < before.actions) reply.message = langue === "en" ? "Something just changed in the app. Ask again." : "Quelque chose vient de changer dans l’app. Redemande.";
    }
    // Never the words exchanged: only what is needed to follow quality.
    console.info("ribo_chat", { version: PROMPT_VERSION, plats: reply.plats.length, actions: reply.actions.map((a) => a.type) });
    return reply;
  });
}

export const discuterAvecRibo = onCall(
  { ...CALLABLE, secrets: aiSecrets, timeoutSeconds: 60, memory: "512MiB", maxInstances: 10 },
  async (request) => {
    const uid = requireUid(request);
    if (asObject(request.data).reveil === true) return { message: "", avis: "", plats: [], actions: [], suggestions: [], demo: usesDemoAi() };
    return { ...(await chat({ db: database(), ai: aiProvider }, uid, request.data)), demo: usesDemoAi() };
  },
);
