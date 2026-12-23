import { FAMILIES, named, simple, type ChatContent, type ChatDish } from "./demoChat.js";

/**
 * What Gemini reads on each message: the same facts as ChatContent, without the repeats. Every token here is paid for and waited for.
 * An absent field is an empty one: the prompt says so.
 */
export interface CompactDish {
  id: string; titre: string; cuisineId: string; temps: number; proteines: number;
  /** What the kitchen lacks, then the rest of the recipe: an ingredient is written once. */
  manquants?: string[]; autres?: string[]; appareilsManquants?: string[];
}
export interface CompactChat {
  /** « id » or « id=nom » when the id does not already say the name. Split by whether a checked substitute exists. */
  liste: { avecRemplacant: string; sansRemplacant: string };
  cuisines: string;
  plats: CompactDish[];
  /** Dishes that can also be offered, by name and country only. */
  autresPlats?: { id: string; titre: string; cuisineId: string }[];
  objectif: string;
  frigo?: string[];
  aUtiliserVite?: string[];
  historique?: ChatContent["historique"];
  /** The person's own words, when they are not the name in `liste`. */
  synonymes?: Record<string, string>;
  message: string;
}

/** The best dishes for this person, always described in full. */
export const TOP_DISHES = 18;
/** Dishes further down the ranking, described because the message calls for them. */
export const MAX_MATCHES = 8;
const EXTREMES = 3;
const QUICK = / (rapide\w*|vite|presse\w*|quick\w*|fast\w*|hurry|minute|min) /;
const PROTEIN = / (masse|muscle\w*|muscu\w*|proteine|protein|bulk\w*) /;
/** Words of a title that say nothing about the dish. */
const EMPTY_WORDS = new Set(["avec", "with", "aux", "and", "the", "les", "des"]);

const words = (text: string) => simple(text).trim().split(" ").filter((w) => w.length > 2 && !EMPTY_WORDS.has(w));
const ifAny = <K extends string, T>(key: K, list: T[]) => (list.length > 0 ? { [key]: list } as Record<K, T[]> : {});

/** « Et plus rapide ? » still speaks of the message before. */
function recentWords(chat: ChatContent): string {
  const before = chat.historique.findLast((m) => m.role === "moi")?.texte;
  return before === undefined ? chat.message : `${before}\n${chat.message}`;
}

/** The first dishes of the ranking, and those the conversation is about. Best first, as received. */
export function relevantDishes(chat: ChatContent): ChatDish[] {
  const { plats, liste, historique } = chat;
  if (plats.length <= TOP_DISHES) return plats;
  const text = recentWords(chat);
  const said = simple(text);
  const saidWords = new Set(words(text));
  const families = new Map(FAMILIES.map((f) => [`famille:${f.noms[0]}`, f]));
  const lookupList = [...liste, ...[...families].map(([id, f]) => ({ id, noms: [...f.noms] }))];
  const mentionedNow = named(chat.message, lookupList).map((id) => families.get(id)?.ids ?? [id]);
  const photoIngredients = (historique.findLast((m) => m.ingredients)?.ingredients ?? []).map((id) => [id]);
  // Priority: ingredients named in the current message -> latest photo -> previous user message.
  const groups = mentionedNow.length > 0
    ? mentionedNow
    : photoIngredients.length > 0
      ? photoIngredients
      : named(text, lookupList).map((id) => families.get(id)?.ids ?? [id]);
  const countries = new Set(named(text, chat.cuisines));
  const strength = (p: ChatDish) =>
    (words(p.titre).some((w) => saidWords.has(w)) ? 100 : 0) + (countries.has(p.cuisineId) ? 100 : 0)
    + groups.filter((group) => group.some((id) => p.ingredients.includes(id))).length;

  const keep = new Set(plats.slice(0, TOP_DISHES).map((p) => p.id));
  for (const id of historique.findLast((m) => m.plats)?.plats ?? []) keep.add(id);
  plats.slice(TOP_DISHES).map((p) => ({ id: p.id, strength: strength(p) })).filter((x) => x.strength > 0)
    .sort((a, b) => b.strength - a.strength).slice(0, MAX_MATCHES).forEach((x) => keep.add(x.id));
  if (QUICK.test(said)) [...plats].sort((a, b) => a.temps - b.temps).slice(0, EXTREMES).forEach((p) => keep.add(p.id));
  if (PROTEIN.test(said)) [...plats].sort((a, b) => b.proteines - a.proteines).slice(0, EXTREMES).forEach((p) => keep.add(p.id));
  return plats.filter((p) => keep.has(p.id));
}

export function compactChat(chat: ChatContent): CompactChat {
  const en = chat.langue === "en";
  const shown = (noms: string[]) => (en ? noms[1] : undefined) ?? noms[0] ?? "";
  const entry = ({ id, noms }: { id: string; noms: string[] }) => {
    const nom = shown(noms).replace(/[,;=]/g, " ");
    return simple(id) === simple(nom) ? id : `${id}=${nom}`;
  };
  const list = (kept: ChatContent["liste"]) => kept.map(entry).join(", ");

  const text = recentWords(chat);
  const said = simple(text);
  const found = new Set(named(text, chat.liste));
  const synonymes = Object.fromEntries(chat.liste.filter((i) => found.has(i.id)).flatMap((i) =>
    i.noms.filter((n) => simple(n) !== simple(shown(i.noms)) && said.includes(simple(n))).map((n) => [n, i.id])));

  const plats = relevantDishes(chat);
  const detailed = new Set(plats.map((p) => p.id));
  return {
    // The same for almost everybody first, the question last: the model service can reuse what it has already read.
    liste: { avecRemplacant: list(chat.liste.filter((i) => i.remplacants?.length)), sansRemplacant: list(chat.liste.filter((i) => !i.remplacants?.length)) },
    cuisines: chat.cuisines.map((c) => entry({ id: c.id, noms: c.noms })).join(", "),
    plats: plats.map((p) => ({
      id: p.id, titre: p.titre, cuisineId: p.cuisineId, temps: p.temps, proteines: p.proteines,
      ...ifAny("manquants", p.manquants),
      ...ifAny("autres", p.ingredients.filter((id) => !p.manquants.includes(id))),
      ...ifAny("appareilsManquants", p.appareilsManquants ?? []),
    })),
    ...ifAny("autresPlats", chat.plats.filter((p) => !detailed.has(p.id)).map((p) => ({ id: p.id, titre: p.titre, cuisineId: p.cuisineId }))),
    objectif: chat.objectif,
    ...ifAny("frigo", chat.frigo),
    ...ifAny("aUtiliserVite", chat.aUtiliserVite ?? []),
    ...ifAny("historique", chat.historique),
    ...(Object.keys(synonymes).length > 0 ? { synonymes } : {}),
    message: chat.message,
  };
}
