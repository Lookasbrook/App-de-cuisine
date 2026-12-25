import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { doc, getDoc } from "firebase/firestore";
import { addAppliance, listUnknownAppliances } from "../../src/appareilsAdmin.js";
import { assistantTurn } from "../../src/assistantCuisine.js";
import { FakeProvider } from "../../src/ia/fake.js";
import { seedDatabase, seedDemoUsers } from "../../src/seed.js";
import { closeSessions, session } from "./session.js";
import { adminDb, clearFirestore } from "./setup.js";

const [USER, ADMIN, SENEGAL] = ["demo-utilisateur", "demo-admin", "seed-ressource-senegal"];
const db = adminDb();
afterAll(closeSessions);

beforeEach(async () => {
  await clearFirestore();
  await seedDatabase(db, true);
  await seedDemoUsers(db);
});

const custom = (nom: string, fonctions: string[] = ["mijoter"], type = "cuisson") =>
  ({ id: `perso_${nom.toLowerCase().replace(/[^a-z]+/g, "_")}`, nom, type, fonctions });
const kitchen = (uid: string, appareils: unknown[]) =>
  db.doc(`users/${uid}/cuisine/config`).set({ typeCuisine: "complete", zones: [], equipement: [], appareilsPerso: appareils });

describe("listerAppareilsInconnus", () => {
  it("compte chaque personne une fois, quelle que soit l'orthographe, sans le catalogue ni aucun uid", async () => {
    await kitchen("p1", [custom("Cuiseur vapeur", ["mijoter"]), custom("Four"), custom("Couscoussier")]);
    await kitchen("p2", [custom("cuiseur  vapeur", ["cuire_riz"]), custom("Cuiseur-vapeur")]);
    await kitchen("p3", [custom("Cuiseur vapeur", ["mijoter"])]);
    await kitchen("p4", [custom("Machine à pain", ["cuire_four"], "cuisson"), { nom: 12 }, null]);
    await db.doc("users/p5/cuisine/autre").set({ appareilsPerso: [custom("Ne compte pas")] });

    const { appareils, cuisines } = await listUnknownAppliances(db, ADMIN);
    expect(cuisines).toBe(4);
    expect(appareils.map((a) => [a.nom, a.personnes])).toEqual([["Cuiseur vapeur", 3], ["Couscoussier", 1], ["Machine à pain", 1]]);
    expect(appareils[0]!.fonctions).toEqual(["mijoter", "cuire_riz"]);
    expect(JSON.stringify(appareils)).not.toMatch(/p[1-5]|perso_/);
  });

  it("réservé à l'admin, y compris par l'app", async () => {
    await expect(listUnknownAppliances(db, SENEGAL)).rejects.toMatchObject({ code: "permission-denied" });
    await expect((await session("utilisateur@demo.test")).call("listerAppareilsInconnus", {})).rejects.toMatchObject({ code: "functions/permission-denied" });
    await expect((await session("admin@demo.test")).call("listerAppareilsInconnus", {})).resolves.toMatchObject({ appareils: [] });
  });
});

