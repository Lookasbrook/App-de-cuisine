import { demoChat, type ChatContent } from "./demoChat.js";
import type { AiProvider, AiRequest, AiTask } from "./provider.js";

/** Fixed answers for the emulator and the tests. Never used on a real project. */
const DEFAULTS: Record<AiTask, (request: AiRequest) => unknown> = {
  analyse_photo: (request) => (request.demoContent as { mode?: string } | undefined)?.mode === "facture" ? {
    ingredients: [
      { vu: "LAIT 2% 2L", id: "lait", confiance: 0.97 }, { vu: "TOMATES ROMA", id: "tomate", confiance: 0.95 }, { vu: "OIGN JAU 3LB", id: "oignon", confiance: 0.92 },
      { vu: "POUL CUISSES", id: "poulet_cuisses", confiance: 0.9 }, { vu: "BEURRE ARACH", id: "beurre_arachide", confiance: 0.85 },
    ],
    horsListe: 2, qualite: "bonne",
  } : {
    ingredients: [
      { id: "tomate", confiance: 0.95 }, { id: "oignon", confiance: 0.9 }, { id: "poulet_cuisses", confiance: 0.8 },
      { id: "petits_pois", confiance: 0.7 }, { id: "steak_de_licorne", confiance: 0.99 },
    ],
    horsListe: 1, qualite: "bonne",
  },
  structurer_recette: () => ({
    titre: "Recette de démonstration", portionsDeBase: null, temps: 45, niveau: "facile", fonctionsRequises: ["mijoter"],
    ingredients: [{ id: "oignon", quantite: 2, unite: "unite", optionnel: false }],
    etapes: [{ texte: "Émince les oignons.", minuteur: null }], nonReconnus: ["feuilles de baobab"],
  }),
  reconnaitre_appareil: (request) => ({
    reconnu: true, catalogueId: null, nom: (request.content ?? "Gaufrier").slice(0, 40), type: "cuisson", fonctions: ["griller"],
  }),
  interpreter_reponse: () => ({ ids: [] }),
  // Answers from the cooks' notes first, then from the current step: enough to show the agent learning in the emulator.
  repondre_question: (request) => {
    const data = JSON.parse(request.content ?? "{}") as {
      etapes?: { texte: string; minuteur?: number | null }[]; notes?: { id: string; texte: string; etape: number | null }[]; etapeCourante?: number | null;
      question?: string; astuce?: string | null; ingredients?: { nom: string; substituts: { nom: string }[] }[];
    };
    const en = request.instructions.includes("en anglais");
    if (!data.notes?.length && /rempla|substitu|replace|swap/i.test(data.question ?? "")) {
      const swaps = (data.ingredients ?? []).filter((i) => i.substituts.length > 0).slice(0, 3).map((i) => `${i.nom} → ${i.substituts.map((s) => s.nom).join(en ? " or " : " ou ")}`);
      if (swaps.length > 0) return { reponse: `${en ? "Possible swaps" : "Remplacements possibles"} : ${swaps.join(" ; ")}.`, etape: null, horsFiche: false, notesUtilisees: [] };
    }
    const index = data.etapeCourante ?? null;
    const asks = (pattern: RegExp) => pattern.test(data.question ?? "");
    if (!data.notes?.length && data.astuce && asks(/avance|conserv|se garde|\brestes\b|congel|la veille|ahead|\bkeeps?\b|leftover|freez/i)) return { reponse: data.astuce, etape: null, horsFiche: false, notesUtilisees: [] };
    if (asks(/minut(eur|erie)|chrono|timer/i)) {
      const said = Number(/(\d+)\s*min/i.exec(data.question ?? "")?.[1] ?? 0) * 60;
      const minuteur = said || (index === null ? 0 : data.etapes?.[index]?.minuteur ?? 0);
      if (minuteur > 0) return { reponse: en ? "Tap the button to start the timer." : "Touche le bouton pour lancer le minuteur.", etape: index, horsFiche: false, notesUtilisees: [], minuteur };
    }
    if (index !== null && asks(/suivante|next step/i) && data.etapes?.[index + 1]) {
      return { reponse: data.etapes[index + 1]!.texte, etape: index + 1, horsFiche: false, notesUtilisees: [] };
    }
    const note = data.notes?.[0];
    if (note) return { reponse: note.texte, etape: note.etape, horsFiche: false, notesUtilisees: [note.id] };
    const step = index === null ? undefined : data.etapes?.[index];
    if (!step) return { reponse: "La fiche ne le dit pas. Demande à la cuisinière avec « Signaler une erreur ».", etape: null, horsFiche: true, notesUtilisees: [] };
    return { reponse: `D'après l'étape ${index! + 1} : ${step.texte}`, etape: index, horsFiche: false, notesUtilisees: [] };
  },
  discuter: (request) => demoChat((request.demoContent ?? JSON.parse(request.content ?? "{}")) as ChatContent),
  juger_reponse: (request) => {
    const data = JSON.parse(request.content ?? "{}") as { attendu?: string; obtenu?: string };
    const simple = (t?: string) => (t ?? "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();
    const conforme = simple(data.obtenu).includes(simple(data.attendu));
    return { conforme, raison: conforme ? "La réponse reprend l'attendu." : "La réponse ne reprend pas l'attendu." };
  },
  interviewer_cuisiniere: (request) => {
    const data = JSON.parse(request.content ?? "{}") as {
      rubrique?: string; questionCourante?: string | null; reponse?: string | null; ingredients?: { nom: string }[]; historique?: { question: string }[];
    };
    const questionsByTopic: Record<string, string[]> = {
      ingredients: [
        "Y a-t-il un ingrédient difficile à trouver au Québec, et par quoi conseilles-tu de le remplacer ?",
        "Certains ingrédients doivent-ils être préparés d’une façon particulière (taille de coupe, température) ?",
      ],
      cuisson: [
        "Comment sait-on visuellement ou à l’odeur que la cuisson est exactement à point ?",
        "À quel niveau de feu faut-il cuire pour éviter que le plat accroche ou sèche ?",
      ],
      assaisonnement: [
        "Quel est le moment exact pour ajuster le sel, les épices ou le piment ?",
        "Y a-t-il un geste ou un secret d’assaisonnement qui fait toute la différence ?",
      ],
      conservation: [
        "Combien de temps ce plat se garde-t-il au réfrigérateur, et comment bien le réchauffer ?",
        "Avec quels accompagnements traditionnels ou simples conseilles-tu de le servir ?",
      ],
    };
    const pool = questionsByTopic[data.rubrique ?? "cuisson"] ?? questionsByTopic.cuisson ?? [];
    const asked = new Set((data.historique ?? []).map((h) => h.question));
    if (data.questionCourante) asked.add(data.questionCourante);
    const nextQuestion = pool.find((q) => !asked.has(q)) ?? "";
    const answer = (data.reponse ?? "").trim();
    const ingredientNames = (data.ingredients ?? []).map((i) => i.nom.toLowerCase());
    if (answer && /arachide|cacahu[eè]te|noix/i.test(answer) && !ingredientNames.some((n) => /arachide|noix/i.test(n))) {
      return {
        question: nextQuestion,
        noteProposee: null,
        etape: null,
        modifierRecette: true,
        raisonModification: "Tu mentionnes un ingrédient absent de la liste de la recette. Ajoute-le directement dans la fiche pour que le filtre d’allergies reste fiable.",
      };
    }
    return {
      question: nextQuestion,
      noteProposee: answer ? answer.slice(0, 400) : null,
      etape: null,
      modifierRecette: false,
      raisonModification: null,
    };
  },
};

export class FakeProvider implements AiProvider {
  readonly requests: AiRequest[] = [];

  constructor(private readonly answers: Partial<Record<AiTask, unknown[]>> = {}) {}

  async generate(request: AiRequest): Promise<string> {
    this.requests.push(request);
    const queue = this.answers[request.task];
    const answer = queue?.length ? queue.shift() : DEFAULTS[request.task](request);
    if (answer instanceof Error) throw answer;
    return typeof answer === "string" ? answer : JSON.stringify(answer);
  }
}
