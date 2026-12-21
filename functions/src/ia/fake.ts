import type { AiProvider, AiRequest, AiTask } from "./provider.js";

/** Fixed answers for the emulator and the tests. Never used on a real project. */
const DEFAULTS: Record<AiTask, (request: AiRequest) => unknown> = {
  analyse_photo: () => ({
    ingredients: [
      { id: "tomate", confiance: 0.95 }, { id: "oignon", confiance: 0.9 }, { id: "poulet_cuisses", confiance: 0.8 },
      { id: "petits_pois", confiance: 0.7 }, { id: "steak_de_licorne", confiance: 0.99 },
    ],
    horsListe: 1,
  }),
  structurer_recette: () => ({
    titre: "Recette de démonstration", portionsDeBase: null, temps: 45, niveau: "facile", fonctionsRequises: ["mijoter"],
    ingredients: [{ id: "oignon", quantite: 2, unite: "unite", optionnel: false }],
    etapes: [{ texte: "Émince les oignons.", minuteur: null }], nonReconnus: ["feuilles de baobab"],
  }),
  reconnaitre_appareil: (request) => ({
    reconnu: true, catalogueId: null, nom: (request.content ?? "Gaufrier").slice(0, 40), type: "cuisson", fonctions: ["griller"],
  }),
  interpreter_reponse: () => ({ ids: [] }),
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
