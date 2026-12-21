import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asObject, database, fail, requireUid } from "./common.js";
import { aiProvider, aiSecrets } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { COOKING_FUNCTIONS, ZONES, isOneOf, loadAppliances, strings, type Appliance, type Zone } from "./model.js";
import { photoBucket, requireOwnPhoto, withPhoto, type Bucket } from "./photos.js";
import { interpretAnswerPrompt, recognizeAppliancePrompt } from "./prompts/index.js";
import { consumeQuota } from "./quota.js";

const STEPS = [
  "debut", "type_cuisine", "equipement", "autre_appareil", "confirmer_appareil",
  "encore_appareil", "zones", "verification", "contenu", "fin",
] as const;
export type Step = (typeof STEPS)[number];
const KITCHEN_TYPES = ["studio", "en_l", "ilot", "partagee"] as const;
type KitchenType = (typeof KITCHEN_TYPES)[number];

export interface Choice {
  id: string;
  libelle: string;
}
export interface Installation {
  typeCuisine: KitchenType | null;
  equipement: string[];
  appareilsPerso: Appliance[];
  zones: Zone[];
}
/** `id` is a catalogue id or a `perso_…` id. */
export type ProposedAppliance = Appliance;

export interface AssistantReply {
  etape: Step;
  message: string;
  choix: Choice[];
  preselection: string[];
  multiple: boolean;
  texteLibre: boolean;
  photoPermise: boolean;
  appareilPropose: ProposedAppliance | null;
  installation: Installation;
}

const TYPE_CHOICES: Choice[] = [
  { id: "studio", libelle: "Studio" }, { id: "en_l", libelle: "Cuisine en L" },
  { id: "ilot", libelle: "Avec îlot" }, { id: "partagee", libelle: "Cuisine partagée" },
];
const ZONE_LABELS: Record<Zone, string> = {
  frigo: "Frigo", congelateur: "Congélateur", garde_manger: "Garde-manger", epices: "Épices",
};
const REQUIRED_ZONES: Zone[] = ["frigo", "garde_manger"];
const ZONES_BY_TYPE: Record<KitchenType, Zone[]> = {
  studio: ["frigo", "garde_manger", "epices"],
  en_l: [...ZONES],
  ilot: [...ZONES],
  partagee: ["frigo", "garde_manger"],
};
const OTHER: Choice = { id: "autre", libelle: "Autre appareil" };
const NONE: Choice = { id: "aucun", libelle: "Rien de tout ça" };
const YES_NO: Choice[] = [{ id: "oui", libelle: "Oui" }, { id: "non", libelle: "Non" }];

export const normalize = (text: string) =>
  text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();

function cleanAppliance(value: unknown): Appliance | null {
  const raw = value as Partial<Appliance> | null;
  const nom = typeof raw?.nom === "string" ? raw.nom.trim().slice(0, 40) : "";
  if (!raw || !nom || typeof raw.id !== "string" || !/^perso_[a-z0-9_]{1,40}$/.test(raw.id)) return null;
  return {
    id: raw.id, nom, type: raw.type === "preparation" ? "preparation" : "cuisson",
    fonctions: strings(raw.fonctions).filter((f) => isOneOf(COOKING_FUNCTIONS, f)),
  };
}

/** The client holds the state, so every turn starts by checking it. */
export function cleanInstallation(value: unknown, catalogue: Appliance[]): Installation {
  const raw = (typeof value === "object" && value !== null ? value : {}) as Record<string, unknown>;
  const custom = (Array.isArray(raw.appareilsPerso) ? raw.appareilsPerso : [])
    .map(cleanAppliance).filter((a): a is Appliance => a !== null).slice(0, 20);
  const known = new Set([...catalogue, ...custom].map((a) => a.id));
  return {
    typeCuisine: isOneOf(KITCHEN_TYPES, raw.typeCuisine) ? raw.typeCuisine : null,
    equipement: [...new Set(strings(raw.equipement))].filter((id) => known.has(id)),
    appareilsPerso: custom,
    zones: ZONES.filter((z) => strings(raw.zones).includes(z)),
  };
}

