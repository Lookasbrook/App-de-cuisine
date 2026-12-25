import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { requireAdmin, writeJournal } from "./admin.js";
import { normalize } from "./assistantCuisine.js";
import { forget } from "./cache.js";
import { CALLABLE, asObject, asText, database, fail, requireUid } from "./common.js";
import { COOKING_FUNCTIONS, isOneOf, strings, type Appliance } from "./model.js";

/** How many unknown appliances the admin page lists. */
export const TOP_UNKNOWN = 30;

export interface UnknownAppliance {
  /** The spelling most people used. */
  nom: string;
  /** People who added it to their kitchen: each counts once, whatever the spelling. */
  personnes: number;
  type: Appliance["type"];
  /** Every cooking function someone gave it, most frequent first. */
  fonctions: string[];
}

function mostFrequent<T>(counts: Map<T, number>): T[] {
  return [...counts.entries()].sort((a, b) => b[1] - a[1]).map(([value]) => value);
}

function bump<T>(counts: Map<T, number>, value: T): void {
  counts.set(value, (counts.get(value) ?? 0) + 1);
}

/**
 * The appliances people added that the catalogue lacks, most frequent first. Only names and counts leave:
 * no uid, no kitchen. Reads every setup document once (`collectionGroup`), which is fine while there are few thousands.
 */
export async function listUnknownAppliances(db: Firestore, uid: string): Promise<{ appareils: UnknownAppliance[]; cuisines: number }> {
  await requireAdmin(db, uid);
  const [catalogue, kitchens] = await Promise.all([
    db.collection("appareils").get(),
    // Only the setup documents hold the field: the kitchen's other documents (articles, courses…) are never read.
    // Needs the collection-group index on `appareilsPerso` (firestore.indexes.json).
    db.collectionGroup("cuisine").where("appareilsPerso", "!=", null).select("appareilsPerso").get(),
  ]);
  const known = new Set<string>();
  for (const doc of catalogue.docs) {
    for (const name of [doc.get("nom"), doc.get("nom_en")]) if (typeof name === "string") known.add(normalize(name));
  }

  const found = new Map<string, { people: number; names: Map<string, number>; types: Map<Appliance["type"], number>; functions: Map<string, number> }>();
  let scanned = 0;
  for (const doc of kitchens.docs) {
    // `users/{uid}/cuisine/config` holds the setup; the other documents of the collection hold no appliance.
    if (doc.id !== "config") continue;
    scanned += 1;
    const raw = doc.get("appareilsPerso") as unknown;
    const seen = new Set<string>();
    for (const item of Array.isArray(raw) ? raw : []) {
      if (typeof item !== "object" || item === null) continue;
      const a = item as Record<string, unknown>;
      const nom = typeof a.nom === "string" ? a.nom.trim().slice(0, 60) : "";
      const key = normalize(nom);
      if (!key || known.has(key) || seen.has(key)) continue;
      seen.add(key);
      const entry = found.get(key) ?? { people: 0, names: new Map(), types: new Map(), functions: new Map() };
      entry.people += 1;
      bump(entry.names, nom);
      bump(entry.types, a.type === "preparation" ? "preparation" : "cuisson");
      for (const f of strings(a.fonctions)) if (isOneOf(COOKING_FUNCTIONS, f)) bump(entry.functions, f);
      found.set(key, entry);
    }
  }

  const appareils = [...found.values()]
    .map((e) => ({ nom: mostFrequent(e.names)[0]!, personnes: e.people, type: mostFrequent(e.types)[0]!, fonctions: mostFrequent(e.functions) }))
    .sort((a, b) => b.personnes - a.personnes || a.nom.localeCompare(b.nom, "fr"))
    .slice(0, TOP_UNKNOWN);
  return { appareils, cuisines: scanned };
}

/** Puts an appliance in the catalogue: every new kitchen setup offers it from then on. Journaled. */
export async function addAppliance(db: Firestore, uid: string, data: unknown): Promise<Appliance> {
  const adminName = await requireAdmin(db, uid);
  const input = asObject(data);
  const nom = asText(input.nom, "nom", 2, 60);
  const nomEn = input.nom_en === undefined || input.nom_en === "" ? undefined : asText(input.nom_en, "nom_en", 2, 60);
  if (input.type !== "cuisson" && input.type !== "preparation") throw fail("entree_invalide", "Type d'appareil invalide.");
  const type = input.type;
  const raw = Array.isArray(input.fonctions) ? input.fonctions : null;
  if (raw === null || raw.length === 0 || raw.length > COOKING_FUNCTIONS.length || !raw.every((f) => isOneOf(COOKING_FUNCTIONS, f))) {
    throw fail("entree_invalide", "Choisis au moins une fonction de cuisson.");
  }
  const fonctions = [...new Set(raw as string[])];
  const id = normalize(nom).replaceAll(" ", "_").slice(0, 40);
  if (!/^[a-z0-9][a-z0-9_]*$/.test(id) || id.startsWith("perso_")) throw fail("entree_invalide", "Nom d'appareil invalide.");

  const appliance: Appliance = { id, nom, ...(nomEn ? { nom_en: nomEn } : {}), type, fonctions };
  await db.runTransaction(async (transaction) => {
    const catalogue = await transaction.get(db.collection("appareils"));
    const names = new Set(catalogue.docs.flatMap((d) => [d.get("nom"), d.get("nom_en")]).filter((n): n is string => typeof n === "string").map(normalize));
    if (catalogue.docs.some((d) => d.id === id) || names.has(normalize(nom)) || (nomEn !== undefined && names.has(normalize(nomEn)))) {
      throw fail("deja_traitee", "Cet appareil est déjà au catalogue.");
    }
    const { id: _id, ...fields } = appliance;
    transaction.create(db.doc(`appareils/${id}`), fields);
    writeJournal(db, transaction, uid, adminName, { action: "ajouter_appareil", cible: id, details: { nom } });
  });
  // This instance offers it at once; the others when their catalogue copy expires (5 minutes, cache.ts).
  forget(db, "appareils");
  return appliance;
}

export const listerAppareilsInconnus = onCall({ ...CALLABLE, timeoutSeconds: 60 }, (request) =>
  listUnknownAppliances(database(), requireUid(request)));

export const ajouterAppareil = onCall({ ...CALLABLE }, (request) => addAppliance(database(), requireUid(request), request.data));
