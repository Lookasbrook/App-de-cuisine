import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asId, asObject, asText, database, fail, requireUid } from "./common.js";
import { requireAdmin, writeJournal } from "./admin.js";
import { normalize } from "./assistantCuisine.js";

export interface ApplicationResult {
  statut: "acceptee" | "refusee";
  cuisineId: string | null;
}

export async function processApplication(db: Firestore, uid: string, data: unknown): Promise<ApplicationResult> {
  const nom = await requireAdmin(db, uid);
  const input = asObject(data);
  const applicationRef = db.doc(`candidatures/${asId(input.candidatureId, "candidatureId")}`);
  if (input.decision !== "accepter" && input.decision !== "refuser") throw fail("entree_invalide", "Décision invalide.");
  const accept = input.decision === "accepter";
  const created = accept && input.nouvelleCuisine != null ? asObject(input.nouvelleCuisine) : null;
  const newCuisine = created && {
    nom: asText(created.nom, "nom", 1, 80), pays: asText(created.pays, "pays", 1, 80), drapeau: asText(created.drapeau, "drapeau", 1, 16),
  };
  const cuisineId = !accept ? null : newCuisine
    ? asId(normalize(newCuisine.nom).replaceAll(" ", "_"), "nom")
    : asId(input.cuisineId, "cuisineId");

  return db.runTransaction(async (transaction) => {
    const application = await transaction.get(applicationRef);
    if (!application.exists) throw fail("introuvable", "Candidature introuvable.");
    if (application.get("statut") !== "nouvelle") throw fail("deja_traitee", "Cette candidature est déjà traitée.");
    if (cuisineId === null) {
      transaction.update(applicationRef, { statut: "refusee" });
      writeJournal(db, transaction, uid, nom, { action: "refuser_candidature", cible: application.id, details: { nom: application.get("nom") ?? "" }, personneId: application.id });
      return { statut: "refusee", cuisineId };
    }
    const cuisineRef = db.doc(`cuisines/${cuisineId}`);
    const existing = await transaction.get(cuisineRef);
    const exists = existing.exists;
    if (newCuisine && exists) throw fail("entree_invalide", "Cette cuisine existe déjà : choisis-la dans la liste.");
    if (!newCuisine && !exists) throw fail("introuvable", "Cuisine introuvable.");
    // The document id is the applicant's uid, guaranteed by the security rules.
    // A cuisine waiting for its first cook opens now; one the admin hid while it had cooks stays hidden.
    const before = existing.get("ressourcesIds") as unknown;
    const show = newCuisine !== null || !Array.isArray(before) || before.length === 0;
    const members = { ressourcesIds: FieldValue.arrayUnion(application.id), ...(show ? { actif: true } : {}) };
    transaction.set(cuisineRef, { ...(newCuisine ?? {}), ...members }, { merge: true });
    transaction.set(db.doc(`users/${application.id}`), { roles: { ressource: FieldValue.arrayUnion(cuisineId) } }, { merge: true });
    transaction.update(applicationRef, { statut: "acceptee", cuisineId });
    writeJournal(db, transaction, uid, nom, {
      action: "accepter_candidature", cible: application.id, details: { nom: application.get("nom") ?? "", cuisineId, nouvelle: newCuisine !== null, affichee: show },
      personneId: application.id,
    });
    return { statut: "acceptee", cuisineId };
  });
}

export const traiterCandidature = onCall({ ...CALLABLE }, (request) => {
  const uid = requireUid(request);
  return processApplication(database(), uid, request.data);
});
