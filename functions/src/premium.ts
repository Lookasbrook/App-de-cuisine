import type { Firestore } from "firebase-admin/firestore";

/** What a profile snapshot offers here: enough for a real one and for the tests. */
interface ProfileFields {
  get(field: string): unknown;
}

/** `users/{uid}.abonnement`, written by `webhookRevenueCat` only. No end date means a purchase that never expires. */
function subscriptionActive(value: unknown, now: Date): boolean {
  const subscription = value as { actif?: unknown; expireLe?: unknown } | null | undefined;
  if (subscription?.actif !== true) return false;
  const end = subscription.expireLe;
  if (end === null || end === undefined) return true;
  const millis = (end as { toMillis?: () => number }).toMillis?.();
  // An unreadable date does not open the door.
  return typeof millis === "number" && millis > now.getTime();
}

/** Ribo+, bought or given: admins and cooks never meet the paywall. */
export function isPremiumProfile(profile: ProfileFields, now: Date = new Date()): boolean {
  const roles = profile.get("roles") as { admin?: unknown; ressource?: unknown } | null | undefined;
  if (roles?.admin === true) return true;
  if (Array.isArray(roles?.ressource) && roles.ressource.length > 0) return true;
  return subscriptionActive(profile.get("abonnement"), now);
}

export async function isUserPremium(db: Firestore, uid: string, now: Date = new Date()): Promise<boolean> {
  return isPremiumProfile(await db.doc(`users/${uid}`).get(), now);
}
