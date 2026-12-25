import { readFileSync } from "node:fs";
import { assertFails, assertSucceeds, initializeTestEnvironment, type RulesTestEnvironment } from "@firebase/rules-unit-testing";
import {
  average, collection, collectionGroup, count, deleteDoc, deleteField, doc, getAggregateFromServer, getDoc, getDocs, increment, orderBy, query, serverTimestamp, setDoc, updateDoc, where, type Firestore,
} from "firebase/firestore";
import { getBytes, ref, uploadBytes } from "firebase/storage";
import { afterAll, beforeAll, beforeEach, describe, it } from "vitest";
import { PROJECT } from "./setup.js";

let env: RulesTestEnvironment;
const as = (uid: string) => env.authenticatedContext(uid).firestore() as unknown as Firestore;
const visitor = () => env.unauthenticatedContext().firestore() as unknown as Firestore;
const [USER, SENEGAL, QUEBEC, ADMIN] = ["user", "senegal", "quebec", "admin"];

const recipe = (extra: object = {}) => ({
  titre: "Yassa", cuisineId: "senegal", portionsDeBase: 4, temps: 60, niveau: "facile", fonctionsRequises: [],
  ingredients: [{ ingredientId: "oignon", quantite: 1, unite: "unite", optionnel: false }],
  etapes: [{ texte: "Coupe.", minuteur: null }],
  statut: "brouillon", validee_par: null, validee_par_nom: null, version: 1, modifieeLe: serverTimestamp(), ...extra,
});
const validated = (extra: object = {}) =>
  recipe({ statut: "validee", validee_par: SENEGAL, validee_par_nom: "Awa", ...extra });
const report = (extra: object = {}) => ({
  recetteId: "publiee", recetteTitre: "Yassa", cuisineId: "senegal", etape: 0, message: "Trop court",
  auteurId: USER, statut: "nouveau", creeLe: serverTimestamp(), ...extra,
});
const application = (extra: object = {}) => ({
  nom: "Awa", pays: "Mali", cuisine: "Malienne", exempleDePlat: "Tiguadèguèna", statut: "nouvelle",
  auteurId: USER, creeLe: serverTimestamp(), ...extra,
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT,
    firestore: { rules: readFileSync("../firestore.rules", "utf8") },
    storage: { rules: readFileSync("../storage.rules", "utf8") },
  });
});
afterAll(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore() as unknown as Firestore;
    await setDoc(doc(db, "users", USER), { nom: "Paul", preferences: {} });
    await setDoc(doc(db, "users", SENEGAL), { nom: "Awa", preferences: {}, roles: { ressource: ["senegal"] } });
    await setDoc(doc(db, "users", QUEBEC), { nom: "Lise", preferences: {}, roles: { ressource: ["quebec"] } });
    await setDoc(doc(db, "users", ADMIN), { nom: "Admin", preferences: {}, roles: { admin: true } });
    await setDoc(doc(db, "recettes", "publiee"), validated());
    await setDoc(doc(db, "recettes", "brouillon"), recipe());
    await setDoc(doc(db, "ingredients", "oignon"), { nom: "Oignon" });
    await setDoc(doc(db, "cuisines", "senegal"), { nom: "Sénégal", actif: true, ressourcesIds: [SENEGAL] });
    await setDoc(doc(db, "appareils", "four"), { nom: "Four" });
    await setDoc(doc(db, "users", USER, "cuisine", "articles"), { articles: {} });
    await setDoc(doc(db, "quotas", "user_x"), { n: 20 });
  });
});

