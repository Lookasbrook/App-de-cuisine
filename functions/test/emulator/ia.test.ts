import { getStorage } from "firebase-admin/storage";
import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { analysePhoto } from "../../src/analyserPhoto.js";
import { assistantTurn, type AssistantReply } from "../../src/assistantCuisine.js";
import { FakeProvider } from "../../src/ia/fake.js";
import { purgeOldPhotos } from "../../src/photos.js";
import { DAILY_LIMITS, consumeQuota } from "../../src/quota.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { structureRecipe } from "../../src/structurerRecette.js";
import { closeSessions, session } from "./session.js";
import { BUCKET, adminDb, clearFirestore } from "./setup.js";

const USER = "demo-utilisateur";
const db = adminDb();
const bucket = getStorage().bucket(BUCKET);
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

describe("analyserPhoto", () => {
  const path = `photos/${USER}/frigo.jpg`;
  const send = () => bucket.file(path).save(Buffer.from("image"), { contentType: "image/jpeg" });
  const exists = async () => (await bucket.file(path).exists())[0];
  const run = (ai = new FakeProvider(), uid = USER, photoPath: unknown = path) => analysePhoto({ db, bucket: () => bucket, ai: () => ai }, uid, { photoPath });

  it("rend des ingrédients de la liste avec leur zone, puis supprime la photo", async () => {
    await send();
    const ai = new FakeProvider();
    const result = await run(ai);
    expect(result.ingredients.map((i) => i.ingredientId)).toEqual(["tomate", "oignon", "poulet_cuisses", "petits_pois"]);
    expect(result.ingredients.find((i) => i.ingredientId === "petits_pois")!.zone).toBe("congelateur");
    expect(ai.requests[0]!.image?.mimeType).toBe("image/jpeg");
    expect(await exists()).toBe(false);
  });
  it("photo envoyée avec l'appel : même réponse, rien n'est stocké", async () => {
    const ai = new FakeProvider();
    const image = `/9j/${"A".repeat(60)}`;
    const result = await analysePhoto({ db, bucket: () => { throw new Error("stockage inutile"); }, ai: () => ai }, USER, { image });
    expect(result.ingredients).toHaveLength(4);
    expect(ai.requests[0]!.image).toEqual({ mimeType: "image/jpeg", base64: image });
    await expect(analysePhoto({ db, bucket: () => bucket, ai: () => ai }, USER, { image: "pas une image" })).rejects.toMatchObject({ code: "invalid-argument" });
  });
  it("facture : sa propre consigne, la même liste fermée ; mode inconnu refusé sans appeler l'IA", async () => {
    const ai = new FakeProvider();
    const image = `/9j/${"A".repeat(60)}`;
    const deps = { db, bucket: () => bucket, ai: () => ai };
    const result = await analysePhoto(deps, USER, { image, mode: "facture" });
    expect(result.ingredients.map((i) => i.ingredientId)).toContain("beurre_arachide");
    expect(ai.requests[0]!.instructions).toContain("facture d'épicerie");
    await expect(analysePhoto(deps, USER, { image, mode: "recu" })).rejects.toMatchObject({ code: "invalid-argument" });
    expect(ai.requests).toHaveLength(1);
  });
  it("supprime la photo même si l'IA est en panne", async () => {
    await send();
    await expect(run(new FakeProvider({ analyse_photo: [new Error("panne")] }))).rejects.toMatchObject({ code: "unavailable" });
    expect(await exists()).toBe(false);
  });
  it("supprime la photo même si le quota est atteint, sans appeler l'IA", async () => {
    for (let i = 0; i < DAILY_LIMITS.analyserPhoto; i++) await consumeQuota(db, USER, "analyserPhoto");
    await send();
    const ai = new FakeProvider();
    await expect(run(ai)).rejects.toMatchObject({ code: "resource-exhausted" });
    expect(ai.requests).toHaveLength(0);
    expect(await exists()).toBe(false);
  });
  it("refuse la photo d'un autre et ne la supprime pas", async () => {
    await send();
    await expect(run(new FakeProvider(), "autre")).rejects.toMatchObject({ code: "permission-denied" });
    expect(await exists()).toBe(true);
  });
  it("photo absente", async () => {
    await expect(run(new FakeProvider(), USER, `photos/${USER}/rien.jpg`)).rejects.toMatchObject({ code: "not-found" });
  });
  it("purge les photos de plus de 23 h seulement", async () => {
    await send();
    expect(await purgeOldPhotos(bucket, Date.now() + 22 * 3_600_000)).toBe(0);
    expect(await exists()).toBe(true);
    expect(await purgeOldPhotos(bucket, Date.now() + 24 * 3_600_000)).toBeGreaterThanOrEqual(1);
    expect(await exists()).toBe(false);
  });
});

