import { FieldValue, type Firestore, type Query, type Timestamp, type Transaction } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, addDays, asObject, database, fail, montrealDay, readRoles, requireUid } from "./common.js";
import { DEFAULT_DAILY_CEILING } from "./quota.js";

/** Highest daily AI ceiling the dashboard accepts: a typo must not open the bill wide. */
export const MAX_CEILING = 100_000;

export interface JournalEntry {
  action: string;
  cible: string;
  details: Record<string, unknown>;
}

/** Throws unless this account is the admin; returns its display name for the journal. */
export async function requireAdmin(db: Firestore, uid: string): Promise<string> {
  if (!(await readRoles(db, uid)).admin) throw fail("role_requis", "Réservé à l'administrateur.");
  const nom = (await db.doc(`users/${uid}`).get()).get("nom") as unknown;
  return typeof nom === "string" && nom.trim() !== "" ? nom.trim() : "Admin";
}

/** One line of `journalAdmin`, written in the same transaction as the action it records. */
export function writeJournal(db: Firestore, transaction: Transaction, uid: string, nom: string, entry: JournalEntry): void {
  transaction.create(db.collection("journalAdmin").doc(), {
    ...entry, auteurId: uid, auteurNom: nom, creeLe: FieldValue.serverTimestamp(),
  });
}

export interface AiState {
  agentActif: boolean;
  plafondIaParJour: number;
  /** AI calls counted today (Montréal), and those made by accounts younger than a day. */
  aujourdhui: number;
  nouveaux: number;
  hier: number;
}

export interface CuisineFigures {
  id: string;
  nom: string;
  drapeau: string;
  actif: boolean;
  ressources: number;
  validees: number;
  brouillons: number;
  signalements: number;
}

export interface Dashboard {
  candidatures: number;
  signalements: number;
  validees: number;
  brouillons: number;
  comptes: number;
  ia: AiState;
  cuisines: CuisineFigures[];
  journal: Array<JournalEntry & { auteurNom: string; creeLe: string | null }>;
}

async function count(query: Query): Promise<number> {
  return (await query.count().get()).data().count;
}

export async function readAiState(db: Firestore, now: Date = new Date()): Promise<AiState> {
  const today = montrealDay(now);
  const [config, total, before] = await db.getAll(
    db.doc("config/app"), db.doc(`quotas/__total_${today}`), db.doc(`quotas/__total_${addDays(today, -1)}`),
  );
  const ceiling = config!.get("plafondIaParJour") as unknown;
  const number = (value: unknown) => (typeof value === "number" ? value : 0);
  return {
    agentActif: config!.get("agentActif") !== false,
    plafondIaParJour: typeof ceiling === "number" && ceiling >= 0 ? ceiling : DEFAULT_DAILY_CEILING,
    aujourdhui: number(total!.get("n")),
    nouveaux: number(total!.get("nouveaux")),
    hier: number(before!.get("n")),
  };
}

/** Every figure of the dashboard, counted on the server: the app never reads whole collections. */
export async function readDashboard(db: Firestore, uid: string, now: Date = new Date()): Promise<Dashboard> {
  await requireAdmin(db, uid);
  const recipes = db.collection("recettes");
  const reports = db.collection("signalements").where("statut", "==", "nouveau");
  const cuisines = await db.collection("cuisines").get();
  const [candidatures, signalements, validees, brouillons, comptes, ia, journal, perCuisine] = await Promise.all([
    count(db.collection("candidatures").where("statut", "==", "nouvelle")),
    count(reports),
    count(recipes.where("statut", "==", "validee")),
    count(recipes.where("statut", "==", "brouillon")),
    count(db.collection("users")),
    readAiState(db, now),
    db.collection("journalAdmin").orderBy("creeLe", "desc").limit(10).get(),
    Promise.all(cuisines.docs.map(async (c): Promise<CuisineFigures> => {
      const [v, b, s] = await Promise.all([
        count(recipes.where("cuisineId", "==", c.id).where("statut", "==", "validee")),
        count(recipes.where("cuisineId", "==", c.id).where("statut", "==", "brouillon")),
        count(reports.where("cuisineId", "==", c.id)),
      ]);
      const ids = c.get("ressourcesIds") as unknown;
      return {
        id: c.id,
        nom: String(c.get("nom") ?? c.id),
        drapeau: String(c.get("drapeau") ?? ""),
        actif: c.get("actif") !== false,
        ressources: Array.isArray(ids) ? ids.length : 0,
        validees: v, brouillons: b, signalements: s,
      };
    })),
  ]);
  return {
    candidatures, signalements, validees, brouillons, comptes, ia,
    cuisines: perCuisine.sort((a, b) => a.nom.localeCompare(b.nom, "fr")),
    journal: journal.docs.map((d) => ({
      action: String(d.get("action")),
      cible: String(d.get("cible") ?? ""),
      details: (d.get("details") as Record<string, unknown> | undefined) ?? {},
      auteurNom: String(d.get("auteurNom") ?? ""),
      creeLe: (d.get("creeLe") as Timestamp | undefined)?.toDate().toISOString() ?? null,
    })),
  };
}

/** Turns the AI on or off and sets the day's ceiling. `consumeQuota` reads both at every call: no release needed. */
export async function setAgent(db: Firestore, uid: string, data: unknown, now: Date = new Date()): Promise<AiState> {
  const nom = await requireAdmin(db, uid);
  const input = asObject(data);
  const change: { agentActif?: boolean; plafondIaParJour?: number } = {};
  if (input.agentActif !== undefined) {
    if (typeof input.agentActif !== "boolean") throw fail("entree_invalide", "Champ invalide : agentActif.");
    change.agentActif = input.agentActif;
  }
  if (input.plafondIaParJour !== undefined) {
    const value = input.plafondIaParJour;
    if (typeof value !== "number" || !Number.isInteger(value) || value < 0 || value > MAX_CEILING) {
      throw fail("entree_invalide", `Le plafond est un nombre entier entre 0 et ${MAX_CEILING}.`);
    }
    change.plafondIaParJour = value;
  }
  if (Object.keys(change).length === 0) throw fail("entree_invalide", "Rien à changer.");
  const ref = db.doc("config/app");
  await db.runTransaction(async (transaction) => {
    const before = await transaction.get(ref);
    const avant = Object.fromEntries(Object.keys(change).map((k) => [k, before.get(k) ?? null]));
    transaction.set(ref, change, { merge: true });
    writeJournal(db, transaction, uid, nom, { action: "regler_agent", cible: "config/app", details: { avant, apres: change } });
  });
  return readAiState(db, now);
}

export const lireTableauAdmin = onCall({ ...CALLABLE }, (request) => readDashboard(database(), requireUid(request)));

export const reglerAgent = onCall({ ...CALLABLE }, (request) => setAgent(database(), requireUid(request), request.data));
