import { afterAll, beforeEach, describe, expect, it, vi } from "vitest";
import { findStores, readStores } from "../../src/trouverMagasins.js";
import { closeSessions, session } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const db = adminDb();
afterAll(closeSessions);
beforeEach(clearFirestore);

const shop = (id: number, name: string, tags: object = {}, lat = 45.52, lon = -73.58) =>
  ({ type: "node", id, lat, lon, tags: { name, shop: "supermarket", ...tags } });
const CITY = [
  shop(1, "Metro", { "addr:street": "Rue Ontario Est", "addr:housenumber": "12" }),
  shop(2, "Marché Africain", { shop: "grocery" }, 45.53),
  shop(3, "Couche-Tard", { shop: "convenience" }),
  shop(4, "Munchiz Exotique", { shop: "convenience" }),
  shop(5, "Boucherie du coin", { shop: "butcher" }),
  { type: "way", id: 6, center: { lat: 45.5, lon: -73.6 }, tags: { name: "IGA", shop: "supermarket" } },
  { type: "node", id: 7, tags: { name: "Sans position", shop: "supermarket" } },
  { type: "node", id: 8, lat: 45, lon: -73, tags: { shop: "supermarket" } },
];
const answering = (elements: object[]) => vi.fn<typeof fetch>(async () => new Response(JSON.stringify({ elements })));

