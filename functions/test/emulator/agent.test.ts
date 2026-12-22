import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { FakeProvider } from "../../src/ia/fake.js";
import { rateAnswer } from "../../src/noterReponse.js";
import { DAILY_LIMITS, MAX_DAILY_REFUNDS, consumeQuota, refundQuota } from "../../src/quota.js";
import { askQuestion } from "../../src/repondreQuestion.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { deleteAccount } from "../../src/supprimerCompte.js";
import { loadTests, runAgentTests } from "../../src/testsAgent.js";
import { closeSessions } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const USER = "demo-utilisateur";
const SENEGAL = "seed-ressource-senegal";
const QUEBEC = "seed-ressource-quebec";
const RECIPE = "yassa-poulet";
const db = adminDb();
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

const ask = (question = "Combien de citrons ?", ai = new FakeProvider(), etape: unknown = 0) =>
  askQuestion({ db, ai: () => ai }, USER, { recetteId: RECIPE, etape, question, langue: "fr" });

describe("repondreQuestion", () => {
  it("répond depuis la fiche, cite l'étape et garde la question, sans l'auteur, pour la cuisinière", async () => {
    const ai = new FakeProvider();
    const result = await ask("Combien de citrons ?", ai);
    expect(result.etape).toBe(0);
    expect(result.horsFiche).toBe(false);
    expect(result.reponse).toContain("étape 1");
    const content = JSON.parse(ai.requests[0]!.content!) as { question: string; etapes: unknown[]; notes: unknown[] };
    expect(content.question).toBe("Combien de citrons ?");
    expect(content.etapes.length).toBeGreaterThan(0);
    expect(ai.requests[0]!.instructions).toContain("N'invente jamais de recette");
    const saved = (await db.doc(`questionsAgent/${result.questionId}`).get()).data()!;
    expect(saved).toMatchObject({ recetteId: RECIPE, cuisineId: "senegal", statut: "a_noter", question: "Combien de citrons ?" });
    expect(Object.values(saved)).not.toContain(USER);
    expect(saved.expireLe).toBeDefined();
  });
  it("calcule les quantités pour les portions choisies, donne les substituts permis et la suite de l'échange", async () => {
    const recipe = (await db.doc(`recettes/${RECIPE}`).get()).data()! as { portionsDeBase: number; ingredients: { ingredientId: string; quantite: number }[] };
    const catalogue = new Map((await db.collection("ingredients").get()).docs.map((d) => [d.id, d.data() as { nom: string; substituts: { ingredientId: string }[]; allergenes?: string[] }]));
    type Sent = { portions: number; historique: object[]; ingredients: { nom: string; quantite: number; substituts: { nom: string }[] }[] };
    const sent = async () => {
      const ai = new FakeProvider();
      await askQuestion({ db, ai: () => ai }, USER, { recetteId: RECIPE, etape: 0, question: "Je peux remplacer ?", langue: "fr", portions: recipe.portionsDeBase * 2, historique: [{ question: "A ?", reponse: "B." }, { question: 3 }] });
      return JSON.parse(ai.requests[0]!.content!) as Sent;
    };
    const before = await sent();
    expect(before.portions).toBe(recipe.portionsDeBase * 2);
    expect(before.ingredients.map((i) => i.quantite)).toEqual(recipe.ingredients.map((i) => i.quantite * 2));
    expect(before.ingredients[0]!.nom).toBe(catalogue.get(recipe.ingredients[0]!.ingredientId)!.nom);
    expect(before.historique).toEqual([{ question: "A ?", reponse: "B." }]);
    // One substitute becomes something this person does not eat: it goes, the others stay.
    const swap = recipe.ingredients.flatMap((i) => catalogue.get(i.ingredientId)!.substituts)[0]!.ingredientId;
    const names = (s: Sent) => s.ingredients.flatMap((i) => i.substituts.map((x) => x.nom));
    expect(names(before)).toContain(catalogue.get(swap)!.nom);
    await db.doc(`users/${USER}`).set({ preferences: { exclus: [swap] } }, { merge: true });
    expect(names(await sent())).not.toContain(catalogue.get(swap)!.nom);
  });
  it("ne répond jamais sur un brouillon", async () => {
    await db.doc(`recettes/${RECIPE}`).update({ statut: "brouillon" });
    await expect(ask()).rejects.toMatchObject({ code: "not-found" });
  });
  it("refuse une question vide ou trop longue, et une étape inconnue devient null", async () => {
    await expect(ask("?")).rejects.toMatchObject({ code: "invalid-argument" });
    await expect(ask("x".repeat(301))).rejects.toMatchObject({ code: "invalid-argument" });
    const ai = new FakeProvider();
    const result = await ask("Et maintenant ?", ai, 99);
    expect(result.horsFiche).toBe(true);
    expect(JSON.parse(ai.requests[0]!.content!).etapeCourante).toBeNull();
  });
  it("écarte une étape ou des notes inventées par le modèle", async () => {
    const ai = new FakeProvider({ repondre_question: [{ reponse: "Oui.", etape: 42, horsFiche: false, notesUtilisees: ["inventee"] }] });
    const result = await ask("Je peux ?", ai);
    expect(result).toMatchObject({ etape: null, notesUtilisees: [] });
  });
  it("s'arrête au quota du jour sans appeler l'IA", async () => {
    for (let i = 0; i < DAILY_LIMITS.repondreQuestion; i++) await consumeQuota(db, USER, "repondreQuestion");
    const ai = new FakeProvider();
    await expect(ask("Combien de citrons ?", ai)).rejects.toMatchObject({ code: "resource-exhausted" });
    expect(ai.requests).toHaveLength(0);
  });
  it("rend une question si l'IA échoue, mais 5 fois par jour au plus", async () => {
    const failing = new FakeProvider({ repondre_question: [new Error("panne")] });
    for (let i = 0; i < MAX_DAILY_REFUNDS + 3; i++) {
      await consumeQuota(db, USER, "repondreQuestion");
      await refundQuota(db, USER, "repondreQuestion");
    }
    const quota = (await db.collection("quotas").where("rendus", ">=", 1).get()).docs[0]!;
    expect(quota.get("rendus")).toBe(MAX_DAILY_REFUNDS);
    expect(quota.get("n")).toBe(3);
    await expect(ask("Panne ?", failing)).rejects.toBeTruthy();
    expect((await quota.ref.get()).get("n")).toBe(4);
  });
});

