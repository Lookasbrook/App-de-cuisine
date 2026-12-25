import { getAuth } from "firebase-admin/auth";
import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, database, defaultApp, requireUid } from "./common.js";
import { photoBucket, type Bucket } from "./photos.js";

export interface DeleteAccountDeps {
  db: Firestore;
  bucket: () => Bucket;
  deleteLogin: (uid: string) => Promise<void>;
}

/**
 * Deletes everything that belongs to one person, their recipe ratings included, then their login (Apple 5.1.1(v), Loi 25).
 * Kept: recipes they checked, which belong to their cuisine (the signature they chose stays, the uid goes),
 * and the reports they sent, without their uid, so that cooks can still fix the recipe.
 * Admin journal lines about them or by them stay, without their name or uid.
 * Quota counters are left to their 2-day TTL (`expireLe`): erasing today's would let a still-valid token
 * call the AI again with a fresh quota. They hold a count and nothing else.
 * Data goes before the login, so that a failure leaves an account the person can delete again.
 */
export async function deleteAccount(deps: DeleteAccountDeps, uid: string): Promise<{ supprime: true }> {
  const { db } = deps;
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(`candidatures/${uid}`).delete();

  const reports = await db.collection("signalements").where("auteurId", "==", uid).get();
  const cuisines = await db.collection("cuisines").where("ressourcesIds", "array-contains", uid).get();
  const recipes = await db.collection("recettes").where("validee_par", "==", uid).get();
  // Notes a cook wrote for the agent stay with the recipe, signed with the name they chose; the uid goes.
  const notes = await db.collectionGroup("notes").where("auteurId", "==", uid).get();
  const ratings = await db.collection("questionsAgent").where("noteePar", "==", uid).get();
  const approvedNotes = await db.collectionGroup("notes").where("approuveePar", "==", uid).get();
  const sent = await db.collection("contributions").where("auteurId", "==", uid).get();
  const reviewed = await db.collection("contributions").where("traiteePar", "==", uid).get();
  // A star rating is stored under the person's own uid: one known path per recipe, so no index is needed.
  const allRecipes = await db.collection("recettes").listDocuments();
  // The admin journal keeps what was decided, not who it was about.
  const aboutThem = await db.collection("journalAdmin").where("personneId", "==", uid).get();
  // Lines written before `personneId` existed name the applicant by `cible` (the application id is their uid).
  const byTarget = await db.collection("journalAdmin").where("cible", "==", uid).get();
  const byThem = await db.collection("journalAdmin").where("auteurId", "==", uid).get();
  const writer = db.bulkWriter();
  for (const recipe of allRecipes) void writer.delete(recipe.collection("avis").doc(uid));
  for (const doc of reports.docs) void writer.update(doc.ref, { auteurId: FieldValue.delete() });
  for (const doc of cuisines.docs) {
    // Their last cook gone, a cuisine is hidden: a visible cuisine always has one (admin.ts).
    const alone = (doc.get("ressourcesIds") as string[]).every((id) => id === uid);
    void writer.update(doc.ref, { ressourcesIds: FieldValue.arrayRemove(uid), ...(alone ? { actif: false } : {}) });
    if (alone && doc.get("actif") === true) {
      void writer.create(db.collection("journalAdmin").doc(), {
        action: "masquer_cuisine", cible: doc.id, details: { nom: doc.get("nom") ?? doc.id, raison: "derniere_cuisiniere_partie" },
        auteurId: null, auteurNom: "Automatique", creeLe: FieldValue.serverTimestamp(),
      });
    }
  }
  for (const doc of recipes.docs) void writer.update(doc.ref, { validee_par: null });
  for (const doc of notes.docs) void writer.update(doc.ref, { auteurId: null });
  for (const doc of ratings.docs) void writer.update(doc.ref, { noteePar: null });
  for (const doc of approvedNotes.docs) void writer.update(doc.ref, { approuveePar: null });
  for (const doc of sent.docs) void writer.update(doc.ref, { auteurId: null });
  for (const doc of reviewed.docs) void writer.update(doc.ref, { traiteePar: null });
  const lines = new Map([...aboutThem.docs, ...byTarget.docs].map((d) => [d.id, d]));
  for (const doc of lines.values()) {
    void writer.update(doc.ref, {
      personneId: FieldValue.delete(), "details.nom": "Compte supprimé", ...(doc.get("cible") === uid ? { cible: "" } : {}),
    });
  }
  for (const doc of byThem.docs) void writer.update(doc.ref, { auteurId: null, auteurNom: "Admin" });
  await writer.close();

  await deps.bucket().deleteFiles({ prefix: `photos/${uid}/` });
  await deps.deleteLogin(uid);
  console.info("compte_supprime", { signalements: reports.size, cuisines: cuisines.size });
  return { supprime: true };
}

/** A second try, after an answer lost on the way, finds the login already gone: that is a success. */
export async function deleteLogin(uid: string): Promise<void> {
  try {
    await getAuth(defaultApp()).deleteUser(uid);
  } catch (error) {
    if ((error as { code?: string }).code !== "auth/user-not-found") throw error;
  }
}

export const supprimerCompte = onCall({ ...CALLABLE, maxInstances: 5 }, (request) =>
  deleteAccount(
    { db: database(), bucket: photoBucket, deleteLogin },
    requireUid(request),
  ));