describe("ajouterAppareil", () => {
  it("met l'appareil au catalogue, l'écrit au journal, et il sort de la liste des inconnus", async () => {
    await kitchen("p1", [custom("Couscoussier")]);
    const added = await addAppliance(db, ADMIN, { nom: "Couscoussier", nom_en: "Couscous steamer", type: "cuisson", fonctions: ["mijoter", "mijoter"] });
    expect(added).toEqual({ id: "couscoussier", nom: "Couscoussier", nom_en: "Couscous steamer", type: "cuisson", fonctions: ["mijoter"] });
    expect((await db.doc("appareils/couscoussier").get()).data()).toEqual({ nom: "Couscoussier", nom_en: "Couscous steamer", type: "cuisson", fonctions: ["mijoter"] });
    const lines = (await db.collection("journalAdmin").get()).docs.map((d) => d.data());
    expect(lines).toMatchObject([{ action: "ajouter_appareil", cible: "couscoussier", details: { nom: "Couscoussier" }, auteurId: ADMIN }]);
    expect((await listUnknownAppliances(db, ADMIN)).appareils).toEqual([]);
    // Every signed-in account reads the catalogue.
    const user = await session("utilisateur@demo.test");
    expect((await getDoc(doc(user.store, "appareils/couscoussier"))).exists()).toBe(true);
  });

  it("refuse un doublon, une entrée invalide et un non-admin, sans rien écrire", async () => {
    await expect(addAppliance(db, ADMIN, { nom: "four", type: "cuisson", fonctions: ["cuire_four"] })).rejects.toMatchObject({ code: "failed-precondition" });
    await expect(addAppliance(db, ADMIN, { nom: "Grand four", nom_en: "Oven", type: "cuisson", fonctions: ["cuire_four"] })).rejects.toMatchObject({ code: "failed-precondition" });
    for (const bad of [
      {}, null, { nom: "X", type: "cuisson", fonctions: ["mijoter"] },
      { nom: "Wok", type: "autre", fonctions: ["mijoter"] },
      { nom: "Wok", type: "cuisson", fonctions: [] },
      { nom: "Wok", type: "cuisson", fonctions: ["teleporter"] },
      { nom: "Wok", type: "cuisson" },
      { nom: "!!!", type: "cuisson", fonctions: ["mijoter"] },
      { nom: "Perso wok", type: "cuisson", fonctions: ["mijoter"] },
    ]) {
      await expect(addAppliance(db, ADMIN, bad)).rejects.toMatchObject({ code: "invalid-argument" });
    }
    await expect(addAppliance(db, USER, { nom: "Wok", type: "cuisson", fonctions: ["griller"] })).rejects.toMatchObject({ code: "permission-denied" });
    await expect((await session("utilisateur@demo.test")).call("ajouterAppareil", { nom: "Wok", type: "cuisson", fonctions: ["griller"] }))
      .rejects.toMatchObject({ code: "functions/permission-denied" });
    expect((await db.doc("appareils/wok").get()).exists).toBe(false);
    expect((await db.collection("journalAdmin").get()).size).toBe(0);
  });

  it("une fois ajouté, le chat d'installation le propose, et le reconnaît quand on l'écrit", async () => {
    const deps = { db, bucket: () => { throw new Error("aucun stockage"); }, ai: () => new FakeProvider() };
    const equipment = async () =>
      (await assistantTurn(deps, USER, { etape: "type_cuisine", reponse: { choix: ["studio"] }, installation: {} })).choix.map((c) => c.id);
    expect(await equipment()).not.toContain("couscoussier");
    await addAppliance(db, ADMIN, { nom: "Couscoussier", type: "cuisson", fonctions: ["mijoter"] });
    expect(await equipment()).toContain("couscoussier");
    const typed = await assistantTurn(deps, USER, { etape: "autre_appareil", reponse: { texte: "couscoussier" }, installation: {} });
    expect(typed.appareilPropose).toMatchObject({ id: "couscoussier" });
  });

  it("une cuisine qui l'avait en perso le reprend du catalogue, sans doublon", async () => {
    await addAppliance(db, ADMIN, { nom: "Couscoussier", type: "cuisson", fonctions: ["mijoter"] });
    const deps = { db, bucket: () => { throw new Error("aucun stockage"); }, ai: () => new FakeProvider() };
    const mine = { typeCuisine: "studio", zones: [], equipement: ["four", "perso_couscoussier", "perso_wok"],
      appareilsPerso: [custom("Couscoussier"), { ...custom("Wok"), id: "perso_wok" }] };
    const reply = await assistantTurn(deps, USER, { etape: "equipement", reponse: { choix: ["four"] }, installation: mine });
    const before = await assistantTurn(deps, USER, { etape: "type_cuisine", reponse: { choix: ["studio"] }, installation: mine });
    expect(before.installation.equipement).toEqual(["four", "couscoussier", "perso_wok"]);
    expect(before.installation.appareilsPerso.map((a) => a.id)).toEqual(["perso_wok"]);
    expect(before.choix.filter((c) => /couscoussier/i.test(c.libelle))).toHaveLength(1);
    expect(reply.installation.appareilsPerso.map((a) => a.id)).toEqual(["perso_wok"]);
  });
});
