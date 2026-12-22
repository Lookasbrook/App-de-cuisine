import { deleteApp, initializeApp, type FirebaseApp } from "firebase/app";
import { connectAuthEmulator, getAuth, signInWithEmailAndPassword } from "firebase/auth";
import { connectFirestoreEmulator, getFirestore } from "firebase/firestore";
import { connectFunctionsEmulator, getFunctions, httpsCallable } from "firebase/functions";
import { REGION } from "../../src/common.js";
import { DEMO_PASSWORD } from "../../src/seed.js";
import { PROJECT } from "./setup.js";

const apps: FirebaseApp[] = [];

/** Asked from our own hub: a fixed port once sent these calls to another emulator running on the same computer. */
async function functionsPort(): Promise<number> {
  const running = (await (await fetch(`http://${process.env.FIREBASE_EMULATOR_HUB}/emulators`)).json()) as { functions: { port: number } };
  return running.functions.port;
}

/** A real client (rules apply), signed in with a demo account, or a visitor when `email` is null. */
export async function session(email: string | null) {
  const app = initializeApp({ projectId: PROJECT, apiKey: "demo" }, `app-${apps.length}`);
  apps.push(app);
  const auth = getAuth(app);
  connectAuthEmulator(auth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`, { disableWarnings: true });
  if (email) await signInWithEmailAndPassword(auth, email, DEMO_PASSWORD);
  const store = getFirestore(app);
  const [host, port] = process.env.FIRESTORE_EMULATOR_HOST!.split(":");
  connectFirestoreEmulator(store, host!, Number(port));
  const functions = getFunctions(app, REGION);
  connectFunctionsEmulator(functions, "127.0.0.1", await functionsPort());
  return { store, call: (name: string, data: unknown) => httpsCallable(functions, name)(data).then((r) => r.data) };
}

export const closeSessions = () => Promise.all(apps.splice(0).map((a) => deleteApp(a)));
