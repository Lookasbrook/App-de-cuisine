import { beforeEach, describe, expect, it } from "vitest";
import { seedDatabase } from "../../src/seed.js";
import { adminDb, clearFirestore } from "./setup.js";

describe("chargement des données de départ", () => {
  beforeEach(clearFirestore);

  it("émulateur : 166 ingrédients, 12 cuisines actives, 42 recettes validées", async () => {
    const db = adminDb();
    await seedDatabase(db, true);
    expect((await db.collection("ingredients").count().get()).data().count).toBe(166);
    expect((await db.collection("cuisines").where("actif", "==", true).get()).size).toBe(12);
    expect((await db.collection("recettes").where("statut", "==", "validee").get()).size).toBe(42);
  });

  it("vrai projet : tout en brouillon, aucune cuisine active, rien n'est écrasé", async () => {
    const db = adminDb();
    await seedDatabase(db, false);
    expect((await db.collection("recettes").where("statut", "==", "validee").get()).size).toBe(0);
    expect((await db.collection("cuisines").where("actif", "==", true).get()).size).toBe(0);
    await db.doc("recettes/crepes").update({ titre: "Corrigé par la cuisinière", statut: "validee" });
    await seedDatabase(db, false);
    expect((await db.doc("recettes/crepes").get()).data()).toMatchObject({ titre: "Corrigé par la cuisinière", statut: "validee" });
  });
});