describe("recettes : lecture (F1, F2, F3)", () => {
  it("F1 un visiteur ne lit rien", async () => {
    for (const path of ["recettes/publiee", "ingredients/oignon", "cuisines/senegal"]) await assertFails(getDoc(doc(visitor(), path)));
  });
  it("F2 un utilisateur lit une recette validée, seule ou en liste filtrée", async () => {
    await assertSucceeds(getDoc(doc(as(USER), "recettes/publiee")));
    await assertSucceeds(getDocs(query(collection(as(USER), "recettes"), where("statut", "==", "validee"))));
  });
  it("F2 un compte sans profil lit aussi les recettes validées", async () => {
    await assertSucceeds(getDoc(doc(as("nouveau"), "recettes/publiee")));
    await assertFails(getDoc(doc(as("nouveau"), "recettes/brouillon")));
  });
  it("F2 une liste non filtrée est refusée", () => assertFails(getDocs(collection(as(USER), "recettes"))));
  it("F3 un utilisateur ne lit pas un brouillon", async () => {
    await assertFails(getDoc(doc(as(USER), "recettes/brouillon")));
    await assertFails(getDocs(query(collection(as(USER), "recettes"), where("statut", "==", "brouillon"))));
  });
  it("F3 seules la ressource de la cuisine et l'admin lisent un brouillon", async () => {
    await assertSucceeds(getDoc(doc(as(SENEGAL), "recettes/brouillon")));
    await assertSucceeds(getDoc(doc(as(ADMIN), "recettes/brouillon")));
    await assertFails(getDoc(doc(as(QUEBEC), "recettes/brouillon")));
    const list = (db: Firestore) => getDocs(query(collection(db, "recettes"), where("cuisineId", "==", "senegal"), orderBy("modifieeLe", "desc")));
    await assertSucceeds(list(as(SENEGAL)));
    await assertFails(list(as(QUEBEC)));
  });
});

