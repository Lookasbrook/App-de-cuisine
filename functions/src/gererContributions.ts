import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asId, asObject, asText, database, fail, readRoles, requireUid } from "./common.js";
import { declaredIngredientIds, findUndeclaredAllergenIngredient } from "./interviewerCuisiniere.js";
import { loadIngredients } from "./model.js";
import { parseSteps } from "./repondreQuestion.js";

export interface SubmitResult {
  contributionId: string;
  statut: "en_attente";
}

export interface ReviewResult {
  contributionId: string;
  statut: "approuvee" | "refusee";
}

/** Same limit as the field in the app (approvals_tab.dart). */
export const MAX_COMMENT = 400;

const displayName = (value: unknown): string | null =>
  typeof value === "string" && value.trim() ? value.trim().slice(0, 80) : null;

/** A cook asks the admin to publish her recipe. One entry per recipe: sending it again replaces the previous request. */
export async function submitRecipeForReview(db: Firestore, uid: string, data: unknown): Promise<SubmitResult> {
  const recipeId = asId(asObject(data).recipeId, "recipeId");
  const [roles, authorSnap, recipeSnap] = await Promise.all([
    readRoles(db, uid), db.doc(`users/${uid}`).get(), db.doc(`recettes/${recipeId}`).get(),
  ]);
  const recipe = recipeSnap.data();
  if (!recipe) throw fail("introuvable", "Cette recette n'existe plus.");
  const cuisineId = String(recipe.cuisineId ?? "");
  if (!roles.admin && !roles.ressource.includes(cuisineId)) {
    throw fail("role_requis", "Seule une cuisinière de cette cuisine peut soumettre cette recette.");
  }
  const contributionId = `recette_${recipeId}`;
  await db.doc(`contributions/${contributionId}`).set({
    type: "recette",
    recetteId: recipeId,
    recetteTitre: String(recipe.titre ?? ""),
    cuisineId,
    auteurId: uid,
    auteurNom: displayName(authorSnap.get("nom")),
    statut: "en_attente",
    creeLe: FieldValue.serverTimestamp(),
  });
  return { contributionId, statut: "en_attente" };
}

/** The admin's decision: the only way a cook's note reaches the AI, and what publishes a submitted recipe. */
export async function reviewContribution(db: Firestore, uid: string, data: unknown): Promise<ReviewResult> {
  if (!(await readRoles(db, uid)).admin) throw fail("role_requis", "Réservé à l'administrateur.");
  const input = asObject(data);
  const contributionId = asId(input.contributionId, "contributionId");
  if (input.decision !== "approuver" && input.decision !== "refuser") throw fail("entree_invalide", "Décision invalide.");
  const approve = input.decision === "approuver";
  const editedText = approve && input.texte != null ? asText(input.texte, "texte", 5, 600) : null;
  // Why it is refused, for the cook only: it stays on the contribution, which the AI never reads.
  const comment = !approve && input.commentaire != null && input.commentaire !== ""
    ? asText(input.commentaire, "commentaire", 1, MAX_COMMENT) : null;
  const refused = { statut: "refusee", ...(comment ? { commentaire: comment } : {}) };
  const [adminSnap, ingredientsMap] = await Promise.all([db.doc(`users/${uid}`).get(), loadIngredients(db)]);

  return db.runTransaction(async (transaction) => {
    const contributionRef = db.doc(`contributions/${contributionId}`);
    const contribution = await transaction.get(contributionRef);
    if (!contribution.exists) throw fail("introuvable", "Cette contribution n'existe plus.");
    if (contribution.get("statut") !== "en_attente") throw fail("deja_traitee", "Cette contribution est déjà traitée.");
    const type: unknown = contribution.get("type");
    if (type !== "note" && type !== "recette") throw fail("entree_invalide", "Contribution invalide.");

    const recipeRef = db.doc(`recettes/${String(contribution.get("recetteId"))}`);
    const handled = { traiteePar: uid, traiteeLe: FieldValue.serverTimestamp() };
    const result = (statut: ReviewResult["statut"]): ReviewResult => ({ contributionId, statut });

    if (type === "note") {
      const noteRef = db.doc(`${recipeRef.path}/notes/${String(contribution.get("noteId"))}`);
      const note = await transaction.get(noteRef);
      if (!approve) {
        // A note that is gone can still be refused, so that the queue empties.
        if (note.exists) transaction.update(noteRef, { statut: "refusee" });
        transaction.update(contributionRef, { ...refused, ...handled });
        return result("refusee");
      }
      if (!note.exists) throw fail("introuvable", "Cette note n'existe plus.");
      const recipe = (await transaction.get(recipeRef)).data();
      if (!recipe) throw fail("introuvable", "Cette recette n'existe plus.");
      // The original text is checked again too: the recipe may have lost an ingredient since the note was written.
      const texte = editedText ?? asText(contribution.get("texte"), "texte", 5, 600);
      if (findUndeclaredAllergenIngredient(texte, declaredIngredientIds(recipe.ingredients), ingredientsMap)) {
        throw fail("entree_invalide", "Cette note mentionne un ingrédient allergène absent de la fiche : ajoute-le dans la recette.");
      }
      transaction.update(noteRef, { statut: "approuvee", texte, approuveePar: uid, approuveeLe: FieldValue.serverTimestamp() });
      transaction.update(contributionRef, { statut: "approuvee", texte, ...handled });
      return result("approuvee");
    }

    if (!approve) {
      // The recipe stays a draft: the cook can correct it and send it again.
      transaction.update(contributionRef, { ...refused, ...handled });
      return result("refusee");
    }
    const recipe = (await transaction.get(recipeRef)).data();
    if (!recipe) throw fail("introuvable", "Cette recette n'existe plus.");
    // Same minimum as the security rules (F6), which do not apply to the server.
    if (declaredIngredientIds(recipe.ingredients).size === 0 || parseSteps(recipe.etapes).length === 0) {
      throw fail("entree_invalide", "Cette fiche est incomplète : il faut au moins un ingrédient et une étape.");
    }
    const version = typeof recipe.version === "number" ? recipe.version : 1;
    transaction.update(recipeRef, {
      statut: "validee",
      validee_par: uid,
      validee_par_nom: displayName(adminSnap.get("nom")) ?? displayName(contribution.get("auteurNom")),
      validee_le: FieldValue.serverTimestamp(),
      modifieeLe: FieldValue.serverTimestamp(),
      // Every write moves the version, so that an editor left open cannot overwrite the publication. A recipe already
      // published does not change here: moving its version would discard its notes.
      version: recipe.statut === "validee" ? version : version + 1,
    });
    transaction.update(contributionRef, { statut: "approuvee", ...handled });
    return result("approuvee");
  });
}

export const soumettreRecette = onCall(
  { ...CALLABLE, timeoutSeconds: 30, maxInstances: 10 },
  (request) => submitRecipeForReview(database(), requireUid(request), request.data),
);

export const traiterContribution = onCall(
  { ...CALLABLE, timeoutSeconds: 30, maxInstances: 10 },
  (request) => reviewContribution(database(), requireUid(request), request.data),
);
