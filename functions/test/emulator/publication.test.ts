import { collection, doc, onSnapshot, query, serverTimestamp, updateDoc, where } from "firebase/firestore";
import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { closeSessions, session } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const db = adminDb();
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

describe("publication, avec le SDK client et les vraies règles", () => {
  it("tâche 4 : une recette validée arrive chez l'utilisateur en moins d'une minute", async () => {
    await db.doc("recettes/crepes").update({ statut: "brouillon", validee_par: null, validee_par_nom: null });
    const user = await session("utilisateur@demo.test");
    const cook = await session("quebec@demo.test");
    let stop = () => {};
    const seen = new Promise<number>((resolve, reject) => {
      stop = onSnapshot(query(collection(user.store, "recettes"), where("statut", "==", "validee")), (snapshot) => {
        if (snapshot.docs.some((d) => d.id === "crepes")) resolve(Date.now());
        else if (!snapshot.metadata.fromCache) {
          void updateDoc(doc(cook.store, "recettes/crepes"), {
            statut: "validee", validee_par: "seed-ressource-quebec", validee_par_nom: "Ressource Québec démo", version: 2, modifieeLe: serverTimestamp(),
          }).catch(reject);
        }
      }, reject);
    });
    const start = Date.now();
    const delay = (await seen) - start;
    stop();
    console.info(`délai de publication : ${delay} ms`);
    expect(delay).toBeLessThan(60_000);
  });
});
