import type { Firestore } from "firebase-admin/firestore";
import { beforeEach, describe, expect, it } from "vitest";
import { reasonOf } from "../../src/common.js";
import { reviewContribution, submitRecipeForReview } from "../../src/gererContributions.js";
import { FakeProvider } from "../../src/ia/fake.js";
import { runCookInterview, saveInterviewNote } from "../../src/interviewerCuisiniere.js";
import { loadNotes } from "../../src/repondreQuestion.js";
import { structureRecipe } from "../../src/structurerRecette.js";

type Data = Record<string, unknown>;

/** Just enough of Firestore: documents by path; a transaction's writes land only when it succeeds. */
function fakeDb(seed: Record<string, Data>) {
  const docs = new Map(Object.entries(seed));
  let nextId = 0;
  const snapshot = (path: string) => ({
    id: path.split("/").at(-1)!, ref: { path }, exists: docs.has(path),
    data: () => docs.get(path), get: (field: string) => docs.get(path)?.[field],
  });
  const ref = (path: string) => ({
    path, id: path.split("/").at(-1)!, get: async () => snapshot(path), set: async (data: Data) => { docs.set(path, data); },
  });
  const collection = (path: string) => {
    let max = Infinity;
    const query = {
      doc: () => ref(`${path}/auto${++nextId}`),
      orderBy: () => query,
      limit: (n: number) => { max = n; return query; },
      get: async () => ({
        docs: [...docs.keys()].filter((p) => p.startsWith(`${path}/`) && !p.slice(path.length + 1).includes("/")).slice(0, max).map(snapshot),
      }),
    };
    return query;
  };
  const runTransaction = async (run: (t: unknown) => Promise<unknown>) => {
    const writes: (() => void)[] = [];
    const read = async (r: { path: string }) => {
      if (writes.length > 0) throw new Error("Firestore : toutes les lectures avant les écritures");
      return snapshot(r.path);
    };
    const result = await run({
      get: read,
      getAll: (...refs: { path: string }[]) => Promise.all(refs.map(read)),
      set: (r: { path: string }, data: Data, options?: { merge?: boolean }) => {
        writes.push(() => docs.set(r.path, options?.merge ? { ...docs.get(r.path), ...data } : data));
      },
      update: (r: { path: string }, data: Data) => {
        if (!docs.has(r.path)) throw new Error(`document absent : ${r.path}`);
        writes.push(() => docs.set(r.path, { ...docs.get(r.path), ...data }));
      },
    });
    writes.forEach((write) => write());
    return result;
  };
  return { db: { doc: ref, collection, runTransaction } as unknown as Firestore, docs };
}

const ADMIN = "guy", COOK = "awa", OTHER = "lise", USER = "paul";
const NOTE = "recettes/yassa/notes/n1";
let db: Firestore;
let docs: Map<string, Data>;

beforeEach(() => {
  ({ db, docs } = fakeDb({
    "users/guy": { nom: "Guy", roles: { admin: true } },
    "users/awa": { nom: "Awa", roles: { ressource: ["senegal"] } },
    "users/lise": { nom: "Lise", roles: { ressource: ["quebec"] } },
    "users/paul": { nom: "Paul" },
    "ingredients/oignon": { nom: "Oignon", synonymes: [], substituts: [], allergenes: [] },
    "ingredients/arachide": { nom: "Arachide", synonymes: [], substituts: [], allergenes: ["arachides"] },
    "recettes/yassa": {
      titre: "Yassa", cuisineId: "senegal", statut: "validee", version: 3,
      ingredients: [{ ingredientId: "oignon", quantite: 5, unite: "unite" }], etapes: [{ texte: "Émince les oignons." }],
    },
    "recettes/mafe": {
      titre: "Mafé", cuisineId: "senegal", statut: "brouillon", version: 1, validee_par: null, validee_par_nom: null,
      ingredients: [{ ingredientId: "oignon", quantite: 1, unite: "unite" }], etapes: [{ texte: "Fais revenir." }],
    },
  }));
});

const reason = (run: Promise<unknown>) => run.then(() => null, reasonOf);
const save = (uid: string, texte = "Émince très finement les oignons.") => saveInterviewNote(db, uid, {
  recipeId: "yassa", rubrique: "cuisson", texte, question: "Quelle taille ?", etape: 0, versionRecette: 3,
});