describe("trouverMagasins", () => {
  it("garde les magasins utiles et reconnaît les épiceries du monde", () => {
    const stores = readStores({ elements: CITY });
    expect(stores.map((s) => s.nom)).toEqual(["Metro", "Marché Africain", "Munchiz Exotique", "Boucherie du coin", "IGA"]);
    expect(stores.filter((s) => s.monde).map((s) => s.nom)).toEqual(["Marché Africain", "Munchiz Exotique"]);
    expect(stores[0]).toMatchObject({ type: "supermarche", adresse: "12 Rue Ontario Est" });
    expect(() => readStores({ remark: "timeout" })).toThrow();
  });

  it("n'envoie qu'une position arrondie, et rien sur la personne", async () => {
    const fetcher = answering(CITY);
    await findStores({ db, fetcher }, "personne-1", { lat: 45.523456, lng: -73.581234 });
    const [, init] = fetcher.mock.calls[0]!;
    const sent = `${(init!.body as URLSearchParams).toString()} ${JSON.stringify(init!.headers)}`;
    expect(sent).toContain("45.52");
    expect(sent).not.toMatch(/45\.523|73\.581|personne/);
    const cached = (await db.collection("magasins").get()).docs;
    expect(cached.map((d) => d.id)).toEqual(["45.52_-73.58"]);
    expect(JSON.stringify(cached[0]!.data())).not.toContain("personne");
  });

  it("une position tout près de 0 garde la même clé que 0", async () => {
    const fetcher = answering(CITY);
    await findStores({ db, fetcher }, "a", { lat: -0.001, lng: -0.004 });
    await findStores({ db, fetcher }, "b", { lat: 0.001, lng: 0.002 });
    expect((await db.collection("magasins").get()).docs.map((d) => d.id)).toEqual(["0.00_0.00"]);
    expect(fetcher).toHaveBeenCalledTimes(1);
  });

  it("répond depuis la mémoire pour le même quartier, et garde l'ancienne liste si la carte tombe", async () => {
    const fetcher = answering(CITY);
    await findStores({ db, fetcher }, "a", { lat: 45.521, lng: -73.579 });
    await findStores({ db, fetcher }, "b", { lat: 45.519, lng: -73.581 });
    expect(fetcher).toHaveBeenCalledTimes(1);
    const down = vi.fn<typeof fetch>(async () => new Response("busy", { status: 429 }));
    const later = new Date(Date.now() + 30 * 86_400_000);
    expect((await findStores({ db, fetcher: down, now: later, wait: 0 }, "a", { lat: 45.52, lng: -73.58 })).magasins).toHaveLength(5);
    expect(down).toHaveBeenCalled();
    await expect(findStores({ db, fetcher: down, wait: 0 }, "a", { lat: 10, lng: 10 })).rejects.toMatchObject({ details: { raison: "carte_indisponible" } });
  });

  it("ne retient jamais une réponse coupée, et garde un vide un jour seulement", async () => {
    const cut = vi.fn<typeof fetch>(async () => new Response(JSON.stringify({ elements: [CITY[0]], remark: "runtime error: Query timed out in \"query\" at line 1" })));
    await expect(findStores({ db, fetcher: cut }, "a", { lat: 45.52, lng: -73.58 })).rejects.toMatchObject({ details: { raison: "carte_indisponible" } });
    expect((await db.collection("magasins").get()).empty).toBe(true);
    const now = new Date();
    expect((await findStores({ db, fetcher: answering([]), now }, "a", { lat: 1, lng: 1 })).magasins).toEqual([]);
    const tomorrow = new Date(now.getTime() + 25 * 3_600_000);
    expect((await findStores({ db, fetcher: answering(CITY), now: tomorrow }, "a", { lat: 1, lng: 1 })).magasins).toHaveLength(5);
    const later = new Date(now.getTime() + 30 * 86_400_000);
    expect((await findStores({ db, fetcher: answering([]), now: later }, "a", { lat: 1, lng: 1 })).magasins).toHaveLength(5);
  });

  it("réessaie une fois quand le service est occupé", async () => {
    let calls = 0;
    const busy = vi.fn<typeof fetch>(async () => (calls++ === 0 ? new Response("busy", { status: 504 }) : new Response(JSON.stringify({ elements: CITY }))));
    expect((await findStores({ db, fetcher: busy, wait: 0 }, "a", { lat: 2, lng: 2 })).magasins).toHaveLength(5);
    expect(busy).toHaveBeenCalledTimes(2);
  });

  it("ne prend pas un nom voisin pour une épicerie du monde", () => {
    const names = ["Bleu & Persillé", "Marché indépendant", "Épicerie indienne", "Marché Persan"];
    expect(readStores({ elements: names.map((n, i) => shop(i, n)) }).filter((s) => s.monde).map((s) => s.nom)).toEqual(["Épicerie indienne", "Marché Persan"]);
  });

  it("élargit le cercle à la campagne", async () => {
    const fetcher = answering([CITY[0]!]);
    expect((await findStores({ db, fetcher }, "a", { lat: 48, lng: -72 })).magasins).toHaveLength(1);
    expect(fetcher).toHaveBeenCalledTimes(2);
  });

  it("refuse une position invalide et s'arrête à la limite du jour", async () => {
    const fetcher = answering(CITY);
    for (const bad of [{}, { lat: "45", lng: 1 }, { lat: 91, lng: 0 }, { lat: Number.NaN, lng: 0 }, { lat: 0, lng: 999 }]) {
      await expect(findStores({ db, fetcher }, "a", bad)).rejects.toMatchObject({ details: { raison: "entree_invalide" } });
    }
    expect(fetcher).not.toHaveBeenCalled();
    // Only a new place costs something to the shared map service: the same one again is free, even once the limit is reached.
    for (let i = 0; i < 40; i++) await findStores({ db, fetcher }, "a", { lat: i, lng: -73.58 });
    for (let i = 0; i < 5; i++) expect((await findStores({ db, fetcher }, "a", { lat: 3, lng: -73.58 })).magasins).toHaveLength(5);
    await expect(findStores({ db, fetcher }, "a", { lat: 45.52, lng: -73.58 })).rejects.toMatchObject({ details: { raison: "quota_atteint" } });
    expect(fetcher).toHaveBeenCalledTimes(40);
  });

  it("demande un compte, et personne ne lit la mémoire directement", async () => {
    const visitor = await session(null);
    await expect(visitor.call("trouverMagasins", { lat: 45, lng: -73 })).rejects.toMatchObject({ code: "functions/unauthenticated" });
    const { doc, getDoc } = await import("firebase/firestore");
    await expect(getDoc(doc(visitor.store, "magasins/45.52_-73.58"))).rejects.toMatchObject({ code: "permission-denied" });
  });
});
