import { createHash, timingSafeEqual } from "node:crypto";
import { FieldValue, Timestamp, type Firestore } from "firebase-admin/firestore";
import { defineSecret } from "firebase-functions/params";
import { onRequest } from "firebase-functions/v2/https";
import { database, REGION } from "./common.js";

const webhookSecret = defineSecret("REVENUECAT_WEBHOOK_SECRET");
const inEmulator = process.env.FUNCTIONS_EMULATOR === "true";

export const ENTITLEMENT = "ribo_plus";
/** Shorter than this is a placeholder, not a secret (`openssl rand -hex 32` gives 64 characters). */
export const MIN_SECRET_LENGTH = 24;

type Status = "actif" | "essai" | "expire";

/** What an event says of the subscription, before it is compared with what we already know. */
export interface SubscriptionChange {
  actif: boolean;
  statut: Status;
  produit: string | null;
  /** Milliseconds; null for a purchase that never expires. */
  expireLe: number | null;
}

const HANDLED: ReadonlySet<string> = new Set([
  "INITIAL_PURCHASE", "RENEWAL", "UNCANCELLATION", "NON_RENEWING_PURCHASE",
  "EXPIRATION", "CANCELLATION", "BILLING_ISSUE", "PRODUCT_CHANGE",
]);

const text = (value: unknown): string | null => (typeof value === "string" && value !== "" ? value : null);
const millis = (value: unknown): number | null => (typeof value === "number" && Number.isFinite(value) && value > 0 ? value : null);
const list = (value: unknown): unknown[] => (Array.isArray(value) ? value : []);
/** One of our uids: never a path, never an anonymous RevenueCat id (`$RCAnonymousID:…`). */
const uidOf = (values: unknown[]): string | null =>
  (values.find((v) => typeof v === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(v)) as string | undefined) ?? null;

/** Compares digests, so that neither the length nor the first wrong character shows in the time taken. */
export function authorized(header: string | undefined, secret: string): boolean {
  if (secret.length < MIN_SECRET_LENGTH) {
    console.error("revenuecat_secret_absent");
    return false;
  }
  const digest = (value: string) => createHash("sha256").update(value).digest();
  return timingSafeEqual(digest(header ?? ""), digest(`Bearer ${secret}`));
}

/**
 * Access follows the dates, not the name of the event: a person who cancels keeps what they paid for until the end.
 * Null when the event changes nothing for us.
 */
export function changeFrom(event: Record<string, unknown>, now: Date): SubscriptionChange | null {
  const type = text(event.type);
  if (!type || !HANDLED.has(type)) return null;
  // The BILLING_ISSUE sent with it says the same, and knows the grace period.
  if (type === "CANCELLATION" && event.cancel_reason === "BILLING_ERROR") return null;
  const produit = text(event.product_id);
  const expiration = millis(event.expiration_at_ms);
  if (type === "EXPIRATION") return { actif: false, statut: "expire", produit, expireLe: expiration ?? now.getTime() };
  const end = type === "BILLING_ISSUE"
    ? Math.max(expiration ?? 0, millis(event.grace_period_expiration_at_ms) ?? 0) || null
    : expiration;
  // Only a one-time purchase may have no end: a subscription without one must not become free for life.
  if (end === null && type !== "NON_RENEWING_PURCHASE") return null;
  const actif = end === null || end > now.getTime();
  return { actif, statut: !actif ? "expire" : event.period_type === "TRIAL" ? "essai" : "actif", produit, expireLe: end };
}

interface Stored {
  actif?: boolean;
  statut?: Status;
  produit?: string | null;
  expireLe?: Timestamp | null;
  evenementLe?: Timestamp;
}
const stillActive = (s: Stored | undefined, now: Date) =>
  s?.actif === true && (!s.expireLe || s.expireLe.toMillis() > now.getTime());

export type Outcome = "enregistre" | "ignore";

