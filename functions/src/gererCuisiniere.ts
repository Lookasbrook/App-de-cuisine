import { getAuth, type Auth } from "firebase-admin/auth";
import { FieldValue, type Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asId, asObject, asText, database, defaultApp, fail, readRoles, requireUid } from "./common.js";
import { strings } from "./model.js";

/** Room for « Tous les pays d'Afrique » (54 countries) and a few more, well under Firestore's limits for one transaction. */
export const MAX_CUISINES = 80;

export interface CookAccount {
  uid: string;
  nom: string;
  email: string;
  cuisines: string[];
}

export interface ManageCookDeps {
  db: Firestore;
  auth: Pick<Auth, "getUser" | "getUserByEmail" | "getUsers">;
  requireVerifiedEmail?: boolean;
}

/** Lists every user currently holding at least one `ressource` cuisine, starting from `cuisines.ressourcesIds`. */
export async function listCooks(deps: ManageCookDeps, adminUid: string): Promise<{ cuisinieres: CookAccount[] }> {
  if (!(await readRoles(deps.db, adminUid)).admin) throw fail("role_requis", "Réservé à l'administrateur.");
  const cuisinesSnap = await deps.db.collection("cuisines").get();
  const byUid = new Map<string, Set<string>>();
  for (const doc of cuisinesSnap.docs) {
    for (const uid of strings(doc.get("ressourcesIds"))) {
      let set = byUid.get(uid);
      if (!set) {
        set = new Set();
        byUid.set(uid, set);
      }
      set.add(doc.id);
    }
  }
  const uids = [...byUid.keys()];
  const names = new Map<string, string>();
  for (let i = 0; i < uids.length; i += 100) {
    const refs = uids.slice(i, i + 100).map((uid) => deps.db.doc(`users/${uid}`));
    const snaps = await deps.db.getAll(...refs);
    for (const snap of snaps) {
      if (snap.exists) names.set(snap.id, String(snap.get("nom") ?? ""));
    }
  }
  const emails = new Map<string, string>();
  for (let i = 0; i < uids.length; i += 100) {
    const batch = uids.slice(i, i + 100).map((uid) => ({ uid }));
    const res = await deps.auth.getUsers(batch);
    for (const user of res.users) {
      if (user.email) emails.set(user.uid, user.email);
    }
  }
  const cuisinieres: CookAccount[] = uids
    .map((uid) => ({
      uid,
      nom: names.get(uid) ?? "",
      email: emails.get(uid) ?? "",
      cuisines: [...byUid.get(uid)!].sort(),
    }))
    .sort((a, b) => (a.nom || a.email || a.uid).localeCompare(b.nom || b.email || b.uid, "fr"));
  return { cuisinieres };
}

/**
 * Grants, updates, or revokes the `ressource` (cook) role for a user.
 * - Looks up by verified email (adds cuisines by default so existing ones are not silently revoked) or uid (replaces).
 * - Atomically updates `users/{uid}.roles.ressource` (never touching `roles.admin`) and `cuisines/{id}.ressourcesIds`.
 */
export async function setCookCuisines(deps: ManageCookDeps, adminUid: string, data: unknown): Promise<CookAccount> {
  if (!(await readRoles(deps.db, adminUid)).admin) throw fail("role_requis", "Réservé à l'administrateur.");
  const input = asObject(data);
  const rawCuisines = Array.isArray(input.cuisines) ? input.cuisines : null;
  if (rawCuisines === null || rawCuisines.length > MAX_CUISINES) {
    throw fail("entree_invalide", "Liste de cuisines invalide.");
  }
  const requestedCuisines = [...new Set(rawCuisines.map((c) => asId(c, "cuisineId")))];

  let targetUid: string;
  let targetEmail = "";
  const byUid = typeof input.uid === "string" && input.uid.trim().length > 0;
  const mergeExisting = input.mode === "add" || (!byUid && input.mode !== "replace");
  if (byUid) {
    targetUid = asId(input.uid, "uid");
    try {
      const record = await deps.auth.getUser(targetUid);
      targetEmail = record.email ?? "";
    } catch (error) {
      const code = (error as { code?: string })?.code;
      // Allow revoking orphaned roles when the Auth user was already deleted.
      if (code === "auth/user-not-found" && requestedCuisines.length === 0) {
        targetEmail = "";
      } else if (code === "auth/user-not-found") {
        throw fail("introuvable", "Compte introuvable.");
      } else {
        throw error;
      }
    }
  } else {
    const email = asText(input.email, "email", 3, 200).toLowerCase();
    try {
      const record = await deps.auth.getUserByEmail(email);
      if (deps.requireVerifiedEmail !== false && !record.emailVerified) {
        throw fail("entree_invalide", "Ce compte n'a pas encore vérifié son courriel.");
      }
      targetUid = record.uid;
      targetEmail = record.email ?? email;
    } catch (error) {
      if ((error as { details?: { raison?: string } })?.details?.raison) throw error;
      if ((error as { code?: string })?.code === "auth/user-not-found") {
        throw fail("introuvable", "Aucun compte trouvé avec ce courriel.");
      }
      throw error;
    }
  }

  let nom = "";
  let finalCuisines: string[] = [];
  await deps.db.runTransaction(async (transaction) => {
    const userRef = deps.db.doc(`users/${targetUid}`);
    const userSnap = await transaction.get(userRef);
    nom = String(userSnap.get("nom") ?? "");
    const current = strings((userSnap.get("roles") as { ressource?: unknown } | undefined)?.ressource);
    const affectedIds = [...new Set([...current, ...requestedCuisines])];
    const cuisineRefs = affectedIds.map((id) => deps.db.doc(`cuisines/${id}`));
    const cuisineSnaps = affectedIds.length > 0 ? await transaction.getAll(...cuisineRefs) : [];
    const byId = new Map(cuisineSnaps.map((snap) => [snap.id, snap]));

    for (const id of requestedCuisines) {
      if (!byId.get(id)?.exists) throw fail("introuvable", "Cuisine introuvable.");
    }

    const activeCurrent = current.filter((id) => byId.get(id)?.exists);
    finalCuisines = mergeExisting ? [...new Set([...activeCurrent, ...requestedCuisines])] : requestedCuisines;

    const removed = current.filter((id) => !finalCuisines.includes(id));

    // Apply arrayUnion to all final cuisines to self-heal any one-sided role drift.
    for (const id of finalCuisines) {
      transaction.set(
        deps.db.doc(`cuisines/${id}`),
        { ressourcesIds: FieldValue.arrayUnion(targetUid) },
        { merge: true },
      );
    }
    for (const id of removed) {
      if (byId.get(id)?.exists) {
        transaction.set(
          deps.db.doc(`cuisines/${id}`),
          { ressourcesIds: FieldValue.arrayRemove(targetUid) },
          { merge: true },
        );
      }
    }

    transaction.set(userRef, { roles: { ressource: finalCuisines } }, { merge: true });
  });

  return { uid: targetUid, nom, email: targetEmail, cuisines: finalCuisines };
}

function defaultDeps(): ManageCookDeps {
  return {
    db: database(),
    auth: getAuth(defaultApp()),
    requireVerifiedEmail: process.env.FUNCTIONS_EMULATOR !== "true",
  };
}

export const listerCuisinieres = onCall({ ...CALLABLE, maxInstances: 5 }, (request) =>
  listCooks(defaultDeps(), requireUid(request)),
);

export const gererRoleCuisiniere = onCall({ ...CALLABLE, maxInstances: 5 }, (request) =>
  setCookCuisines(defaultDeps(), requireUid(request), request.data),
);
