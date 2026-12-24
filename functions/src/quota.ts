import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { fail, montrealDay } from "./common.js";
import { isPremiumProfile } from "./premium.js";

/** Calls a day for a free account. The kitchen setup (`assistantCuisine`) is part of the start: the same for everybody. */
export const DAILY_LIMITS = {
  analyserPhoto: 2, structurerRecette: 30, assistantCuisine: 40,
  repondreQuestion: 5, discuterAvecRibo: 5, interviewerCuisiniere: 80,
  parlerTexte: 50,
} as const;

type AiFunction = keyof typeof DAILY_LIMITS;

/** With Ribo+, and for admins and cooks: more than a day of cooking asks for, still a limit against abuse. */
export const PREMIUM_DAILY_LIMITS: Record<AiFunction, number> = {
  ...DAILY_LIMITS,
  analyserPhoto: 30, repondreQuestion: 100, discuterAvecRibo: 100, parlerTexte: 300,
};

/** AI calls allowed per day for everybody together. `config/app.plafondIaParJour` changes it without a new release. */
export const DEFAULT_DAILY_CEILING = 1500;
/** The voice counts apart, so that heavy listeners cannot turn the rest of the AI off. `config/app.plafondVoixParJour` changes it. */
export const DEFAULT_VOICE_DAILY_CEILING = 2000;

/** Accounts younger than this share only part of the ceiling: accounts made in series cannot turn the AI off for the others. */
const NEW_ACCOUNT_MS = 86_400_000;
const NEW_ACCOUNTS_SHARE = 0.5;
const WARN_AT = 0.8;

/** What the person can do instead while the AI is off. */
const PAUSED: Record<AiFunction, string> = {
  analyserPhoto: "La lecture de photo fait une pause. Coche tes ingrédients dans la liste.",
  structurerRecette: "L'aide à la rédaction fait une pause. Remplis la fiche à la main.",
  assistantCuisine: "La reconnaissance fait une pause. Choisis une réponse proposée.",
  repondreQuestion: "L'assistant fait une pause. La recette reste complète : suis les étapes.",
  discuterAvecRibo: "La recherche fait une pause. Tu peux toujours explorer les plats.",
  interviewerCuisiniere: "L'entretien IA fait une pause. Tu peux réessayer plus tard.",
  parlerTexte: "La voix naturelle fait une pause. La voix de ton téléphone prend le relais.",
};

/**
 * The one door to the AI. Stops when `config/app.agentActif` is false or when the day's ceiling is reached,
 * then counts one call for this person, before it is made: a failed call may still be billed.
 */
export async function consumeQuota(
  db: Firestore, uid: string, name: AiFunction, now: Date = new Date(),
): Promise<void> {
  const ref = db.doc(`quotas/${uid}_${name}_${montrealDay(now)}`);
  // Two underscores: never a Firebase uid.
  const voice = name === "parlerTexte";
  const totalRef = db.doc(`quotas/${voice ? "__total_voix_" : "__total_"}${montrealDay(now)}`);
  await db.runTransaction(async (transaction) => {
    const [mine, total, config, user] = await transaction.getAll(ref, totalRef, db.doc("config/app"), db.doc(`users/${uid}`));
    if (config!.get("agentActif") === false) throw fail("agent_coupe", PAUSED[name]);
    const set = config!.get(voice ? "plafondVoixParJour" : "plafondIaParJour") as unknown;
    const byDefault = voice ? DEFAULT_VOICE_DAILY_CEILING : DEFAULT_DAILY_CEILING;
    const ceiling = typeof set === "number" && set >= 0 ? set : byDefault;
    const all = (total!.get("n") as number | undefined) ?? 0;
    // The profile's creation time is set by Firestore and nobody can delete the profile from the app: it cannot be faked.
    const created = user!.createTime?.toMillis();
    const recent = created === undefined || now.getTime() - created < NEW_ACCOUNT_MS;
    const byRecent = (total!.get("nouveaux") as number | undefined) ?? 0;
    if (all >= ceiling || (recent && byRecent >= Math.ceil(ceiling * NEW_ACCOUNTS_SHARE))) {
      console.error("ia_plafond_atteint", { voix: voice, plafond: ceiling, total: all, nouveaux: byRecent });
      throw fail("agent_coupe", PAUSED[name]);
    }
    const count = (mine!.get("n") as number | undefined) ?? 0;
    // Read in the same transaction as the counters: a subscription counts from its very next call.
    const limits = isPremiumProfile(user!, now) ? PREMIUM_DAILY_LIMITS : DAILY_LIMITS;
    if (count >= limits[name]) {
      throw fail("quota_atteint", "Tu as atteint la limite d'aujourd'hui. Reviens demain, ou continue sans l'assistant.");
    }
    // Merge: the refund counter must survive each new call.
    transaction.set(ref, { n: count + 1, expireLe: Timestamp.fromMillis(now.getTime() + 2 * 86_400_000) }, { merge: true });
    if (all + 1 === Math.ceil(ceiling * WARN_AT)) console.error("ia_plafond_proche", { voix: voice, plafond: ceiling, total: all + 1, nouveaux: byRecent });
    transaction.set(totalRef, { n: all + 1, nouveaux: byRecent + (recent ? 1 : 0), expireLe: Timestamp.fromMillis(now.getTime() + 2 * 86_400_000) }, { merge: true });
  });
}

export const MAX_DAILY_REFUNDS = 5;

/** Gives back a call that the model never answered: an outage must not cost the person their questions. */
export async function refundQuota(
  db: Firestore, uid: string, name: AiFunction, now: Date = new Date(),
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

/** Runs one AI task behind the door, and gives the call back to the person when it fails. */
export async function withQuota<T>(db: Firestore, uid: string, name: AiFunction, run: () => Promise<T>): Promise<T> {
  await consumeQuota(db, uid, name);
  try {
    return await run();
  } catch (error) {
    // The day's total is not given back: the failed call may have been billed.
    await refundQuota(db, uid, name).catch((e: unknown) => console.error("quota_refund", { error: (e as Error).name }));
    throw error;
  }
}
