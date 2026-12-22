import { getApps, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore, type Firestore } from "firebase-admin/firestore";
import { pathToFileURL } from "node:url";
import { seedAppliances, seedCuisines, seedIngredients, seedRecipes } from "./seedData.js";

/** Local demo accounts, created in the Auth emulator only. */
export const DEMO_PASSWORD = "demo-1234";
export const DEMO_USERS = [
  { uid: "demo-utilisateur", email: "utilisateur@demo.test", nom: "Utilisateur démo", roles: undefined },
  { uid: "seed-ressource-quebec", email: "quebec@demo.test", nom: "Ressource Québec démo", roles: { ressource: ["quebec"] } },
  { uid: "seed-ressource-senegal", email: "senegal@demo.test", nom: "Ressource Sénégal démo", roles: { ressource: ["senegal"] } },
  { uid: "demo-admin", email: "admin@demo.test", nom: "Admin démo", roles: { admin: true } },
];

const ALREADY_EXISTS = 6;

/**
 * On a real project, recipes are loaded as drafts and cuisines as inactive: no cook has validated them.
 * What people changed there (recipes, cuisines) is never overwritten.
 */
export async function seedDatabase(db: Firestore, demo: boolean): Promise<void> {
  const reference = db.batch();
  for (const { id, ...data } of seedIngredients()) reference.set(db.doc(`ingredients/${id}`), data);
  for (const { id, ...data } of seedAppliances()) reference.set(db.doc(`appareils/${id}`), data);
  await reference.commit();

  const write = async (path: string, data: object) => {
    if (demo) return void (await db.doc(path).set(data));
    await db.doc(path).create(data).catch((error: { code?: number }) => {
      if (error.code !== ALREADY_EXISTS) throw error;
    });
  };
  for (const { id, ...data } of seedCuisines()) {
    await write(`cuisines/${id}`, demo ? data : { ...data, actif: false, ressourcesIds: [] });
  }
  for (const { id, ...data } of seedRecipes()) {
    const status = demo ? {} : { statut: "brouillon", validee_par: null, validee_par_nom: null };
    await write(`recettes/${id}`, { ...data, ...status, modifieeLe: FieldValue.serverTimestamp() });
  }
}

export async function seedDemoUsers(db: Firestore): Promise<void> {
  if (!process.env.FIREBASE_AUTH_EMULATOR_HOST) throw new Error("Comptes de démonstration : émulateur seulement.");
  for (const { uid, email, nom, roles } of DEMO_USERS) {
    await getAuth().createUser({ uid, email, password: DEMO_PASSWORD }).catch((error: { code?: string }) => {
      if (error.code !== "auth/uid-already-exists") throw error;
    });
    await db.doc(`users/${uid}`).set({ nom, preferences: {}, ...(roles ? { roles } : {}) });
  }
}

/** `app-cuisine-dev-4c96`: development. Anything else, production included, is treated as real. */
export function isDevProject(projectId: string): boolean {
  return /-dev(-|$)/.test(projectId);
}

async function main(): Promise<void> {
  const demo = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
  const projectId = process.env.GCLOUD_PROJECT ?? (demo ? "demo-app-cuisine" : "");
  if (!demo && (!projectId || !process.argv.includes(`--confirmer=${projectId}`))) {
    throw new Error("Vrai projet : définis GCLOUD_PROJECT et ajoute --confirmer=<id du projet>.");
  }
  if (getApps().length === 0) initializeApp({ projectId });
  // A development project may show the demo recipes as validated, to test the journey; never production.
  const demoRecipes = demo || (process.argv.includes("--recettes-demo") && isDevProject(projectId));
  if (process.argv.includes("--recettes-demo") && !demoRecipes) throw new Error("--recettes-demo : projet de développement seulement.");
  const db = getFirestore();
  await seedDatabase(db, demoRecipes);
  if (demo) await seedDemoUsers(db);
  console.log(`Données de départ chargées dans ${projectId} (${demoRecipes ? "recettes de démo validées" : "recettes en brouillon"}).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  });
}