describe("recettes : écriture (F4 à F7)", () => {
  it("F4 la ressource crée dans sa cuisine seulement", async () => {
    await assertSucceeds(setDoc(doc(as(SENEGAL), "recettes/a"), recipe()));
    await assertSucceeds(setDoc(doc(as(ADMIN), "recettes/b"), recipe({ cuisineId: "quebec" })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/c"), recipe({ cuisineId: "quebec" })));
    await assertFails(setDoc(doc(as(USER), "recettes/d"), recipe()));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/e"), recipe({ version: 2 })));
  });
  it("F4 titre anglais et conseil : facultatifs, de longueur limitée", async () => {
    await assertSucceeds(setDoc(doc(as(SENEGAL), "recettes/t1"), recipe({ titre_en: "Chicken yassa", astuce: "Meilleur le lendemain.", astuce_en: "Better the next day." })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/t2"), recipe({ titre_en: "" })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/t3"), recipe({ astuce: "a".repeat(401) })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/t4"), recipe({ astuce_en: 3 })));
  });
  it("F4 description : facultative, dans les deux langues, de longueur limitée", async () => {
    await assertSucceeds(setDoc(doc(as(SENEGAL), "recettes/d1"), recipe({ description: "Du poulet au citron.", description_en: "Lemon chicken." })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/d2"), recipe({ description: "" })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/d3"), recipe({ description: "a".repeat(401) })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/d4"), recipe({ description_en: 3 })));
  });
  it("F4 photo du plat : un asset de l'app ou une image https, rien d'autre", async () => {
    await assertSucceeds(setDoc(doc(as(SENEGAL), "recettes/p1"), recipe({ photo: "assets/photos/yassa-poulet.jpg" })));
    await assertSucceeds(setDoc(doc(as(SENEGAL), "recettes/p2"), recipe({ photo: "https://exemple.sn/yassa.jpg" })));
    await assertSucceeds(setDoc(doc(as(SENEGAL), "recettes/p3"), recipe({ photo: null })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/p4"), recipe({ photo: "javascript:alert(1)" })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/p5"), recipe({ photo: "http://exemple.sn/yassa.jpg" })));
    await assertFails(setDoc(doc(as(SENEGAL), "recettes/p6"), recipe({ photo: 42 })));
  });
  it("F5 modification : même cuisine et version suivante", async () => {
    const target = (uid: string) => doc(as(uid), "recettes/brouillon");
    await assertFails(setDoc(target(USER), recipe({ version: 2 })));
    await assertFails(setDoc(target(QUEBEC), recipe({ version: 2 })));
    await assertFails(setDoc(target(ADMIN), recipe({ version: 2, cuisineId: "quebec" })));
    await assertFails(setDoc(target(SENEGAL), recipe({ version: 1 })));
    await assertFails(setDoc(target(SENEGAL), recipe({ version: 3 })));
    await assertSucceeds(setDoc(target(SENEGAL), recipe({ version: 2 })));
  });
  it("F6 valider : en son nom, fiche non vide", async () => {
    const target = doc(as(SENEGAL), "recettes/brouillon");
    const next = { version: 2 };
    await assertFails(setDoc(target, validated({ ...next, validee_par: QUEBEC })));
    await assertFails(setDoc(target, validated({ ...next, validee_par_nom: "Lise" })));
    await assertFails(setDoc(target, validated({ ...next, ingredients: [] })));
    await assertFails(setDoc(target, validated({ ...next, etapes: [] })));
    await assertSucceeds(setDoc(target, validated(next)));
  });
  it("F6 forme : champ inconnu, types, bornes, statut", async () => {
    const target = doc(as(SENEGAL), "recettes/z");
    for (const bad of [{ pub: true }, { titre: "" }, { temps: "60" }, { portionsDeBase: 0 }, { niveau: "dur" },
      { statut: "publiee" }, { ingredients: "x" }, { validee_par: SENEGAL }, { modifieeLe: new Date(0) }]) {
      await assertFails(setDoc(target, recipe(bad)));
    }
  });
  it("F7 personne ne supprime", async () => {
    await assertFails(deleteDoc(doc(as(SENEGAL), "recettes/brouillon")));
    await assertFails(deleteDoc(doc(as(ADMIN), "recettes/brouillon")));
  });
});

describe("données communes et profils (F8 à F10, F14)", () => {
  it("F8 lecture avec un compte, aucune écriture, même en admin", async () => {
    for (const path of ["cuisines/senegal", "ingredients/oignon", "appareils/four"]) {
      await assertSucceeds(getDoc(doc(as(USER), path)));
      for (const uid of [USER, SENEGAL, ADMIN]) await assertFails(updateDoc(doc(as(uid), path), { nom: "x" }));
    }
  });
  it("F9 le profil : jamais de rôle écrit par l'app", async () => {
    await assertSucceeds(setDoc(doc(as("nouveau"), "users/nouveau"), { nom: "N", preferences: {} }));
    await assertFails(setDoc(doc(as("pirate"), "users/pirate"), { nom: "P", preferences: {}, roles: { admin: true } }));
    await assertFails(updateDoc(doc(as(USER), "users", USER), { roles: { admin: true } }));
    await assertFails(updateDoc(doc(as(SENEGAL), "users", SENEGAL), { "roles.ressource": ["senegal", "quebec"] }));
    await assertFails(updateDoc(doc(as(ADMIN), "users", USER), { roles: { admin: true } }));
    await assertSucceeds(updateDoc(doc(as(USER), "users", USER), { preferences: { cuisines: ["senegal"] } }));
  });
  it("F9 l'abonnement : jamais écrit par l'app, et il n'empêche pas de changer son profil", async () => {
    const abonnement = { actif: true, statut: "actif", produit: "ribo_plus_annual", expireLe: null };
    await assertFails(setDoc(doc(as("pirate"), "users/pirate"), { nom: "P", preferences: {}, abonnement }));
    for (const uid of [USER, ADMIN]) await assertFails(updateDoc(doc(as(uid), "users", USER), { abonnement }));
    await assertFails(setDoc(doc(as(USER), "users", USER), { nom: "U", abonnement }, { merge: true }));
    await env.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore() as unknown as Firestore;
      await setDoc(doc(db, "users", USER), { abonnement: { ...abonnement, actif: false } }, { merge: true });
    });
    await assertFails(updateDoc(doc(as(USER), "users", USER), { "abonnement.actif": true }));
    await assertFails(updateDoc(doc(as(USER), "users", USER), { abonnement: deleteField() }));
    await assertSucceeds(updateDoc(doc(as(USER), "users", USER), { nom: "Awa", preferences: { cuisines: ["senegal"] } }));
  });
  it("F9 un profil n'est lu que par soi et l'admin", async () => {
    await assertSucceeds(getDoc(doc(as(USER), "users", USER)));
    await assertSucceeds(getDoc(doc(as(ADMIN), "users", USER)));
    await assertFails(getDoc(doc(as(SENEGAL), "users", USER)));
  });
  it("F10 la cuisine est privée, même pour l'admin", async () => {
    const path = `users/${USER}/cuisine/articles`;
    await assertSucceeds(setDoc(doc(as(USER), path), { articles: { oignon: { zone: "frigo" } } }));
    await assertSucceeds(setDoc(doc(as(USER), `users/${USER}/cuisine/config`), { typeCuisine: "studio", zones: [], equipement: [], appareilsPerso: [] }));
    await assertFails(setDoc(doc(as(USER), `users/${USER}/cuisine/autre`), { articles: {} }));
    await assertFails(setDoc(doc(as(USER), path), { articles: {}, x: 1 }));
    for (const uid of [SENEGAL, ADMIN]) {
      await assertFails(getDoc(doc(as(uid), path)));
      await assertFails(setDoc(doc(as(uid), path), { articles: {} }));
    }
  });
  it("F17 temps par section : un profil sans préférences compte, un refus reste un refus", async () => {
    const day = new Date().toISOString().slice(0, 10);
    const use = { jour: day, expireLe: new Date(), sections: { recette: { s: 4, v: 1 } } };
    for (const [uid, data, allowed] of [
      ["sans", { nom: "S" }, true], ["vide", { nom: "V", preferences: {} }, true], ["refus", { nom: "R", preferences: { mesureUsage: false } }, false],
    ] as const) {
      await env.withSecurityRulesDisabled((admin) => setDoc(doc(admin.firestore(), "users", uid), data));
      const write = setDoc(doc(as(uid), "users", uid, "usage", day), use);
      await (allowed ? assertSucceeds(write) : assertFails(write));
    }
    await assertFails(setDoc(doc(as("fantome"), "users/fantome/usage", day), use));
  });
  it("F17 temps par section : écrit par soi, lu par soi et l'admin, rien d'autre que des sections connues", async () => {
    const dayIn = (n: number) => new Date(Date.now() + n * 86400000).toISOString().slice(0, 10);
    const day = dayIn(0);
    const mine = (uid: string, id = day) => doc(as(uid), "users", USER, "usage", id);
    const use = (extra: object = {}) => ({ jour: day, expireLe: new Date(), sections: { recette: { s: increment(40), v: increment(1) } }, ...extra });
    await assertSucceeds(setDoc(mine(USER), use(), { merge: true }));
    await assertSucceeds(setDoc(mine(USER), use(), { merge: true }));
    for (const uid of [SENEGAL, ADMIN]) await assertFails(setDoc(mine(uid), use(), { merge: true }));
    await assertFails(setDoc(mine(USER, "hier"), use({ jour: "hier" })));
    await assertFails(setDoc(mine(USER), use({ sections: { "recette/yassa": { s: 1 } } })));
    await assertFails(setDoc(mine(USER), use({ plat: "yassa" })));
    for (const bad of [{ s: -1 }, { s: 86401 }, { s: NaN }, { s: Infinity }, { s: "9" }, { v: 5001 }, { s: 1, plat: "yassa" }]) {
      await assertFails(setDoc(mine(USER), use({ sections: { recette: bad } })));
    }
    for (const n of [3, 400, -30]) await assertFails(setDoc(mine(USER, dayIn(n)), use({ jour: dayIn(n) })));
    await assertSucceeds(setDoc(mine(USER, dayIn(-3)), use({ jour: dayIn(-3) })));
    await assertFails(setDoc(mine(USER), use({ expireLe: new Date(Date.now() + 200 * 86400000) })));
    await assertSucceeds(getDoc(mine(USER)));
    const everyone = (uid: string) => getDocs(query(collectionGroup(as(uid), "usage"), where("jour", ">=", day), orderBy("jour", "desc")));
    await assertSucceeds(everyone(ADMIN));
    for (const uid of [USER, SENEGAL]) await assertFails(everyone(uid));
    await assertSucceeds(setDoc(doc(as(USER), "users", USER), { preferences: { mesureUsage: false } }, { merge: true }));
    await assertFails(setDoc(mine(USER), use(), { merge: true }));
    await assertSucceeds(deleteDoc(mine(USER)));
  });
  it("F15 le profil alimentaire : complet accepté, types et tailles vérifiés", async () => {
    const me = doc(as(USER), "users", USER);
    const full = {
      allergies: ["arachides", "lait"], regime: "vegetarien", cuisines: ["senegal"], foyer: 2,
      niveau: "aise", rappel: 1080, alertesPeremption: true, complet: true,
    };
    await assertSucceeds(setDoc(me, { preferences: full }, { merge: true }));
    const more = { ...full, exclus: ["champignon"], objectif: "prise_de_masse" };
    await assertSucceeds(setDoc(me, { preferences: more }, { merge: true }));
    await assertFails(setDoc(me, { preferences: { ...more, exclus: "champignon" } }, { merge: true }));
    await assertFails(setDoc(me, { preferences: { ...more, objectif: "maigrir" } }, { merge: true }));
    const wishes = doc(as(USER), "users", USER, "cuisine", "favoris");
    await assertSucceeds(setDoc(wishes, { envies: ["poutine"] }, { merge: true }));
    await assertFails(setDoc(wishes, { envies: "poutine" }, { merge: true }));
    await assertFails(setDoc(doc(as("autre"), "users", USER, "cuisine", "favoris"), { envies: ["poutine"] }));
    await assertSucceeds(setDoc(me, { preferences: { ...full, rappel: null, niveau: null } }, { merge: true }));
    for (const bad of [
      { allergies: ["inconnue"] }, { allergies: Array(16).fill("lait") }, { allergies: "arachides" },
      { regime: "carnivore" }, { foyer: 0 }, { foyer: "2" }, { rappel: 1440 }, { niveau: "chef" },
      { complet: "oui" }, { cuisines: Array(31).fill("x") },
    ]) {
      await assertFails(setDoc(me, { preferences: { ...full, ...bad } }, { merge: true }));
    }
    const many = Object.fromEntries(Array.from({ length: 13 }, (_, i) => [`k${i}`, true]));
    await assertFails(setDoc(doc(as("autre"), "users/autre"), { nom: "A", preferences: many }));
  });
  it("F16 courses et favoris : privés et bornés", async () => {
    const courses = `users/${USER}/cuisine/courses`;
    const favoris = `users/${USER}/cuisine/favoris`;
    await assertSucceeds(setDoc(doc(as(USER), courses), { articles: { oignon: { fait: false, recetteId: null } } }));
    await assertSucceeds(setDoc(doc(as(USER), favoris), { recettes: ["publiee"] }));
    const tooMany = Object.fromEntries(Array.from({ length: 151 }, (_, i) => [`i${i}`, { fait: false }]));
    await assertFails(setDoc(doc(as(USER), courses), { articles: tooMany }));
    await assertFails(setDoc(doc(as(USER), favoris), { recettes: Array(301).fill("r") }));
    await assertFails(setDoc(doc(as(USER), courses), { articles: {}, x: 1 }));
    for (const uid of [SENEGAL, ADMIN]) {
      for (const path of [courses, favoris]) {
        await assertFails(getDoc(doc(as(uid), path)));
        await assertFails(deleteDoc(doc(as(uid), path)));
      }
      await assertFails(setDoc(doc(as(uid), favoris), { recettes: [] }));
    }
    await assertSucceeds(deleteDoc(doc(as(USER), favoris)));
  });
  it("F14 quotas et collections inconnues : refusés", async () => {
    await assertFails(getDoc(doc(as(USER), "quotas/user_x")));
    await assertFails(setDoc(doc(as(USER), "quotas/user_x"), { n: 0 }));
    await assertFails(setDoc(doc(as(ADMIN), "divers/x"), { a: 1 }));
  });
});

describe("signalements et candidatures (F11 à F13)", () => {
  it("F11 signaler en son nom, avec la vraie cuisine de la recette", async () => {
    const target = doc(as(USER), "signalements/a");
    for (const bad of [{ auteurId: SENEGAL }, { cuisineId: "quebec" }, { message: "" }, { message: "x".repeat(1001) },
      { recetteId: "brouillon" }, { recetteId: "absente" }, { statut: "resolu" }, { recetteTitre: "Faux" }, { creeLe: new Date(0) }]) {
      await assertFails(setDoc(target, report(bad)));
    }
    await assertSucceeds(setDoc(target, report()));
  });
  it("F12 seule la ressource de la cuisine (ou l'admin) lit et résout", async () => {
    await assertSucceeds(setDoc(doc(as(USER), "signalements/a"), report()));
    const list = (uid: string, cuisine: string) =>
      getDocs(query(collection(as(uid), "signalements"), where("cuisineId", "==", cuisine), orderBy("creeLe", "desc")));
    await assertSucceeds(list(SENEGAL, "senegal"));
    await assertSucceeds(list(ADMIN, "senegal"));
    await assertFails(list(QUEBEC, "senegal"));
    await assertFails(getDoc(doc(as(USER), "signalements/a")));
    await assertFails(updateDoc(doc(as(SENEGAL), "signalements/a"), { message: "modifié" }));
    await assertFails(updateDoc(doc(as(QUEBEC), "signalements/a"), { statut: "resolu" }));
    await assertSucceeds(updateDoc(doc(as(SENEGAL), "signalements/a"), { statut: "resolu" }));
  });
  it("F13 candidature : une seule en attente, statut décidé par le serveur", async () => {
    const mine = doc(as(USER), "candidatures", USER);
    await assertFails(setDoc(mine, application({ statut: "acceptee" })));
    await assertFails(setDoc(doc(as(USER), "candidatures", SENEGAL), application()));
    await assertSucceeds(setDoc(mine, application()));
    await assertFails(setDoc(mine, application({ nom: "Autre" })));
    await assertFails(getDoc(doc(as(SENEGAL), "candidatures", USER)));
    await assertFails(updateDoc(doc(as(ADMIN), "candidatures", USER), { statut: "acceptee" }));
    await assertSucceeds(getDocs(query(collection(as(ADMIN), "candidatures"), where("statut", "==", "nouvelle"), orderBy("creeLe"))));
    await env.withSecurityRulesDisabled((c) => updateDoc(doc(c.firestore() as unknown as Firestore, "candidatures", USER), { statut: "refusee" }));
    await assertSucceeds(setDoc(mine, application()));
  });
});

describe("journal de l'admin (F20)", () => {
  it("F20 lu par l'admin seulement, écrit par personne depuis l'app", async () => {
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore() as unknown as Firestore, "journalAdmin", "j1"), { action: "regler_agent", creeLe: new Date() }));
    await assertSucceeds(getDocs(query(collection(as(ADMIN), "journalAdmin"), orderBy("creeLe", "desc"))));
    for (const uid of [USER, SENEGAL]) await assertFails(getDoc(doc(as(uid), "journalAdmin", "j1")));
    for (const uid of [USER, ADMIN]) {
      await assertFails(setDoc(doc(as(uid), "journalAdmin", "j2"), { action: "faux" }));
      await assertFails(deleteDoc(doc(as(uid), "journalAdmin", "j1")));
    }
    await assertFails(getDoc(doc(as(ADMIN), "config", "app")));
    await assertFails(setDoc(doc(as(ADMIN), "config", "app"), { agentActif: false }));
  });
});