function ask(step: Step, installation: Installation, catalogue: Appliance[], proposed: ProposedAppliance | null = null): AssistantReply {
  const reply = (message: string, choix: Choice[], extra: Partial<AssistantReply> = {}): AssistantReply => ({
    etape: step, message, choix, preselection: [], multiple: false, texteLibre: true, photoPermise: false,
    appareilPropose: proposed, installation, ...extra,
  });
  const all = [...catalogue, ...installation.appareilsPerso];
  switch (step) {
    case "equipement":
      return reply("Qu'est-ce que tu as comme appareils ?", [...all.map((a) => ({ id: a.id, libelle: a.nom })), OTHER, NONE], {
        multiple: true, preselection: installation.equipement,
      });
    case "autre_appareil":
      return reply("Quel est cet appareil ? Écris son nom ou prends-le en photo.", [{ id: "passer", libelle: "Passer" }], { photoPermise: true });
    case "confirmer_appareil":
      return reply(`C'est bien ça : ${proposed?.nom ?? "cet appareil"} ?`, YES_NO);
    case "encore_appareil":
      return reply("C'est noté. Un autre appareil à ajouter ?", YES_NO);
    case "zones":
      return reply("Où ranges-tu ta nourriture ? Le frigo et le garde-manger sont toujours là.", ZONES.map((z) => ({ id: z, libelle: ZONE_LABELS[z] })), {
        multiple: true, preselection: installation.zones,
      });
    case "verification": {
      const names = installation.equipement.map((id) => all.find((a) => a.id === id)?.nom ?? id);
      const type = TYPE_CHOICES.find((c) => c.id === installation.typeCuisine)?.libelle ?? "";
      return reply(
        `Voici ta cuisine. Type : ${type}. Appareils : ${names.join(", ") || "aucun"}. Zones : ${installation.zones.map((z) => ZONE_LABELS[z]).join(", ")}. J'enregistre ?`,
        [{ id: "oui", libelle: "Oui, enregistre" }, { id: "recommencer", libelle: "Recommencer" }],
      );
    }
    case "contenu":
      return reply("Ta cuisine est prête. Comment veux-tu la remplir ?", [
        { id: "photo", libelle: "Prendre une photo" }, { id: "liste", libelle: "Cocher une liste" }, { id: "plus_tard", libelle: "Plus tard" },
      ]);
    default:
      return { ...reply("Comment est ta cuisine ?", TYPE_CHOICES, {
        preselection: installation.typeCuisine ? [installation.typeCuisine] : [],
      }), etape: "type_cuisine" };
  }
}

const FILLERS = new Set(["j", "ai", "un", "une", "le", "la", "l", "les", "des", "du", "mon", "ma", "mes"]);

/** Matches labels without AI: each part of "un four et un mixeur" must name one choice. */
export function matchLabels(text: string, choices: Choice[]): string[] {
  const parts = text.split(/,|;|\+|\bet\b/i).map(normalize).filter(Boolean);
  const found = parts.map((part) => {
    const words = part.split(" ");
    while (words.length > 1 && FILLERS.has(words[0]!)) words.shift();
    return choices.find((c) => normalize(c.libelle) === words.join(" "))?.id;
  });
  return found.every((id) => id !== undefined) ? [...new Set(found as string[])] : [];
}

interface Deps {
  db: Firestore;
  bucket: () => Bucket;
  ai: () => AiProvider;
}

const APPLIANCE_SCHEMA = {
  type: "object",
  properties: {
    reconnu: { type: "boolean" },
    catalogueId: { type: ["string", "null"] },
    nom: { type: ["string", "null"] },
    type: { type: "string", enum: ["cuisson", "preparation"] },
    fonctions: { type: "array", items: { type: "string", enum: [...COOKING_FUNCTIONS] } },
  },
  required: ["reconnu", "catalogueId", "nom", "type", "fonctions"],
};

export function parseAppliance(answer: unknown, catalogue: Appliance[]): ProposedAppliance | null {
  const raw = answer as Record<string, unknown>;
  if (typeof raw?.reconnu !== "boolean") throw new Error("réponse invalide");
  if (!raw.reconnu) return null;
  const known = catalogue.find((a) => a.id === raw.catalogueId);
  if (known) return known;
  const slug = typeof raw.nom === "string" ? normalize(raw.nom.slice(0, 40)).replaceAll(" ", "_") : "";
  return slug ? cleanAppliance({ ...raw, id: `perso_${slug}` }) : null;
}

