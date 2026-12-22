import { getAuth } from "firebase-admin/auth";
import { FieldPath, FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, database, requireUid } from "./common.js";
import { photoBucket, type Bucket } from "./photos.js";

export interface DeleteAccountDeps {
  db: Firestore;
  bucket: () => Bucket;
  deleteLogin: (uid: string) => Promise<void>;
}

/**
 * Deletes everything that belongs to one person, then their login (Apple 5.1.1(v), Loi 25).
 * Kept: recipes they checked, which belong to their cuisine (the signature they chose stays, the uid goes),
 * and the reports they sent, without their uid, so that cooks can still fix the recipe.
 */
export async function deleteAccount(deps: DeleteAccountDeps, uid: string): Promise<{ supprime: true }> {
  const { db } = deps;
  await db.recursiveDelete(db.doc(`users/${uid}`));
  await db.doc(`candidatures/${uid}`).delete();

  const quotas = await db.collection("quotas")
    .where(FieldPath.documentId(), ">=", `${uid}_`).where(FieldPath.documentId(), "<", `${uid}_\uf8ff`).get();
  const reports = await db.collection("signalements").where("auteurId", "==", uid).get();
  const cuisines = await db.collection("cuisines").where("ressourcesIds", "array-contains", uid).get();
  const recipes = await db.collection("recettes").where("validee_par", "==", uid).get();
  const writer = db.bulkWriter();
  for (const doc of quotas.docs) void writer.delete(doc.ref);
  for (const doc of reports.docs) void writer.update(doc.ref, { auteurId: FieldValue.delete() });
  for (const doc of cuisines.docs) void writer.update(doc.ref, { ressourcesIds: FieldValue.arrayRemove(uid) });
  for (const doc of recipes.docs) void writer.update(doc.ref, { validee_par: null });
  await writer.close();

  await deps.bucket().deleteFiles({ prefix: `photos/${uid}/` });
  await deps.deleteLogin(uid);
  console.info("compte_supprime", { quotas: quotas.size, signalements: reports.size, cuisines: cuisines.size });
  return { supprime: true };
}

export const supprimerCompte = onCall({ region: REGION }, (request) =>
  deleteAccount(
    { db: database(), bucket: photoBucket, deleteLogin: (uid) => getAuth().deleteUser(uid) },
    requireUid(request),
  ));
