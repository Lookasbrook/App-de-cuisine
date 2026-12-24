import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { montrealDay, reasonOf } from "../../src/common.js";
import { isPremiumProfile, isUserPremium } from "../../src/premium.js";
import { consumeQuota, DAILY_LIMITS, DEFAULT_DAILY_CEILING, PREMIUM_DAILY_LIMITS } from "../../src/quota.js";
import { applyEvent, authorized, changeFrom, handleWebhook, type WebhookRequest } from "../../src/webhookRevenueCat.js";

const SECRET = "0123456789abcdef0123456789abcdef";
const NOW = new Date("2026-12-23T17:00:00Z");
const DAY = 86_400_000;
const at = (days: number) => NOW.getTime() + days * DAY;

/** Just enough of Firestore: documents by path, transactions run at once. */
function fakeDb(initial: Record<string, Record<string, unknown>> = {}) {
  const docs = new Map(Object.entries(initial));
  const snapshot = (path: string) => ({ exists: docs.has(path), get: (field: string) => docs.get(path)?.[field] });
  const write = (ref: { path: string }, data: Record<string, unknown>) => { docs.set(ref.path, { ...docs.get(ref.path), ...data }); };
  const transaction = {
    getAll: async (...refs: { path: string }[]) => refs.map((r) => snapshot(r.path)),
    get: async (ref: { path: string }) => snapshot(ref.path),
    set: write, update: write,
  };
  const db = {
    doc: (path: string) => ({ path, get: async () => snapshot(path) }),
    runTransaction: (run: (t: typeof transaction) => Promise<unknown>) => run(transaction),
  } as unknown as Firestore;
  const subscription = (uid = "moi") => docs.get(`users/${uid}`)?.abonnement as
    { actif: boolean; statut: string; produit: string | null; expireLe: Timestamp | null } | undefined;
  return { db, docs, subscription };
}

const event = (type: string, more: object = {}) => ({
  type, app_user_id: "moi", product_id: "ribo_plus_monthly", entitlement_ids: ["ribo_plus"], period_type: "NORMAL",
  event_timestamp_ms: NOW.getTime(), expiration_at_ms: at(30), ...more,
});

beforeEach(() => { for (const level of ["info", "warn", "error"] as const) vi.spyOn(console, level).mockImplementation(() => {}); });
afterEach(() => { vi.restoreAllMocks(); });

describe("webhook : qui peut l'appeler", () => {
  const call = (more: Partial<WebhookRequest> = {}, secret = SECRET) => {
    const store = fakeDb({ "users/moi": { nom: "Awa" } });
    const db = vi.fn(() => store.db);
    const request = { method: "POST", authorization: `Bearer ${SECRET}`, body: { event: event("INITIAL_PURCHASE") }, ...more };
    return handleWebhook({ db, secret, now: NOW }, request).then((reply) => ({ ...reply, db, store }));
  };

  it("le bon secret enregistre l'abonnement", async () => {
    const { status, store } = await call();
    expect(status).toBe(200);
    expect(store.subscription()).toMatchObject({ actif: true, statut: "actif" });
  });
  it.each([[undefined], [""], [SECRET], ["Bearer "], [`Bearer ${SECRET}x`], [`bearer ${SECRET}`]])("refuse l'en-tête %j sans toucher à la base", async (authorization) => {
    const { status, db } = await call({ authorization });
    expect(status).toBe(401);
    expect(db).not.toHaveBeenCalled();
  });
  it("un secret absent ou provisoire ferme la porte, même à qui le connaît", () => {
    expect(authorized("Bearer ", "")).toBe(false);
    expect(authorized("Bearer pas-encore-de-cle", "pas-encore-de-cle")).toBe(false);
  });
  it("GET et corps illisible refusés ; un événement de test est accepté sans rien écrire", async () => {
    expect((await call({ method: "GET" })).status).toBe(405);
    for (const body of [undefined, null, "x", {}, { event: [] }]) expect((await call({ body })).status).toBe(400);
    const test = await call({ body: { event: { type: "TEST", app_user_id: "moi" } } });
    expect(test.status).toBe(200);
    expect(test.store.subscription()).toBeUndefined();
  });
  it("les journaux ne portent pas l'identifiant de la personne", async () => {
    await call();
    expect(JSON.stringify(vi.mocked(console.info).mock.calls)).not.toContain("moi");
  });
});

