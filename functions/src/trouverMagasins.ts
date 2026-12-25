import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asObject, database, fail, montrealDay, requireUid } from "./common.js";

/** Food shops around a place, from OpenStreetMap (© its contributors, ODbL: the app says so next to the list). */
const OVERPASS = "https://overpass-api.de/api/interpreter";
const DAILY_LIMIT = 40;
const CACHE_DAYS = 14;
/** « No shop here » is more often a gap than a fact: asked again the next day. */
const EMPTY_CACHE_DAYS = 1;
/** Metres. Wider only when the first circle is nearly empty, as in the countryside. */
const RADII = [4000, 20000] as const;
const ENOUGH = 4;
const PER_KIND = 30;
const DOWN = "La liste des magasins ne répond pas. Réessaie, ou cherche sur la carte de ton téléphone.";

export type StoreKind = "supermarche" | "epicerie" | "boucherie" | "poissonnerie" | "primeur";

export interface Store {
  id: string;
  nom: string;
  type: StoreKind;
  /** Sells products from elsewhere, as far as its name or its OpenStreetMap entry says. */
  monde: boolean;
  lat: number;
  lng: number;
  adresse: string | null;
}

const KINDS: Record<string, StoreKind> = {
  supermarket: "supermarche", grocery: "epicerie", convenience: "epicerie", deli: "epicerie", spices: "epicerie",
  butcher: "boucherie", seafood: "poissonnerie", greengrocer: "primeur",
};

const WORLD = new RegExp(
  "\\b(afri(que|ca)|afro|sahel|senegal|ivoir|camerou?n|congo|ethiop|exoti|tropi|antill|carai?b|haiti|creole|" +
  "asi[ae]|chin|orient|viet|thai|cambod|core[ea]|japon|japan|philipp|filipin|ind(es?|ian?|iens?|iennes?)\\b|pakistan|bangla|sri lanka|" +
  "halal|liban|leban|arab|maghreb|maro[ck]|alger|tunis|egypt|syri|turc|turk|turqu|pers(e|an|ian|ique)s?\\b|iran|afghan|medina|madina|marche k\\b|" +
  "latin|mexi|peru|perou|colomb|salvador|bresil|brazil|portug|polon|pol(ish|ska)|russ|ukrain|grec|greek|ital|monde|world)", "u",
);

const plain = (text: string) => text.toLowerCase().normalize("NFD").replace(/\p{Diacritic}/gu, "");

const text = (value: unknown, max: number) => (typeof value === "string" && value.trim() ? value.trim().slice(0, max) : null);

/** Only what the screen shows is kept: name, kind, place. Anything malformed is skipped. */
export function readStores(payload: unknown): Store[] {
  const { elements, remark } = (payload ?? {}) as { elements?: unknown; remark?: unknown };
  // Overpass answers 200 even when it ran out of time or memory: the list is then empty or cut short.
  if (typeof remark === "string" && /error|timed? ?out|memory/i.test(remark)) throw new Error("reponse_partielle");
  if (!Array.isArray(elements)) throw new Error("reponse_invalide");
  const stores: Store[] = [];
  for (const element of elements as Record<string, unknown>[]) {
    const tags = (element?.tags ?? {}) as Record<string, unknown>;
    const centre = (element?.center ?? element ?? {}) as Record<string, unknown>;
    const nom = text(tags.name, 80);
    const type = KINDS[String(tags.shop)];
    const { lat, lon } = centre;
    if (!nom || !type || typeof lat !== "number" || typeof lon !== "number") continue;
    const monde = tags.shop === "spices" || WORLD.test(plain([nom, tags.origin, tags.cuisine].filter((t) => typeof t === "string").join(" ")));
    // A corner shop sells crisps and milk: only the ones that announce something more are worth a walk.
    if (tags.shop === "convenience" && !monde) continue;
    const street = text(tags["addr:street"], 80);
    const number = text(tags["addr:housenumber"], 12);
    stores.push({
      id: `${String(element.type)}-${String(element.id)}`.slice(0, 40), nom, type, monde, lat, lng: lon,
      adresse: street ? [number, street].filter(Boolean).join(" ") : null,
    });
  }
  return stores;
}

/** Equirectangular: exact enough to sort shops a few kilometres away. */
const distance = (store: Store, lat: number, lng: number) =>
  Math.hypot(store.lat - lat, (store.lng - lng) * Math.cos((lat * Math.PI) / 180));

function nearest(stores: Store[], lat: number, lng: number): Store[] {
  const sorted = [...stores].sort((a, b) => distance(a, lat, lng) - distance(b, lat, lng));
  return [
    ...sorted.filter((s) => s.type === "supermarche" && !s.monde).slice(0, PER_KIND),
    ...sorted.filter((s) => s.type !== "supermarche" || s.monde).slice(0, PER_KIND),
  ];
}