describe("enregistrerNoteRecette : file d'approbation", () => {
  it("la note d'une cuisinière attend l'admin, dans la recette et dans la file, sous le même id", async () => {
    const result = await save(COOK);
    expect(result).toEqual({ noteId: result.noteId, versionRecette: 3, statut: "en_attente" });
    expect(docs.get(`recettes/yassa/notes/${result.noteId}`)).toMatchObject({ statut: "en_attente", auteurId: COOK });
    expect(docs.get(`contributions/${result.noteId}`)).toEqual({
      type: "note", noteId: result.noteId, recetteId: "yassa", recetteTitre: "Yassa", cuisineId: "senegal", rubrique: "cuisson",
      question: "Quelle taille ?", texte: "Émince très finement les oignons.", etape: 0, versionRecette: 3,
      auteurId: COOK, auteurNom: "Awa", statut: "en_attente", creeLe: expect.anything(),
    });
  });
  it("la note de l'admin est approuvée d'emblée, sans passer par la file", async () => {
    const result = await save(ADMIN);
    expect(result.statut).toBe("approuvee");
    expect(docs.get(`recettes/yassa/notes/${result.noteId}`)).toMatchObject({ statut: "approuvee" });
    expect([...docs.keys()].filter((p) => p.startsWith("contributions/"))).toEqual([]);
  });
});

describe("loadNotes : seules les notes approuvées atteignent l'IA", () => {
  it("écarte en_attente et refusee, garde approuvee et les anciennes notes sans statut", async () => {
    const statuses = { attente: "en_attente", refus: "refusee", ok: "approuvee", nul: null, ancienne: undefined, inconnu: "autre" };
    for (const [id, statut] of Object.entries(statuses)) {
      docs.set(`recettes/yassa/notes/${id}`, { texte: id, etape: null, versionRecette: 3, ...(statut === undefined ? {} : { statut }) });
    }
    expect((await loadNotes(db, "yassa", 3)).map((n) => n.id).sort()).toEqual(["ancienne", "nul", "ok"]);
  });
  it("la note d'une cuisinière n'entre dans la base de l'IA qu'après l'approbation", async () => {
    const { noteId } = await save(COOK);
    expect(await loadNotes(db, "yassa", 3)).toEqual([]);
    await reviewContribution(db, ADMIN, { contributionId: noteId, decision: "approuver" });
    expect((await loadNotes(db, "yassa", 3)).map((n) => n.id)).toEqual([noteId]);
  });
});

describe("longues réponses dictées", () => {
  const interview = (reponse: string, ai = new FakeProvider(), historique: object[] = []) => runCookInterview(
    { db, ai: () => ai }, COOK, { recipeId: "yassa", rubrique: "cuisson", questionCourante: "Comment ?", reponse, historique });

  it("10 000 caractères arrivent entiers au modèle, et l'historique garde 1200 caractères par réponse", async () => {
    const ai = new FakeProvider();
    const reponse = "a".repeat(10_000);
    await interview(reponse, ai, [{ question: "Avant ?", reponse: "b".repeat(5000) }]);
    const sent = JSON.parse(ai.requests[0]!.content!) as { reponse: string; historique: { reponse: string }[] };
    expect(sent.reponse).toBe(reponse);
    expect(sent.historique[0]!.reponse).toHaveLength(1200);
  });
  it("16 000 caractères passent, pas 16 001", async () => {
    await expect(interview("a".repeat(16_000))).resolves.toBeTruthy();
    expect(await reason(interview("a".repeat(16_001)))).toBe("entree_invalide");
  });
  it("structurerRecette accepte 15 000 caractères, pas 15 001", async () => {
    const structure = (length: number) => structureRecipe({ db, ai: () => new FakeProvider() }, COOK, { cuisineId: "senegal", texte: "a".repeat(length) });
    await expect(structure(15_000)).resolves.toBeTruthy();
    expect(await reason(structure(15_001))).toBe("entree_invalide");
  });
});

