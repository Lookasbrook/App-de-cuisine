import { describe, expect, it } from "vitest";
import { FakeProvider } from "../../src/ia/fake.js";
import { findUndeclaredAllergenIngredient, parseInterviewReply } from "../../src/interviewerCuisiniere.js";
import { parseEatingProfile } from "../../src/model.js";
import { safeNotes } from "../../src/repondreQuestion.js";
import { seedIngredients } from "../../src/seedData.js";

describe("entretien cuisinière : analyse de réponse IA", () => {
  it("conserve la note proposée et borne l’étape", () => {
    const ok = parseInterviewReply(
      {
        question: "Faut-il couvrir la marmite ?",
        noteProposee: "Laisser mijoter à découvert pendant 15 minutes.",
        etape: 1,
        modifierRecette: false,
        raisonModification: null,
      },
      3,
    );
    expect(ok).toEqual({
      question: "Faut-il couvrir la marmite ?",
      noteProposee: "Laisser mijoter à découvert pendant 15 minutes.",
      etape: 1,
      modifierRecette: false,
      raisonModification: null,
    });

    const outOfRange = parseInterviewReply(
      {
        question: "Autre précision ?",
        noteProposee: "Bien remuer.",
        etape: 99,
        modifierRecette: false,
        raisonModification: null,
      },
      2,
    );
    expect(outOfRange.etape).toBeNull();
  });

  it("annule noteProposee dès que modifierRecette est vrai (sécurité allergies)", () => {
    const flagged = parseInterviewReply(
      {
        question: "Veux-tu vérifier les autres ingrédients ?",
        noteProposee: "On peut ajouter une cuillère de pâte d’arachide.",
        etape: 0,
        modifierRecette: true,
        raisonModification: "Ingrédient non déclaré dans la fiche : arachide.",
      },
      2,
    );
    expect(flagged.modifierRecette).toBe(true);
    expect(flagged.noteProposee).toBeNull();
    expect(flagged.raisonModification).toContain("arachide");
  });
});

describe("entretien cuisinière : moteur de démonstration", () => {
  const ai = new FakeProvider();

  it("pose une question ciblée sur la rubrique puis distille la réponse", async () => {
    const first = JSON.parse(
      await ai.generate({
        task: "interviewer_cuisiniere",
        instructions: "",
        content: JSON.stringify({
          titre: "Yassa",
          rubrique: "cuisson",
          ingredients: [{ id: "oignon", nom: "Oignon" }],
          etapes: [{ texte: "Faire revenir" }],
          historique: [],
          reponse: null,
        }),
        schema: {},
      }),
    ) as { question: string; noteProposee: string | null; modifierRecette: boolean };
    expect(first.question.length).toBeGreaterThan(10);
    expect(first.noteProposee).toBeNull();
    expect(first.modifierRecette).toBe(false);

    const second = JSON.parse(
      await ai.generate({
        task: "interviewer_cuisiniere",
        instructions: "",
        content: JSON.stringify({
          titre: "Yassa",
          rubrique: "cuisson",
          ingredients: [{ id: "oignon", nom: "Oignon" }],
          etapes: [{ texte: "Faire revenir" }],
          historique: [],
          questionCourante: first.question,
          reponse: "À feu doux jusqu’à ce que les oignons soient translucides.",
        }),
        schema: {},
      }),
    ) as { question: string; noteProposee: string | null; modifierRecette: boolean };
    expect(second.noteProposee).toContain("translucides");
    expect(second.modifierRecette).toBe(false);
    expect(second.question).not.toBe(first.question);
  });

  it("signale modifierRecette si la cuisinière mentionne un allergène absent de la fiche", async () => {
    const reply = JSON.parse(
      await ai.generate({
        task: "interviewer_cuisiniere",
        instructions: "",
        content: JSON.stringify({
          titre: "Yassa",
          rubrique: "assaisonnement",
          ingredients: [{ id: "oignon", nom: "Oignon" }],
          etapes: [{ texte: "Assaisonner" }],
          historique: [],
          reponse: "J’ajoute souvent une cuillère de pâte d’arachide à la fin.",
        }),
        schema: {},
      }),
    ) as { noteProposee: string | null; modifierRecette: boolean; raisonModification: string | null };
    expect(reply.modifierRecette).toBe(true);
    expect(reply.noteProposee).toBeNull();
    expect(reply.raisonModification).toBeTruthy();
  });
});

describe("RAG notes d’entretien et profil alimentaire", () => {
  const notes = [{ id: "n1", texte: "Laisser mariner 2 heures au frais.", etape: 0 }];

  it("transmet les notes aux personnes sans restriction et les masque aux profils allergiques ou restreints", () => {
    expect(safeNotes(notes, parseEatingProfile({}))).toEqual(notes);
    expect(safeNotes(notes, parseEatingProfile({ allergies: ["arachides"] }))).toEqual([]);
    expect(safeNotes(notes, parseEatingProfile({ regime: "vegetarien" }))).toEqual([]);
    expect(safeNotes(notes, parseEatingProfile({ exclus: ["coriandre"] }))).toEqual([]);
  });

  it("rejette à l’enregistrement toute note qui introduit un ingrédient allergène absent de la fiche", () => {
    const catalogue = new Map(seedIngredients().map((i) => [i.id, i]));
    const declared = new Set(["oignon", "poulet_cuisses"]);
    expect(findUndeclaredAllergenIngredient("Ajoute une cuillère de beurre d’arachide à la fin.", declared, catalogue)).toBeTruthy();
    expect(findUndeclaredAllergenIngredient("Faire revenir les oignons 15 min à feu moyen.", declared, catalogue)).toBeNull();
    // Même si « beurre » est déclaré, « beurre d'arachide » (plus long) doit être détecté comme allergène non déclaré.
    expect(findUndeclaredAllergenIngredient("Ajoute du beurre d’arachide.", new Set(["beurre"]), catalogue)).toMatch(/arachide/i);
    // Ligature œ/oe et pluriel.
    expect(findUndeclaredAllergenIngredient("Ajoute deux œufs battus.", declared, catalogue)).toBeTruthy();
    expect(findUndeclaredAllergenIngredient("Ajoute un oeuf.", declared, catalogue)).toBeTruthy();
    // Déclaré dans la fiche : accepté sans faux positif sur « beurre ».
    expect(findUndeclaredAllergenIngredient("Ajoute du beurre d’arachide.", new Set(["beurre_arachide"]), catalogue)).toBeNull();
  });
});