describe("agent : questions, notes et tests (F15)", () => {
  const seed = () => env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore() as unknown as Firestore;
    await setDoc(doc(db, "questionsAgent", "q1"), { cuisineId: "senegal", recetteId: "publiee", question: "Combien de citrons ?", statut: "a_noter" });
    await setDoc(doc(db, "recettes", "publiee", "notes", "n1"), { cuisineId: "senegal", texte: "4 citrons", etape: 0 });
    await setDoc(doc(db, "testsAgent", "t1"), { cuisineId: "senegal", recetteId: "publiee", question: "Combien de citrons ?", attendu: "4" });
  });
  const paths = ["questionsAgent/q1", "recettes/publiee/notes/n1", "testsAgent/t1"];

  it("F15 seule une ressource de la cuisine, ou l'admin, lit les questions, notes et tests de l'agent", async () => {
    await seed();
    for (const path of paths) {
      await assertSucceeds(getDoc(doc(as(SENEGAL), path)));
      await assertSucceeds(getDoc(doc(as(ADMIN), path)));
      await assertFails(getDoc(doc(as(QUEBEC), path)));
      await assertFails(getDoc(doc(as(USER), path)));
    }
    await assertSucceeds(getDocs(query(collection(as(SENEGAL), "questionsAgent"), where("cuisineId", "==", "senegal"),
      where("statut", "==", "a_noter"), orderBy("creeLe", "desc"))));
  });
  it("F15 personne n'écrit ces documents depuis l'app, même la ressource", async () => {
    await seed();
    for (const path of paths) {
      await assertFails(setDoc(doc(as(SENEGAL), path), { cuisineId: "senegal", texte: "faux" }));
      await assertFails(deleteDoc(doc(as(ADMIN), path)));
    }
    await assertFails(updateDoc(doc(as(SENEGAL), "questionsAgent/q1"), { statut: "juste" }));
  });
});

