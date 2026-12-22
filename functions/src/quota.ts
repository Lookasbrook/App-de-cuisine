import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { fail, montrealDay } from "./common.js";

export const DAILY_LIMITS = { analyserPhoto: 20, structurerRecette: 30, assistantCuisine: 40, repondreQuestion: 30, discuterAvecRibo: 60 } as const;

/** Counts one AI call, before it is made: a failed call may still be billed. */
export async function consumeQuota(
  db: Firestore, uid: string, name: keyof typeof DAILY_LIMITS, now: Date = new Date(),
): Promise<void> {
  const ref = db.doc(`quotas/${uid}_${name}_${montrealDay(now)}`);
  await db.runTransaction(async (transaction) => {
    const count = ((await transaction.get(ref)).get("n") as number | undefined) ?? 0;
    if (count >= DAILY_LIMITS[name]) {
      throw fail("quota_atteint", "Tu as atteint la limite d'aujourd'hui. Reviens demain, ou continue sans l'assistant.");
    }
    // Merge: the refund counter must survive each new call.
    transaction.set(ref, { n: count + 1, expireLe: Timestamp.fromMillis(now.getTime() + 2 * 86_400_000) }, { merge: true });
  });
}

export const MAX_DAILY_REFUNDS = 5;

/** Gives back a call that the model never answered: an outage must not cost the person their questions. */
export async function refundQuota(
  db: Firestore, uid: string, name: keyof typeof DAILY_LIMITS, now: Date = new Date(),
): Promise<void> {
  const ref = db.doc(`quotas/${uid}_${name}_${montrealDay(now)}`);
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const count = (snapshot.get("n") as number | undefined) ?? 0;
    const refunds = (snapshot.get("rendus") as number | undefined) ?? 0;
    // Capped: questions built to make the model fail must not turn into unlimited free calls.
    if (count > 0 && refunds < MAX_DAILY_REFUNDS) transaction.update(ref, { n: count - 1, rendus: refunds + 1 });
  });
}