describe("webhook : ce que dit chaque événement", () => {
  it.each(["INITIAL_PURCHASE", "RENEWAL", "UNCANCELLATION", "PRODUCT_CHANGE"])("%s ouvre l'accès jusqu'à la date", (type) => {
    expect(changeFrom(event(type), NOW)).toEqual({ actif: true, statut: "actif", produit: "ribo_plus_monthly", expireLe: at(30) });
  });
  it("l'essai gratuit est reconnu", () => {
    expect(changeFrom(event("INITIAL_PURCHASE", { period_type: "TRIAL", expiration_at_ms: at(7) }), NOW)).toMatchObject({ actif: true, statut: "essai" });
  });
  it("annuler garde l'accès jusqu'à la fin payée, pas après", () => {
    expect(changeFrom(event("CANCELLATION", { cancel_reason: "UNSUBSCRIBE" }), NOW)).toMatchObject({ actif: true, expireLe: at(30) });
    expect(changeFrom(event("CANCELLATION", { cancel_reason: "CUSTOMER_SUPPORT", expiration_at_ms: at(-1) }), NOW)).toMatchObject({ actif: false, statut: "expire" });
  });
  it("EXPIRATION ferme l'accès", () => {
    expect(changeFrom(event("EXPIRATION", { expiration_at_ms: at(0) }), NOW)).toMatchObject({ actif: false, statut: "expire" });
  });
  it("problème de paiement : ouvert pendant le délai de grâce seulement", () => {
    expect(changeFrom(event("BILLING_ISSUE", { expiration_at_ms: at(-1), grace_period_expiration_at_ms: at(5) }), NOW)).toMatchObject({ actif: true, expireLe: at(5) });
    expect(changeFrom(event("BILLING_ISSUE", { expiration_at_ms: at(-1), grace_period_expiration_at_ms: null }), NOW)).toMatchObject({ actif: false });
    expect(changeFrom(event("CANCELLATION", { cancel_reason: "BILLING_ERROR", expiration_at_ms: at(-1) }), NOW)).toBeNull();
  });
  it("sans date de fin : accordé à un achat unique, jamais à un abonnement", () => {
    expect(changeFrom(event("NON_RENEWING_PURCHASE", { expiration_at_ms: null }), NOW)).toMatchObject({ actif: true, expireLe: null });
    for (const type of ["INITIAL_PURCHASE", "RENEWAL", "BILLING_ISSUE"]) expect(changeFrom(event(type, { expiration_at_ms: null }), NOW)).toBeNull();
  });
});

describe("webhook : écriture", () => {
  it("active, puis expire, sans toucher au reste du profil", async () => {
    const { db, docs, subscription } = fakeDb({ "users/moi": { nom: "Awa", roles: {} } });
    expect(await applyEvent(db, event("INITIAL_PURCHASE"), NOW)).toBe("enregistre");
    expect(subscription()!.expireLe!.toMillis()).toBe(at(30));
    expect(await isUserPremium(db, "moi", NOW)).toBe(true);
    await applyEvent(db, event("EXPIRATION", { event_timestamp_ms: at(30) }), new Date(at(30)));
    expect(subscription()).toMatchObject({ actif: false, statut: "expire" });
    expect(await isUserPremium(db, "moi", new Date(at(30)))).toBe(false);
    expect(docs.get("users/moi")).toMatchObject({ nom: "Awa", roles: {} });
  });
  it("un événement arrivé en retard ne défait pas le plus récent", async () => {
    const { db, subscription } = fakeDb({ "users/moi": {} });
    await applyEvent(db, event("RENEWAL"), NOW);
    expect(await applyEvent(db, event("EXPIRATION", { event_timestamp_ms: at(-1) }), NOW)).toBe("ignore");
    expect(subscription()!.actif).toBe(true);
  });
  it("la fin de l'ancienne formule ne ferme pas la nouvelle", async () => {
    const { db, subscription } = fakeDb({ "users/moi": {} });
    await applyEvent(db, event("INITIAL_PURCHASE", { product_id: "ribo_plus_annual", expiration_at_ms: at(365) }), NOW);
    expect(await applyEvent(db, event("EXPIRATION", { event_timestamp_ms: at(1) }), new Date(at(1)))).toBe("ignore");
    expect(subscription()).toMatchObject({ actif: true, produit: "ribo_plus_annual" });
  });
  it("un compte supprimé n'est pas recréé, un autre droit ou un compte anonyme n'écrit rien", async () => {
    const { db, docs } = fakeDb({ "users/moi": {} });
    expect(await applyEvent(db, event("RENEWAL", { app_user_id: "parti" }), NOW)).toBe("ignore");
    expect(await applyEvent(db, event("RENEWAL", { entitlement_ids: ["autre"] }), NOW)).toBe("ignore");
    expect(await applyEvent(db, event("RENEWAL", { entitlement_ids: null }), NOW)).toBe("ignore");
    for (const id of ["$RCAnonymousID:abc", "moi/cuisine/config", "", 3]) expect(await applyEvent(db, event("RENEWAL", { app_user_id: id }), NOW)).toBe("ignore");
    expect([...docs]).toEqual([["users/moi", {}]]);
  });
  it("un identifiant anonyme retrouve le compte par ses alias", async () => {
    const { db, subscription } = fakeDb({ "users/moi": {} });
    await applyEvent(db, event("RENEWAL", { app_user_id: "$RCAnonymousID:abc", aliases: ["$RCAnonymousID:abc", "moi"] }), NOW);
    expect(subscription()!.actif).toBe(true);
  });
  it("restaurer sur un autre compte déplace l'abonnement", async () => {
    const { db, subscription } = fakeDb({ "users/moi": {}, "users/toi": {} });
    await applyEvent(db, event("INITIAL_PURCHASE"), NOW);
    const moved = { type: "TRANSFER", transferred_from: ["moi"], transferred_to: ["toi"], event_timestamp_ms: at(1) };
    expect(await applyEvent(db, moved, new Date(at(1)))).toBe("enregistre");
    expect(subscription("toi")).toMatchObject({ actif: true, produit: "ribo_plus_monthly" });
    expect(subscription("moi")!.actif).toBe(false);
  });
});