describe("contributions : file d'approbation (F18)", () => {
  beforeEach(() => env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore() as unknown as Firestore;
    await setDoc(doc(db, "contributions", "c1"), { type: "note", cuisineId: "senegal", auteurId: SENEGAL, statut: "en_attente", creeLe: new Date() });
  }));

  it("F18 lue par l'admin et son auteur seulement, seule ou en liste", async () => {
    await assertSucceeds(getDoc(doc(as(ADMIN), "contributions/c1")));
    await assertSucceeds(getDoc(doc(as(SENEGAL), "contributions/c1")));
    await assertFails(getDoc(doc(as(QUEBEC), "contributions/c1")));
    await assertFails(getDoc(doc(as(USER), "contributions/c1")));
    await assertFails(getDoc(doc(visitor(), "contributions/c1")));
    const pending = (uid: string) => getDocs(query(collection(as(uid), "contributions"), where("statut", "==", "en_attente"), orderBy("creeLe", "desc")));
    await assertSucceeds(pending(ADMIN));
    await assertFails(pending(SENEGAL));
    await assertSucceeds(getDocs(query(collection(as(SENEGAL), "contributions"), where("auteurId", "==", SENEGAL), orderBy("creeLe", "desc"))));
  });
  it("F18 personne ne l'écrit depuis l'app, même l'admin", async () => {
    for (const uid of [SENEGAL, ADMIN]) {
      await assertFails(updateDoc(doc(as(uid), "contributions/c1"), { statut: "approuvee" }));
      await assertFails(setDoc(doc(as(uid), "contributions/c2"), { type: "note", auteurId: uid, statut: "en_attente" }));
      await assertFails(deleteDoc(doc(as(uid), "contributions/c1")));
    }
  });
});