describe("soumettreRecette", () => {
  it("met la recette dans la file, sous un id stable, sans la publier", async () => {
    expect(await submitRecipeForReview(db, COOK, { recipeId: "mafe" })).toEqual({ contributionId: "recette_mafe", statut: "en_attente" });
    expect(docs.get("contributions/recette_mafe")).toEqual({
      type: "recette", recetteId: "mafe", recetteTitre: "Mafé", cuisineId: "senegal", auteurId: COOK, auteurNom: "Awa",
      statut: "en_attente", creeLe: expect.anything(),
    });
    expect(docs.get("recettes/mafe")).toMatchObject({ statut: "brouillon" });
  });
  it("après un refus, la cuisinière peut soumettre de nouveau", async () => {
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    await reviewContribution(db, ADMIN, { contributionId: "recette_mafe", decision: "refuser" });
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    expect(docs.get("contributions/recette_mafe")).toMatchObject({ statut: "en_attente" });
    expect(docs.get("contributions/recette_mafe")).not.toHaveProperty("traiteePar");
  });
  it("refuse une autre cuisine, un simple utilisateur, une recette absente et un id invalide", async () => {
    expect(await reason(submitRecipeForReview(db, OTHER, { recipeId: "mafe" }))).toBe("role_requis");
    expect(await reason(submitRecipeForReview(db, USER, { recipeId: "mafe" }))).toBe("role_requis");
    expect(await reason(submitRecipeForReview(db, COOK, { recipeId: "absente" }))).toBe("introuvable");
    expect(await reason(submitRecipeForReview(db, COOK, { recipeId: "a/b" }))).toBe("entree_invalide");
    await expect(submitRecipeForReview(db, ADMIN, { recipeId: "mafe" })).resolves.toMatchObject({ statut: "en_attente" });
  });
});

