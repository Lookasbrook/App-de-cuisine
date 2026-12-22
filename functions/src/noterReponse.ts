import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asId, asObject, asText, database, fail, readRoles, requireUid } from "./common.js";

const VERDICTS = ["juste", "a_corriger"] as const;
type Verdict = (typeof VERDICTS)[number];

export interface RatingResult {
  statut: Verdict;
  /** The note the agent will use from now on, when the answer was corrected. */
  noteId: string | null;
  testId: string;
}

/**
 * A cook rates one answer of the agent. This is how the agent improves without anyone retraining it:
 * - "a_corriger": the correction becomes a validated note on the recipe, sent with every later question;
 * - both verdicts add a case to `testsAgent`, the list every new prompt or model must pass (npm run tests-agent).
 */
export async function rateAnswer(db: Firestore, uid: string, data: unknown): Promise<RatingResult> {
  const input = asObject(data);
  const questionId = asId(input.questionId, "questionId");
  const verdict = input.verdict;
  if (verdict !== "juste" && verdict !== "a_corriger") throw fail("entree_invalide", "Verdict inconnu.");
  const correction = verdict === "a_corriger" ? asText(input.correction, "correction", 5, 600) : null;
  const roles = await readRoles(db, uid);
  const author = (await db.doc(`users/${uid}`).get()).get("nom");

  return db.runTransaction(async (transaction) => {
    const questionRef = db.doc(`questionsAgent/${questionId}`);
    const question = await transaction.get(questionRef);
    if (!question.exists) throw fail("introuvable", "Cette question n'existe plus.");
    const cuisineId = String(question.get("cuisineId"));
    if (!roles.admin && !roles.ressource.includes(cuisineId)) {
      throw fail("role_requis", "Seule une personne ressource de cette cuisine peut noter cette réponse.");
    }
    if (question.get("statut") !== "a_noter") throw fail("deja_traitee", "Cette réponse a déjà été notée.");
    const recipeId = String(question.get("recetteId"));
    const recipeVersion = (await transaction.get(db.doc(`recettes/${recipeId}`))).get("version") ?? null;
    const step = (question.get("etapeCitee") ?? question.get("etapeCourante") ?? null) as number | null;

    let noteId: string | null = null;
    if (correction) {
      const noteRef = db.collection(`recettes/${recipeId}/notes`).doc();
      noteId = noteRef.id;
      transaction.set(noteRef, {
        texte: correction, etape: step, question: question.get("question"), cuisineId,
        auteurId: uid, auteurNom: typeof author === "string" ? author.slice(0, 80) : null,
        questionId, versionRecette: recipeVersion, creeLe: FieldValue.serverTimestamp(),
      });
    }
    const testRef = db.collection("testsAgent").doc();
    transaction.set(testRef, {
      recetteId: recipeId, cuisineId, question: question.get("question"), etape: question.get("etapeCourante") ?? null,
      langue: question.get("langue") ?? "fr",
      // A right answer is kept as the reference; a wrong one is replaced by the cook's words.
      attendu: correction ?? question.get("reponse"), reponseRefusee: correction ? question.get("reponse") : null,
      origine: verdict, questionId, creeLe: FieldValue.serverTimestamp(),
    });
    transaction.update(questionRef, {
      // The question keeps its expiry date: the test already holds what is worth keeping.
      statut: verdict, correction, noteePar: uid, noteeLe: FieldValue.serverTimestamp(),
    });
    return { statut: verdict as Verdict, noteId, testId: testRef.id };
  });
}

export const noterReponse = onCall(
  { region: REGION, timeoutSeconds: 30, maxInstances: 10 },
  (request) => rateAnswer(database(), requireUid(request), request.data),
);