/** The free map service often answers « busy » and is fine a moment later: one more try, never more. */
async function askMap(fetcher: typeof fetch, lat: number, lng: number, radius: number, wait: number): Promise<Store[]> {
  try {
    return await askOnce(fetcher, lat, lng, radius);
  } catch (error) {
    // A timeout is not tried again: the person has already waited.
    if (!/^http_(429|5\d\d)$/.test((error as Error).message)) throw error;
    await new Promise((resolve) => setTimeout(resolve, wait));
    return askOnce(fetcher, lat, lng, radius);
  }
}

async function askOnce(fetcher: typeof fetch, lat: number, lng: number, radius: number): Promise<Store[]> {
  const shops = Object.keys(KINDS).join("|");
  const query = `[out:json][timeout:10][maxsize:16777216];nwr["shop"~"^(${shops})$"]["name"](around:${radius},${lat},${lng});out center tags 1500;`;
  const response = await fetcher(OVERPASS, {
    method: "POST",
    // Generic on purpose: nothing about the person or the account leaves with the request.
    headers: { "User-Agent": "recipe-app/1.0" },
    body: new URLSearchParams({ data: query }),
    signal: AbortSignal.timeout(11_000),
  });
  if (!response.ok) throw new Error(`http_${response.status}`);
  return readStores(await response.json());
}

/** One count per person and day, apart from the AI's: this service is free but shared by everyone. */
async function count(db: Firestore, uid: string, now: Date): Promise<void> {
  const ref = db.doc(`quotas/${uid}_trouverMagasins_${montrealDay(now)}`);
  await db.runTransaction(async (transaction) => {
    const n = ((await transaction.get(ref)).get("n") as number | undefined) ?? 0;
    if (n >= DAILY_LIMIT) throw fail("quota_atteint", "Tu as fait beaucoup de recherches aujourd'hui. Cherche sur la carte de ton téléphone, ou reviens demain.");
    transaction.set(ref, { n: n + 1, expireLe: Timestamp.fromMillis(now.getTime() + 2 * 86_400_000) });
  });
}

/** About one kilometre: enough to find shops, too vague to find a home. */
function coordinate(value: unknown, limit: number): number {
  if (typeof value !== "number" || !Number.isFinite(value) || Math.abs(value) > limit) throw fail("entree_invalide", "Position invalide.");
  const rounded = Math.round(value * 100) / 100;
  // -0.001 rounds to -0, written « -0.00 »: the same square as 0.00 would get a second cache entry.
  return rounded === 0 ? 0 : rounded;
}

export interface StoresResult {
  magasins: Store[];
}

/**
 * The shops near a rounded position. The position is never stored with the person: the cache is by square kilometre,
 * shared by everyone, and nothing is logged about it.
 */
export async function findStores(
  { db, fetcher = fetch, now = new Date(), wait = 1500 }: { db: Firestore; fetcher?: typeof fetch; now?: Date; wait?: number }, uid: string, data: unknown,
): Promise<StoresResult> {
  const input = asObject(data);
  const lat = coordinate(input.lat, 85);
  const lng = coordinate(input.lng, 180);
  const cache = db.doc(`magasins/${lat.toFixed(2)}_${lng.toFixed(2)}`);
  const known = await cache.get();
  const expiry = known.get("expireLe") as Timestamp | undefined;
  if (expiry && expiry.toMillis() > now.getTime()) return { magasins: known.get("magasins") as Store[] };
  // Only what is asked of the shared map service counts.
  await count(db, uid, now);
  try {
    let stores: Store[] = [];
    for (const radius of RADII) {
      stores = await askMap(fetcher, lat, lng, radius, wait);
      if (stores.length >= ENOUGH) break;
    }
    const magasins = nearest(stores, lat, lng);
    const before = known.exists ? (known.get("magasins") as Store[]) : [];
    if (magasins.length === 0 && before.length > 0) return { magasins: before };
    await cache.set({ magasins, expireLe: Timestamp.fromMillis(now.getTime() + (magasins.length ? CACHE_DAYS : EMPTY_CACHE_DAYS) * 86_400_000) });
    return { magasins };
  } catch (error) {
    // The message of a network error can hold the address asked for, hence the position: only its name is logged.
    // Our own codes (`http_429`) hold nothing about the place.
    const { name, message } = error as Error;
    console.error("magasins_indisponibles", { error: /^(http_\d+|reponse_\w+)$/.test(message) ? message : name });
    // Shops rarely move: an old list is better than none.
    if (known.exists) return { magasins: known.get("magasins") as Store[] };
    throw fail("carte_indisponible", DOWN);
  }
}

export const trouverMagasins = onCall(
  { ...CALLABLE, timeoutSeconds: 60, maxInstances: 5 },
  (request) => findStores({ db: database() }, requireUid(request), request.data),
);