/** Writes `users/{uid}.abonnement`. RevenueCat may send an event twice, or late: the most recent one wins. */
export async function applyEvent(db: Firestore, event: Record<string, unknown>, now: Date = new Date()): Promise<Outcome> {
  if (event.type === "TRANSFER") return transfer(db, event, now);
  const change = changeFrom(event, now);
  if (!change) return "ignore";
  if (!list(event.entitlement_ids).includes(ENTITLEMENT)) {
    // Most likely a product not attached to the entitlement in the RevenueCat dashboard.
    console.warn("revenuecat_autre_droit", { type: event.type, produit: change.produit });
    return "ignore";
  }
  const uid = uidOf([event.app_user_id, event.original_app_user_id, ...list(event.aliases)]);
  if (!uid) {
    console.warn("revenuecat_sans_compte", { type: event.type });
    return "ignore";
  }
  const at = millis(event.event_timestamp_ms) ?? now.getTime();
  const ref = db.doc(`users/${uid}`);
  return db.runTransaction(async (transaction) => {
    const user = await transaction.get(ref);
    // Never created here: a deleted account must not come back (Loi 25).
    if (!user.exists) return "ignore";
    const known = user.get("abonnement") as Stored | undefined;
    if (known?.evenementLe && known.evenementLe.toMillis() > at) return "ignore";
    // The end of the old plan does not end the new one.
    if (!change.actif && stillActive(known, now) && known!.produit !== change.produit) return "ignore";
    transaction.update(ref, {
      abonnement: {
        ...change,
        expireLe: change.expireLe === null ? null : Timestamp.fromMillis(change.expireLe),
        evenementLe: Timestamp.fromMillis(at),
        majLe: FieldValue.serverTimestamp(),
      },
    });
    return "enregistre";
  });
}

/** « Restaurer mes achats » from another account of ours: the subscription follows the store account that paid. */
async function transfer(db: Firestore, event: Record<string, unknown>, now: Date): Promise<Outcome> {
  const from = uidOf(list(event.transferred_from));
  const to = uidOf(list(event.transferred_to));
  if (!from || !to || from === to) return "ignore";
  const at = millis(event.event_timestamp_ms) ?? now.getTime();
  const [source, target] = [db.doc(`users/${from}`), db.doc(`users/${to}`)];
  return db.runTransaction(async (transaction) => {
    const [giver, receiver] = await transaction.getAll(source, target);
    const moved = giver!.get("abonnement") as Stored | undefined;
    if (!receiver!.exists || !stillActive(moved, now)) return "ignore";
    const stamp = { evenementLe: Timestamp.fromMillis(at), majLe: FieldValue.serverTimestamp() };
    transaction.update(target, { abonnement: { ...moved, ...stamp } });
    transaction.update(source, { abonnement: { ...moved, actif: false, statut: "expire", ...stamp } });
    return "enregistre";
  });
}

export interface WebhookRequest {
  method: string;
  authorization: string | undefined;
  body: unknown;
}

/** An error thrown here becomes a 500: RevenueCat then sends the event again. */
export async function handleWebhook(
  deps: { db: () => Firestore; secret: string; now?: Date }, request: WebhookRequest,
): Promise<{ status: number; body: string }> {
  if (request.method !== "POST") return { status: 405, body: "POST" };
  if (!authorized(request.authorization, deps.secret)) return { status: 401, body: "non autorisé" };
  const event = (request.body as { event?: unknown } | null | undefined)?.event;
  if (typeof event !== "object" || event === null || Array.isArray(event)) return { status: 400, body: "événement absent" };
  const outcome = await applyEvent(deps.db(), event as Record<string, unknown>, deps.now);
  // No uid in the logs.
  console.info("revenuecat", { type: text((event as { type?: unknown }).type), resultat: outcome });
  return { status: 200, body: outcome };
}

/** Called by RevenueCat's servers, not by the app: the shared secret stands in for App Check. See docs/PAYMENTS_SETUP.md. */
export const webhookRevenueCat = onRequest(
  { region: REGION, secrets: inEmulator ? [] : [webhookSecret], cors: false, invoker: "public", timeoutSeconds: 30, maxInstances: 5 },
  async (request, response) => {
    try {
      const secret = (inEmulator ? process.env.REVENUECAT_WEBHOOK_SECRET ?? "" : webhookSecret.value()).trim();
      const { status, body } = await handleWebhook(
        { db: database, secret }, { method: request.method, authorization: request.get("authorization"), body: request.body },
      );
      response.status(status).send(body);
    } catch (error) {
      console.error("revenuecat_echec", { error: error instanceof Error ? error.name : "inconnue" });
      response.status(500).send("erreur");
    }
  },
);
