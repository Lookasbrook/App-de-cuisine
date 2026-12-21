import { getApps, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";

export const PROJECT = "demo-app-cuisine";
export const BUCKET = "demo-app-cuisine.appspot.com";

export function adminDb() {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error("Ces tests exigent l'émulateur : npm run test:emulator");
  if (getApps().length === 0) initializeApp({ projectId: PROJECT, storageBucket: BUCKET });
  return getFirestore();
}

export async function clearFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const response = await fetch(`http://${host}/emulator/v1/projects/${PROJECT}/databases/(default)/documents`, { method: "DELETE" });
  if (!response.ok) throw new Error(`Nettoyage impossible : ${response.status}`);
}
