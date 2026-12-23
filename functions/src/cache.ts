/** Held per database, so that two of them (tests, another project) never share an answer. */
const memory = new WeakMap<object, Map<string, { at: number; value: Promise<unknown> }>>();

/** The same for everybody and rarely changed. Nothing about a person ever goes in here. In the emulator, always read again. */
const live = !process.env.FIRESTORE_EMULATOR_HOST;
export const CACHE_MS = { recettes: live ? 60_000 : 0, catalogue: live ? 5 * 60_000 : 0 };

/** Loads once, then answers from memory for `ttl` ms. Calls made together share one reading; a failure is never kept. */
export function remember<T>(owner: object, key: string, ttl: number, load: () => Promise<T>, now: () => number = Date.now): Promise<T> {
  const mine = memory.get(owner) ?? new Map<string, { at: number; value: Promise<unknown> }>();
  memory.set(owner, mine);
  const known = mine.get(key);
  if (known && now() - known.at < ttl) return known.value as Promise<T>;
  const value = load();
  mine.set(key, { at: now(), value });
  value.catch(() => { if (mine.get(key)?.value === value) mine.delete(key); });
  return value;
}

export const forget = (owner: object, key: string) => memory.get(owner)?.delete(key);