describe("notes en étoiles (F19)", () => {
  const rating = (extra: object = {}) => ({ note: 4, majLe: serverTimestamp(), ...extra });
  const mine = (uid = USER, of = USER, on = "publiee") => doc(as(uid), "recettes", on, "avis", of);

  it("F19 chacun note en son nom, change d'avis et retire sa note", async () => {
    await assertSucceeds(setDoc(mine(), rating()));
    await assertSucceeds(setDoc(mine(), rating({ note: 1 })));
    await assertFails(setDoc(mine(SENEGAL, USER), rating()));
    await assertFails(setDoc(mine(ADMIN, USER), rating()));
    await assertFails(deleteDoc(mine(SENEGAL, USER)));
    await assertFails(setDoc(doc(visitor(), "recettes/publiee/avis", USER), rating()));
    await assertSucceeds(deleteDoc(mine()));
  });
  it("F19 un entier de 1 à 5, la date du serveur, rien d'autre", async () => {
    for (const bad of [{ note: 0 }, { note: 6 }, { note: 4.5 }, { note: "5" }, { note: null }, { majLe: new Date(0) }, { commentaire: "Bon" }]) {
      await assertFails(setDoc(mine(), rating(bad)));
    }
    await assertFails(setDoc(mine(), { note: 4 }));
  });
  it("F19 seulement sur une recette validée", async () => {
    await assertFails(setDoc(mine(USER, USER, "brouillon"), rating()));
    await assertFails(setDoc(mine(USER, USER, "absente"), rating()));
  });
  it("F19 lues avec un compte, seules, en liste et en moyenne", async () => {
    await assertSucceeds(setDoc(mine(), rating()));
    await assertSucceeds(getDoc(mine(SENEGAL, USER)));
    await assertSucceeds(getDocs(collection(as(SENEGAL), "recettes/publiee/avis")));
    await assertSucceeds(getAggregateFromServer(collection(as(SENEGAL), "recettes/publiee/avis"), { nombre: count(), moyenne: average("note") }));
    await assertFails(getDocs(collection(visitor(), "recettes/publiee/avis")));
  });
});