describe("structurerRecette", () => {
  const input = { cuisineId: "senegal", texte: "Tu émincés deux oignons puis tu laisses mijoter." };
  it("réservée à la ressource de la cuisine, et n'écrit rien", async () => {
    const before = (await db.collection("recettes").get()).size;
    const ai = new FakeProvider();
    const result = await structureRecipe({ db, ai: () => ai }, "seed-ressource-senegal", input);
    expect(result.aCompleter).toEqual(["portionsDeBase"]);
    expect(result.nonReconnus).toEqual(["feuilles de baobab"]);
    expect((await db.collection("recettes").get()).size).toBe(before);
    for (const uid of [USER, "seed-ressource-quebec"]) {
      await expect(structureRecipe({ db, ai: () => ai }, uid, input)).rejects.toMatchObject({ code: "permission-denied" });
    }
    expect(ai.requests).toHaveLength(1);
  });
});

describe("assistantCuisine", () => {
  const talk = (ai = new FakeProvider(), langue = "fr") => {
    let state: AssistantReply | null = null;
    return async (reponse: { choix?: string[]; texte?: string; photoPath?: string } = {}) => {
      state = await assistantTurn({ db, bucket: () => bucket, ai: () => ai }, USER, state
        ? { etape: state.etape, reponse, installation: state.installation, appareilPropose: state.appareilPropose, langue }
        : { etape: "debut", langue });
      return state;
    };
  };

  it("installe une cuisine par choix tactiles, sans IA et sans rien écrire", async () => {
    const ai = new FakeProvider();
    const say = talk(ai);
    expect((await say()).etape).toBe("type_cuisine");
    expect((await say({ choix: ["en_l"] })).etape).toBe("equipement");
    const zones = await say({ choix: ["four", "plaque"] });
    expect(zones).toMatchObject({ etape: "zones", preselection: ["frigo", "congelateur", "garde_manger", "epices"] });
    const check = await say({ choix: ["epices"] });
    expect(check.etape).toBe("verification");
    expect(check.message).toContain("Four, Plaque de cuisson");
    expect(check.installation.zones).toEqual(["frigo", "garde_manger", "epices"]);
    expect((await say({ choix: ["oui"] })).etape).toBe("contenu");
    expect(await say({ choix: ["photo"] })).toMatchObject({ etape: "fin", choix: [{ id: "photo" }] });
    expect(ai.requests).toHaveLength(0);
    expect((await db.collection(`users/${USER}/cuisine`).get()).size).toBe(0);
  });
  it("en anglais : questions, choix et appareils en anglais", async () => {
    const say = talk(new FakeProvider(), "en");
    expect((await say()).message).toBe("What is your kitchen like?");
    const appliances = await say({ choix: ["en_l"] });
    expect(appliances.message).toBe("What appliances do you have?");
    expect(appliances.choix).toContainEqual({ id: "four", libelle: "Oven" });
    await say({ choix: ["four", "plaque"] });
    const check = await say({ choix: ["epices"] });
    expect(check.message).toContain("Oven, Stovetop");
    expect(check.message).toContain("Shall I save it?");
  });
  it("appareil inconnu : proposé, confirmé, gardé pour cet utilisateur", async () => {
    const say = talk();
    await say();
    await say({ choix: ["studio"] });
    expect((await say({ choix: ["plaque", "autre"] })).etape).toBe("autre_appareil");
    const proposal = await say({ texte: "Gaufrier" });
    expect(proposal).toMatchObject({ etape: "confirmer_appareil", appareilPropose: { id: "perso_gaufrier" } });
    expect(proposal.installation.appareilsPerso).toEqual([]);
    expect((await say({ choix: ["oui"] })).installation).toMatchObject({
      equipement: ["plaque", "perso_gaufrier"], appareilsPerso: [{ id: "perso_gaufrier", nom: "Gaufrier" }],
    });
    expect((await db.collection("appareils").get()).size).toBe(10);
  });
  it("appareil refusé : redemande, rien n'est ajouté", async () => {
    const say = talk();
    await say();
    await say({ choix: ["studio"] });
    await say({ choix: ["autre"] });
    await say({ texte: "Gaufrier" });
    expect(await say({ choix: ["non"] })).toMatchObject({ etape: "autre_appareil", installation: { equipement: [], appareilsPerso: [] } });
  });
  it("appareil par photo : la photo est supprimée ; celle d'un autre est refusée", async () => {
    const path = `photos/${USER}/appareil.jpg`;
    await bucket.file(path).save(Buffer.from("x"), { contentType: "image/jpeg" });
    const call = (photoPath: string) => assistantTurn({ db, bucket: () => bucket, ai: () => new FakeProvider() }, USER,
      { etape: "autre_appareil", reponse: { photoPath }, installation: {} });
    expect((await call(path)).etape).toBe("confirmer_appareil");
    expect((await bucket.file(path).exists())[0]).toBe(false);
    await expect(call("photos/autre/x.jpg")).rejects.toMatchObject({ code: "permission-denied" });
  });
  it("appareil par photo envoyée avec l'appel : rien n'est stocké", async () => {
    const reply = await assistantTurn({ db, bucket: () => { throw new Error("stockage interdit"); }, ai: () => new FakeProvider() }, USER,
      { etape: "autre_appareil", reponse: { image: `/9j/${"A".repeat(40)}` }, installation: {} });
    expect(reply.etape).toBe("confirmer_appareil");
  });
  it("un appareil du catalogue écrit au clavier n'appelle pas l'IA", async () => {
    const ai = new FakeProvider();
    const reply = await assistantTurn({ db, bucket: () => bucket, ai: () => ai }, USER, { etape: "autre_appareil", reponse: { texte: "air Fryer" }, installation: {} });
    expect(reply.appareilPropose?.id).toBe("air_fryer");
    expect(ai.requests).toHaveLength(0);
  });
  it("réponse libre : libellé, puis IA, sinon la question revient", async () => {
    const say = talk(new FakeProvider({ interpreter_reponse: [{ ids: ["chateau"] }, { ids: ["partagee"] }] }));
    await say();
    expect(await say({ texte: "blabla" })).toMatchObject({ etape: "type_cuisine", message: expect.stringContaining("Je n'ai pas compris") });
    expect((await say({ texte: "avec mes colocs" })).installation.typeCuisine).toBe("partagee");
  });
  it("sans réponse, la question revient", async () => {
    const say = talk();
    await say();
    expect((await say({})).etape).toBe("type_cuisine");
  });
  it("étape inconnue : refusée", async () => {
    await expect(assistantTurn({ db, bucket: () => bucket, ai: () => new FakeProvider() }, USER, { etape: "pirater" })).rejects.toMatchObject({ code: "invalid-argument" });
  });
});

describe("appel depuis l'app", () => {
  it("les fonctions répondent, exigent un compte et protègent les photos des autres", async () => {
    const user = await session("utilisateur@demo.test");
    const visitor = await session(null);
    expect(await user.call("assistantCuisine", { etape: "debut" })).toMatchObject({ etape: "type_cuisine" });
    for (const name of ["assistantCuisine", "analyserPhoto", "structurerRecette"]) {
      await expect(visitor.call(name, {}), name).rejects.toMatchObject({ code: "functions/unauthenticated" });
    }
    await expect(user.call("analyserPhoto", { photoPath: "photos/autre/x.jpg" })).rejects.toMatchObject({
      code: "functions/permission-denied", details: { raison: "role_requis" },
    });
  });
});