describe("noterReponse : l'agent apprend des cuisinières", () => {
  it("une correction devient une note que l'agent reprend ensuite, et un test qui passe", async () => {
    const first = await ask("Combien de citrons ?");
    expect(first.reponse).not.toContain("6 citrons");

    const rated = await rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "a_corriger", correction: "Il faut 6 citrons verts, pressés." });
    expect(rated.statut).toBe("a_corriger");
    const note = (await db.doc(`recettes/${RECIPE}/notes/${rated.noteId}`).get()).data()!;
    expect(note).toMatchObject({ texte: "Il faut 6 citrons verts, pressés.", cuisineId: "senegal", auteurId: SENEGAL, etape: 0 });

    const ai = new FakeProvider();
    const second = await ask("Combien de citrons ?", ai);
    expect(JSON.parse(ai.requests[0]!.content!).notes).toHaveLength(1);
    expect(second.reponse).toContain("6 citrons verts");
    expect(second.notesUtilisees).toEqual([rated.noteId]);

    const tests = await loadTests(db, "senegal");
    expect(tests).toHaveLength(1);
    expect(tests[0]).toMatchObject({ question: "Combien de citrons ?", attendu: "Il faut 6 citrons verts, pressés." });
    const report = await runAgentTests(db, new FakeProvider(), tests);
    expect(report).toMatchObject({ total: 1, reussis: 1, echecs: [] });
  });
  it("une réponse juste devient la référence du test, sans note", async () => {
    const first = await ask();
    const rated = await rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "juste" });
    expect(rated.noteId).toBeNull();
    const test = (await db.doc(`testsAgent/${rated.testId}`).get()).data()!;
    expect(test).toMatchObject({ attendu: first.reponse, origine: "juste", reponseRefusee: null });
    expect((await db.collection(`recettes/${RECIPE}/notes`).get()).size).toBe(0);
  });
  it("un test échoue quand l'agent contredit la cuisinière", async () => {
    const first = await ask();
    await rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "a_corriger", correction: "Il faut 6 citrons verts." });
    const wrong = new FakeProvider({ repondre_question: [{ reponse: "Deux citrons suffisent.", etape: 0, horsFiche: false, notesUtilisees: [] }] });
    const report = await runAgentTests(db, wrong, await loadTests(db));
    expect(report.reussis).toBe(0);
    expect(report.echecs[0]).toMatchObject({ obtenu: "Deux citrons suffisent.", attendu: "Il faut 6 citrons verts." });
  });
  it("un test dont la recette n'est plus validée est ignoré, pas compté en échec", async () => {
    const first = await ask();
    await rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "juste" });
    await db.doc(`recettes/${RECIPE}`).update({ statut: "brouillon" });
    const report = await runAgentTests(db, new FakeProvider(), await loadTests(db));
    expect(report).toMatchObject({ total: 1, reussis: 0, echecs: [] });
    expect(report.ignores).toHaveLength(1);
  });
  it("seule une ressource de la cuisine, ou l'admin, note ; une seule fois ; une correction est obligatoire", async () => {
    const first = await ask();
    await expect(rateAnswer(db, QUEBEC, { questionId: first.questionId, verdict: "juste" })).rejects.toMatchObject({ code: "permission-denied" });
    await expect(rateAnswer(db, USER, { questionId: first.questionId, verdict: "juste" })).rejects.toMatchObject({ code: "permission-denied" });
    await expect(rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "a_corriger" })).rejects.toMatchObject({ code: "invalid-argument" });
    await expect(rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "peut-etre" })).rejects.toMatchObject({ code: "invalid-argument" });
    await rateAnswer(db, "demo-admin", { questionId: first.questionId, verdict: "juste" });
    await expect(rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "juste" })).rejects.toMatchObject({ code: "failed-precondition" });
    await expect(rateAnswer(db, SENEGAL, { questionId: "inconnue", verdict: "juste" })).rejects.toMatchObject({ code: "not-found" });
  });
  it("supprimer le compte d'une cuisinière retire son uid de ses notes et de ses notations, et garde la note", async () => {
    const first = await ask();
    const rated = await rateAnswer(db, SENEGAL, { questionId: first.questionId, verdict: "a_corriger", correction: "Il faut 6 citrons verts." });
    await deleteAccount({ db, bucket: () => ({ deleteFiles: async () => {} }) as never, deleteLogin: async () => {} }, SENEGAL);
    const note = (await db.doc(`recettes/${RECIPE}/notes/${rated.noteId}`).get()).data()!;
    expect(note.auteurId).toBeNull();
    expect(note.texte).toBe("Il faut 6 citrons verts.");
    expect((await db.doc(`questionsAgent/${first.questionId}`).get()).get("noteePar")).toBeNull();
  });
});