describe("traiterContribution", () => {
  const review = (data: object, uid = ADMIN) => reviewContribution(db, uid, { contributionId: "n1", decision: "approuver", ...data });
  beforeEach(() => {
    docs.set(NOTE, { texte: "Émince finement.", etape: 0, versionRecette: 3, statut: "en_attente", auteurId: COOK });
    docs.set("contributions/n1", { type: "note", noteId: "n1", recetteId: "yassa", texte: "Émince finement.", statut: "en_attente", auteurId: COOK, auteurNom: "Awa" });
  });

  it("réservé à l'admin : une cuisinière n'approuve pas sa propre note", async () => {
    for (const uid of [COOK, OTHER, USER]) expect(await reason(review({}, uid))).toBe("role_requis");
    expect(docs.get(NOTE)).toMatchObject({ statut: "en_attente" });
  });
  it("refuse une décision inconnue et une contribution absente", async () => {
    expect(await reason(review({ decision: "peut-etre" }))).toBe("entree_invalide");
    expect(await reason(review({ contributionId: "absente" }))).toBe("introuvable");
  });
  it("approuve la note telle quelle", async () => {
    expect(await review({})).toEqual({ contributionId: "n1", statut: "approuvee" });
    expect(docs.get(NOTE)).toMatchObject({ statut: "approuvee", texte: "Émince finement.", approuveePar: ADMIN, approuveeLe: expect.anything() });
    expect(docs.get("contributions/n1")).toMatchObject({ statut: "approuvee", texte: "Émince finement.", traiteePar: ADMIN, traiteeLe: expect.anything() });
  });
  it("approuve la note avec le texte corrigé par l'admin", async () => {
    await review({ texte: "  Émince en lamelles de 3 mm.  " });
    expect(docs.get(NOTE)).toMatchObject({ texte: "Émince en lamelles de 3 mm." });
    expect(docs.get("contributions/n1")).toMatchObject({ texte: "Émince en lamelles de 3 mm." });
  });
  it("refuse un texte corrigé trop court, trop long, ou qui ajoute un allergène absent de la fiche", async () => {
    for (const texte of ["abc", "", 12, "a".repeat(601), "Ajoute une arachide."]) expect(await reason(review({ texte }))).toBe("entree_invalide");
    expect(docs.get(NOTE)).toMatchObject({ statut: "en_attente", texte: "Émince finement." });
  });
  it("revérifie les allergènes du texte d'origine : la fiche a pu changer depuis", async () => {
    docs.set("contributions/n1", { ...docs.get("contributions/n1"), texte: "Ajoute une arachide." });
    expect(await reason(review({}))).toBe("entree_invalide");
  });
  it("refuser marque la note et la contribution", async () => {
    expect(await review({ decision: "refuser" })).toEqual({ contributionId: "n1", statut: "refusee" });
    expect(docs.get(NOTE)).toMatchObject({ statut: "refusee" });
    expect(docs.get("contributions/n1")).toMatchObject({ statut: "refusee", traiteePar: ADMIN });
  });
  it("le commentaire d'un refus reste sur la contribution, jamais sur la note que l'IA pourrait lire", async () => {
    await review({ decision: "refuser", commentaire: "  Précise le feu, s’il te plaît.  " });
    expect(docs.get("contributions/n1")).toMatchObject({ statut: "refusee", commentaire: "Précise le feu, s’il te plaît." });
    expect(docs.get(NOTE)).not.toHaveProperty("commentaire");
  });
  it("commentaire facultatif, borné, et ignoré quand on approuve", async () => {
    for (const commentaire of ["a".repeat(401), 12, "   "]) expect(await reason(review({ decision: "refuser", commentaire }))).toBe("entree_invalide");
    expect(docs.get("contributions/n1")).toMatchObject({ statut: "en_attente" });
    await review({ commentaire: "Bravo" });
    expect(docs.get("contributions/n1")).not.toHaveProperty("commentaire");
  });
  it("une recette refusée puis renvoyée repart sans l'ancien commentaire", async () => {
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    await reviewContribution(db, ADMIN, { contributionId: "recette_mafe", decision: "refuser", commentaire: "Il manque le riz." });
    expect(docs.get("contributions/recette_mafe")).toMatchObject({ commentaire: "Il manque le riz." });
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    expect(docs.get("contributions/recette_mafe")).not.toHaveProperty("commentaire");
  });
  it("une note disparue ne s'approuve pas, mais se refuse pour vider la file", async () => {
    docs.delete(NOTE);
    expect(await reason(review({}))).toBe("introuvable");
    await expect(review({ decision: "refuser" })).resolves.toMatchObject({ statut: "refusee" });
    expect(docs.has(NOTE)).toBe(false);
  });
  it("ne se traite qu'une fois", async () => {
    await review({});
    expect(await reason(review({ decision: "refuser" }))).toBe("deja_traitee");
    expect(docs.get(NOTE)).toMatchObject({ statut: "approuvee" });
  });

  const reviewRecipe = (decision: string) => reviewContribution(db, ADMIN, { contributionId: "recette_mafe", decision });
  it("approuver une recette la publie, signée par l'admin, à la version suivante", async () => {
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    await reviewRecipe("approuver");
    expect(docs.get("recettes/mafe")).toMatchObject({
      statut: "validee", validee_par: ADMIN, validee_par_nom: "Guy", validee_le: expect.anything(), modifieeLe: expect.anything(), version: 2,
    });
    expect(docs.get("contributions/recette_mafe")).toMatchObject({ statut: "approuvee", traiteePar: ADMIN });
  });
  it("une recette déjà publiée garde sa version : ses notes restent valables", async () => {
    await submitRecipeForReview(db, COOK, { recipeId: "yassa" });
    await reviewContribution(db, ADMIN, { contributionId: "recette_yassa", decision: "approuver" });
    expect(docs.get("recettes/yassa")).toMatchObject({ statut: "validee", validee_par: ADMIN, version: 3 });
  });
  it("ne publie jamais une fiche sans ingrédient ou sans étape", async () => {
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    docs.set("recettes/mafe", { ...docs.get("recettes/mafe"), etapes: [] });
    expect(await reason(reviewRecipe("approuver"))).toBe("entree_invalide");
    expect(docs.get("recettes/mafe")).toMatchObject({ statut: "brouillon" });
  });
  it("refuser une recette la laisse en brouillon", async () => {
    await submitRecipeForReview(db, COOK, { recipeId: "mafe" });
    const before = docs.get("recettes/mafe");
    await reviewRecipe("refuser");
    expect(docs.get("recettes/mafe")).toEqual(before);
    expect(docs.get("contributions/recette_mafe")).toMatchObject({ statut: "refusee" });
  });
});
