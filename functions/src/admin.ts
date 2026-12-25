import { FieldValue, type Firestore, type Query, type Timestamp, type Transaction } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { getAuth } from "firebase-admin/auth";
import { CALLABLE, addDays, asId, asObject, asText, database, defaultApp, fail, montrealDay, readRoles, requireUid } from "./common.js";
import { DEFAULT_DAILY_CEILING } from "./quota.js";

/** Highest daily AI ceiling the dashboard accepts: a typo must not open the bill wide. */
export const MAX_CEILING = 100_000;

export interface JournalEntry {
  action: string;
  cible: string;
  details: Record<string, unknown>;
  /** The person the action is about: `supprimerCompte` finds their lines with it and removes what identifies them. */
  personneId?: string;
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
  /** The cooks of this cuisine, by name, for the cuisines page. */
  personnes: Array<{ uid: string; nom: string }>;
  validees: number;
  brouillons: number;
  signalements: number;
}

export interface Dashboard {
  candidatures: number;
  /** What cooks sent (notes, recipes), waiting in `/admin/approbations`. */
  aApprouver: number;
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
  const [candidatures, aApprouver, signalements, validees, brouillons, comptes, ia, journal, perCuisine] = await Promise.all([
    count(db.collection("candidatures").where("statut", "==", "nouvelle")),
    count(db.collection("contributions").where("statut", "==", "en_attente")),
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
      const ids = cooksOf(c.get("ressourcesIds"));
      const people = ids.length === 0 ? [] : await db.getAll(...ids.map((id) => db.doc(`users/${id}`)));
      return {
        id: c.id,
        nom: String(c.get("nom") ?? c.id),
        drapeau: String(c.get("drapeau") ?? ""),
        // Same test as the app (cuisine.dart): a cuisine without a cook is never shown.
        actif: c.get("actif") === true && ids.length > 0,
        ressources: ids.length,
        personnes: people.map((p) => ({ uid: p.id, nom: String(p.get("nom") ?? "") || p.id })),
        validees: v, brouillons: b, signalements: s,
      };
    })),
  ]);
  return {
    candidatures, aApprouver, signalements, validees, brouillons, comptes, ia,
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

/** Shows or hides a cuisine in the app. A visible cuisine always has a cook (specification). */
export async function setCuisineVisible(db: Firestore, uid: string, data: unknown): Promise<{ cuisineId: string; actif: boolean }> {
  const nom = await requireAdmin(db, uid);
  const input = asObject(data);
  const cuisineId = asId(input.cuisineId, "cuisineId");
  if (typeof input.actif !== "boolean") throw fail("entree_invalide", "Champ invalide : actif.");
  const actif = input.actif;
  const ref = db.doc(`cuisines/${cuisineId}`);
  await db.runTransaction(async (transaction) => {
    const cuisine = await transaction.get(ref);
    if (!cuisine.exists) throw fail("introuvable", "Cuisine introuvable.");
    if (actif && cooksOf(cuisine.get("ressourcesIds")).length === 0) {
      throw fail("deja_traitee", "Une cuisine visible doit avoir au moins une cuisinière.");
    }
    transaction.update(ref, { actif });
    writeJournal(db, transaction, uid, nom, {
      action: actif ? "afficher_cuisine" : "masquer_cuisine", cible: cuisineId, details: { nom: cuisine.get("nom") ?? cuisineId },
    });
  });
  return { cuisineId, actif };
}

function cooksOf(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((v): v is string => typeof v === "string") : [];
}

/**
 * Gives or takes the cook role for one cuisine, on the account and on the cuisine together.
 * An account is found by its sign-in email; none is ever created here.
 */
export async function changeCook(
  db: Firestore, uid: string, data: unknown, findByEmail: (email: string) => Promise<FoundAccount | null> = findAccount,
): Promise<{ cuisineId: string; uid: string; action: "ajouter" | "retirer" }> {
  const nom = await requireAdmin(db, uid);
  const input = asObject(data);
  const cuisineId = asId(input.cuisineId, "cuisineId");
  if (input.action !== "ajouter" && input.action !== "retirer") throw fail("entree_invalide", "Champ invalide : action.");
  const action = input.action;
  let target: string;
  if (action === "ajouter") {
    const email = asText(input.courriel, "courriel", 3, 254).toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw fail("entree_invalide", "Champ invalide : courriel.");
    const found = await findByEmail(email);
    if (found === null) throw fail("introuvable", "Aucun compte avec ce courriel.");
    // Anyone can sign up with someone else's address; only a verified one (Google, Apple) proves it is theirs.
    if (!found.verified) {
      throw fail("deja_traitee", "Le courriel de ce compte n'est pas vérifié : la personne peut candidater depuis l'app.");
    }
    target = found.uid;
  } else {
    target = asId(input.uid, "uid");
  }
  const cuisineRef = db.doc(`cuisines/${cuisineId}`);
  const userRef = db.doc(`users/${target}`);
  await db.runTransaction(async (transaction) => {
    const [cuisine, user] = await transaction.getAll(cuisineRef, userRef);
    if (!cuisine!.exists) throw fail("introuvable", "Cuisine introuvable.");
    // The profile is made by the app at first launch: without it, the rules would refuse the person's own first save.
    if (action === "ajouter" && !user!.exists) throw fail("introuvable", "Ce compte n'a pas encore ouvert l'app.");
    const cooks = cooksOf(cuisine!.get("ressourcesIds"));
    if (action === "ajouter" && cooks.includes(target)) throw fail("deja_traitee", "Cette personne cuisine déjà pour cette cuisine.");
    if (action === "retirer") {
      // Either side is enough: a role left on one side only (drift, an old deletion) must still be removable.
      const roles = cooksOf((user!.get("roles") as { ressource?: unknown } | undefined)?.ressource);
      if (!cooks.includes(target) && !roles.includes(cuisineId)) throw fail("introuvable", "Cette personne ne cuisine pas pour cette cuisine.");
      const left = cooks.filter((c) => c !== target);
      if (cuisine!.get("actif") === true && cooks.includes(target) && left.length === 0) {
        throw fail("deja_traitee", "Masque d'abord la cuisine : elle n'aurait plus de cuisinière.");
      }
    }
    const change = action === "ajouter" ? FieldValue.arrayUnion : FieldValue.arrayRemove;
    transaction.update(cuisineRef, { ressourcesIds: change(target) });
    // Never create a profile that holds only roles.
    if (user!.exists) transaction.update(userRef, { "roles.ressource": change(cuisineId) });
    writeJournal(db, transaction, uid, nom, {
      action: action === "ajouter" ? "ajouter_ressource" : "retirer_ressource",
      cible: cuisineId,
      details: { nom: user!.get("nom") ?? "", cuisine: cuisine!.get("nom") ?? cuisineId },
      personneId: target,
    });
  });
  return { cuisineId, uid: target, action };
}

export interface FoundAccount {
  uid: string;
  verified: boolean;
}

async function findAccount(email: string): Promise<FoundAccount | null> {
  try {
    const user = await getAuth(defaultApp()).getUserByEmail(email);
    return { uid: user.uid, verified: user.emailVerified };
  } catch (error) {
    if ((error as { code?: string }).code === "auth/user-not-found") return null;
    throw error;
  }
}

export const modifierCuisine = onCall({ ...CALLABLE }, (request) => setCuisineVisible(database(), requireUid(request), request.data));

export const changerRessource = onCall({ ...CALLABLE }, (request) => changeCook(database(), requireUid(request), request.data));