export async function assistantTurn(deps: Deps, uid: string, data: unknown): Promise<AssistantReply> {
  const input = asObject(data);
  const step = input.etape;
  if (!isOneOf(STEPS, step)) throw fail("entree_invalide", "Étape inconnue.");
  const answer = asObject(input.reponse ?? {});
  const text = typeof answer.texte === "string" ? answer.texte.trim() : "";
  if (text.length > 200) throw fail("entree_invalide", "Réponse trop longue.");
  const catalogue = await loadAppliances(deps.db);
  const installation = cleanInstallation(input.installation, catalogue);
  const proposed = catalogue.find((a) => a.id === (input.appareilPropose as Appliance | null)?.id) ?? cleanAppliance(input.appareilPropose);
  if (step === "debut" || step === "fin") return ask("type_cuisine", installation, catalogue);

  const question = ask(step, installation, catalogue, proposed);
  const again = (reason: string): AssistantReply => ({ ...question, message: `${reason} ${question.message}` });
  const allowed = new Set(question.choix.map((c) => c.id));
  let selected = [...new Set(strings(answer.choix))].filter((id) => allowed.has(id));

  if (step === "autre_appareil" && selected.length === 0) {
    const photoPath = answer.photoPath == null ? null : requireOwnPhoto(answer.photoPath, uid);
    if (!text && !photoPath) return again("Il me faut un nom ou une photo.");
    const known = catalogue.find((a) => normalize(a.nom) === normalize(text));
    if (known && !photoPath) return ask("confirmer_appareil", installation, catalogue, known);
    const recognize = async (image?: { mimeType: string; base64: string }) => {
      await consumeQuota(deps.db, uid, "assistantCuisine");
      return askAi(
        deps.ai(),
        {
          task: "reconnaitre_appareil", instructions: recognizeAppliancePrompt(catalogue), schema: APPLIANCE_SCHEMA,
          ...(text ? { content: text } : {}), ...(image ? { image } : {}),
        },
        (value) => parseAppliance(value, catalogue),
      );
    };
    const appliance = photoPath ? await withPhoto(deps.bucket(), photoPath, recognize) : await recognize();
    return appliance ? ask("confirmer_appareil", installation, catalogue, appliance) : again("Je n'ai pas reconnu d'appareil de cuisine.");
  }

  if (selected.length === 0 && text) {
    selected = matchLabels(text, question.choix);
    if (selected.length === 0) {
      await consumeQuota(deps.db, uid, "assistantCuisine");
      selected = await askAi(
        deps.ai(),
        {
          task: "interpreter_reponse", instructions: interpretAnswerPrompt(question.message, question.choix),
          content: `<reponse>${text}</reponse>`,
          schema: { type: "object", properties: { ids: { type: "array", items: { type: "string", enum: [...allowed] } } }, required: ["ids"] },
        },
        (value) => strings((value as { ids?: unknown }).ids).filter((id) => allowed.has(id)),
      );
    }
  }
  if (selected.length === 0) return again(text ? "Je n'ai pas compris." : "Choisis une réponse.");
  if (!question.multiple) selected = selected.slice(0, 1);
  const first = selected[0]!;

  switch (step) {
    case "type_cuisine": {
      const type = first as KitchenType;
      const zones = installation.typeCuisine === type && installation.zones.length > 0 ? installation.zones : ZONES_BY_TYPE[type];
      return ask("equipement", { ...installation, typeCuisine: type, zones }, catalogue);
    }
    case "equipement": {
      const next = { ...installation, equipement: selected.filter((id) => id !== OTHER.id && id !== NONE.id) };
      return ask(selected.includes(OTHER.id) ? "autre_appareil" : "zones", next, catalogue);
    }
    case "autre_appareil":
      return ask("zones", installation, catalogue);
    case "confirmer_appareil": {
      if (first !== "oui" || !proposed) return ask("autre_appareil", installation, catalogue);
      const isCustom = !catalogue.some((a) => a.id === proposed.id);
      const next = {
        ...installation,
        equipement: [...new Set([...installation.equipement, proposed.id])],
        appareilsPerso: isCustom
          ? [...installation.appareilsPerso.filter((a) => a.id !== proposed.id), proposed].slice(-20)
          : installation.appareilsPerso,
      };
      return ask("encore_appareil", next, catalogue);
    }
    case "encore_appareil":
      return ask(first === "oui" ? "autre_appareil" : "zones", installation, catalogue);
    case "zones": {
      const zones = ZONES.filter((z) => selected.includes(z) || REQUIRED_ZONES.includes(z));
      const next = { ...installation, zones };
      return next.typeCuisine ? ask("verification", next, catalogue) : ask("type_cuisine", next, catalogue);
    }
    case "verification":
      return ask(first === "oui" ? "contenu" : "type_cuisine", installation, catalogue);
    default:
      return { ...question, etape: "fin", message: "C'est parti.", choix: question.choix.filter((c) => c.id === first) };
  }
}

export const assistantCuisine = onCall(
  { region: REGION, secrets: aiSecrets, timeoutSeconds: 90, memory: "512MiB", maxInstances: 10 },
  (request) => {
    const uid = requireUid(request);
    return assistantTurn({ db: database(), bucket: photoBucket, ai: aiProvider }, uid, request.data);
  },
);