describe("historique de préparation", () => {
  const entry = (overrides: Record<string, unknown> = {}) => ({
    recetteId: "publiee",
    titre: "Poulet yassa",
    cuisineId: "senegal",
    photo: "",
    portions: 4,
    cuisineeLe: serverTimestamp(),
    ...overrides,
  });

  it("propriétaire : créer, lire et supprimer ; pas de mise à jour ni d'accès tiers", async () => {
    const mine = doc(as(USER), `users/${USER}/historique/h1`);
    await assertFails(setDoc(mine, entry({ portions: 0 })));
    await assertFails(setDoc(mine, entry({ cuisineeLe: new Date(0) })));
    await assertFails(setDoc(mine, entry({ extra: "interdit" })));
    await assertSucceeds(setDoc(mine, entry()));
    await assertSucceeds(getDoc(mine));
    await assertFails(updateDoc(mine, { portions: 6 }));
    await assertFails(getDoc(doc(as(SENEGAL), `users/${USER}/historique/h1`)));
    await assertFails(deleteDoc(doc(as(SENEGAL), `users/${USER}/historique/h1`)));
    await assertSucceeds(deleteDoc(mine));
  });
});

describe("Storage (S1)", () => {
  const bytes = (size: number) => new Uint8Array(size);
  const put = (uid: string | null, path: string, size = 1000, contentType = "image/jpeg") => {
    const storage = (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).storage();
    return uploadBytes(ref(storage as never, path), bytes(size), { contentType });
  };
  it("S1 tout est fermé : les photos partent avec l'appel et ne sont jamais stockées", async () => {
    await assertFails(put(USER, `photos/${USER}/a.jpg`));
    await assertFails(put(null, `photos/${USER}/a.jpg`));
    await assertFails(put(USER, "x.jpg"));
    await assertFails(getBytes(ref(env.authenticatedContext(USER).storage() as never, `photos/${USER}/a.jpg`)));
  });
});