describe("gratuit ou Ribo+", () => {
  const profile = (fields: Record<string, unknown>) => ({ get: (field: string) => fields[field] });
  const paid = (more: object = {}) => ({ abonnement: { actif: true, expireLe: Timestamp.fromMillis(at(1)), ...more } });
  const reason = (run: Promise<unknown>) => run.then(() => null, reasonOf);
  /** Calls accepted before the first refusal. */
  const allowed = async (db: Firestore, name: keyof typeof DAILY_LIMITS) => {
    for (let n = 0; ; n++) if ((await reason(consumeQuota(db, "moi", name, NOW))) !== null) return n;
  };

  it("Ribo+ : abonnement en cours, admin ou cuisinière", () => {
    expect(isPremiumProfile(profile(paid()), NOW)).toBe(true);
    expect(isPremiumProfile(profile(paid({ expireLe: null })), NOW)).toBe(true);
    expect(isPremiumProfile(profile({ roles: { admin: true } }), NOW)).toBe(true);
    expect(isPremiumProfile(profile({ roles: { ressource: ["senegal"] } }), NOW)).toBe(true);
  });
  it("gratuit : rien, expiré, éteint ou illisible", () => {
    for (const fields of [
      {}, { roles: { admin: "oui", ressource: [] } }, paid({ actif: false }), paid({ actif: "true" }),
      paid({ expireLe: Timestamp.fromMillis(at(-1)) }), paid({ expireLe: "2099-01-01" }), { abonnement: true },
    ]) expect(isPremiumProfile(profile(fields), NOW)).toBe(false);
  });
  it.each(["discuterAvecRibo", "repondreQuestion", "analyserPhoto", "parlerTexte"] as const)("%s : la limite gratuite, puis celle de Ribo+", async (name) => {
    expect(PREMIUM_DAILY_LIMITS[name]).toBeGreaterThan(DAILY_LIMITS[name]);
    expect(await allowed(fakeDb({ "users/moi": {} }).db, name)).toBe(DAILY_LIMITS[name]);
    expect(await allowed(fakeDb({ "users/moi": paid() }).db, name)).toBe(PREMIUM_DAILY_LIMITS[name]);
    expect(await allowed(fakeDb({ "users/moi": { roles: { ressource: ["senegal"] } } }).db, name)).toBe(PREMIUM_DAILY_LIMITS[name]);
  });
  it("s'abonner après la limite gratuite rouvre tout de suite", async () => {
    const { db } = fakeDb({ "users/moi": {} });
    await allowed(db, "discuterAvecRibo");
    expect(await reason(consumeQuota(db, "moi", "discuterAvecRibo", NOW))).toBe("quota_atteint");
    await applyEvent(db, event("INITIAL_PURCHASE", { period_type: "TRIAL" }), NOW);
    expect(await reason(consumeQuota(db, "moi", "discuterAvecRibo", NOW))).toBeNull();
  });
  it("Ribo+ ne passe ni le plafond commun ni l'interrupteur", async () => {
    const total = `quotas/__total_${montrealDay(NOW)}`;
    expect(await reason(consumeQuota(fakeDb({ "users/moi": paid(), [total]: { n: DEFAULT_DAILY_CEILING } }).db, "moi", "discuterAvecRibo", NOW))).toBe("agent_coupe");
    expect(await reason(consumeQuota(fakeDb({ "users/moi": paid(), "config/app": { agentActif: false } }).db, "moi", "discuterAvecRibo", NOW))).toBe("agent_coupe");
  });
});
