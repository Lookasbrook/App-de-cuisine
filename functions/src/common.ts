import { getApps, initializeApp, type App } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { HttpsError, type CallableRequest, type FunctionsErrorCode } from "firebase-functions/v2/https";

export const REGION = "northamerica-northeast1";

/**
 * Every function the app calls. App Check refuses calls that do not come from our app, before any of our code runs.
 * The emulator has no App Check server, so it is off there and only there.
 */
export const CALLABLE = { region: REGION, enforceAppCheck: process.env.FUNCTIONS_EMULATOR !== "true" } as const;

/** `app-cuisine-dev-4c96`: development. Anything else, production included, is treated as real. */
export function isDevProject(projectId: string): boolean {
  return /-dev(-|$)/.test(projectId);
}

/** The only projects allowed to answer with the demo AI. Exact ids: a name pattern could catch a real project. */
export const DEMO_AI_PROJECTS: readonly string[] = ["app-cuisine-dev-4c96"];

/** The Firebase project these functions run in. */
export function currentProjectId(): string {
  try {
    return process.env.GCLOUD_PROJECT ?? (JSON.parse(process.env.FIREBASE_CONFIG ?? "{}") as { projectId?: string }).projectId ?? "";
  } catch {
    return "";
  }
}

/**
 * The default app, created on first use. Not `getApps().length === 0`: in production the functions SDK keeps a
 * named app of its own, so that test passed while no default app existed ("The default Firebase app does not exist").
 */
export function defaultApp(): App {
  return getApps().find((app) => app.name === "[DEFAULT]") ?? initializeApp();
}

export function database(): Firestore {
  return getFirestore(defaultApp());
}

export type Reason =
  | "non_connecte" | "role_requis" | "entree_invalide" | "introuvable"
  | "quota_atteint" | "ia_indisponible" | "deja_traitee" | "agent_coupe" | "carte_indisponible";

const CODES: Record<Reason, FunctionsErrorCode> = {
  non_connecte: "unauthenticated",
  role_requis: "permission-denied",
  entree_invalide: "invalid-argument",
  introuvable: "not-found",
  quota_atteint: "resource-exhausted",
  ia_indisponible: "unavailable",
  deja_traitee: "failed-precondition",
  agent_coupe: "unavailable",
  carte_indisponible: "unavailable",
};

/** The reason a function failed with, when it failed through fail(). */
export function reasonOf(error: unknown): Reason | null {
  const details = (error as { details?: { raison?: unknown } } | null)?.details;
  return typeof details?.raison === "string" ? (details.raison as Reason) : null;
}

export function fail(raison: Reason, message: string): HttpsError {
  return new HttpsError(CODES[raison], message, { raison });
}

export function requireUid(request: CallableRequest<unknown>): string {
  if (!request.auth) throw fail("non_connecte", "Connecte-toi pour continuer.");
  return request.auth.uid;
}

export function asObject(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw fail("entree_invalide", "Demande invalide.");
  }
  return value as Record<string, unknown>;
}

export function asText(value: unknown, field: string, min: number, max: number): string {
  const text = typeof value === "string" ? value.trim() : "";
  if (text.length < min || text.length > max) throw fail("entree_invalide", `Champ invalide : ${field}.`);
  return text;
}

/** Firestore document ids: no slash, so that a value can never point to another collection. */
export function asId(value: unknown, field: string): string {
  const id = asText(value, field, 1, 128);
  if (!/^[A-Za-z0-9_-]+$/.test(id)) throw fail("entree_invalide", `Champ invalide : ${field}.`);
  return id;
}

export interface Roles {
  admin: boolean;
  ressource: string[];
}

export async function readRoles(db: Firestore, uid: string): Promise<Roles> {
  const roles = (await db.doc(`users/${uid}`).get()).get("roles") as Partial<Roles> | undefined;
  return {
    admin: roles?.admin === true,
    ressource: Array.isArray(roles?.ressource) ? roles.ressource.filter((r) => typeof r === "string") : [],
  };
}

/** Calendar day in Montréal, as AAAA-MM-JJ. */
export function montrealDay(now: Date = new Date()): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/Toronto", year: "numeric", month: "2-digit", day: "2-digit",
  }).format(now);
}

export function addDays(day: string, count: number): string {
  const date = new Date(`${day}T00:00:00Z`);
  date.setUTCDate(date.getUTCDate() + count);
  return date.toISOString().slice(0, 10);
}
