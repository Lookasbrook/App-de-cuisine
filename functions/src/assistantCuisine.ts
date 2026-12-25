import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { parseInlineImage } from "./analyserPhoto.js";
import { CALLABLE, asObject, database, fail, requireUid } from "./common.js";
import { aiProvider, aiSecrets } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { COOKING_FUNCTIONS, ZONES, isOneOf, loadAppliances, strings, type Appliance, type Zone } from "./model.js";
import { photoBucket, requireOwnPhoto, withPhoto, type Bucket } from "./photos.js";
import { interpretAnswerPrompt, recognizeAppliancePrompt } from "./prompts/index.js";
import { withQuota } from "./quota.js";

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

/** The person's language, chosen on the app's first screen. */
export type Lang = "fr" | "en";
const LANGS = ["fr", "en"] as const;
/** French text and its English translation side by side. */
const tr = (lang: Lang, fr: string, en: string) => (lang === "en" ? en : fr);
const nameOf = (a: Appliance, lang: Lang) => (lang === "en" && a.nom_en ? a.nom_en : a.nom);

const typeChoices = (lang: Lang): Choice[] => [
  { id: "studio", libelle: "Studio" }, { id: "en_l", libelle: tr(lang, "Cuisine en L", "L-shaped kitchen") },
  { id: "ilot", libelle: tr(lang, "Avec îlot", "With an island") }, { id: "partagee", libelle: tr(lang, "Cuisine partagée", "Shared kitchen") },
];
const ZONE_LABELS: Record<Lang, Record<Zone, string>> = {
  fr: { frigo: "Frigo", congelateur: "Congélateur", garde_manger: "Garde-manger", epices: "Épices" },
  en: { frigo: "Fridge", congelateur: "Freezer", garde_manger: "Pantry", epices: "Spices" },
};
const REQUIRED_ZONES: Zone[] = ["frigo", "garde_manger"];
const ZONES_BY_TYPE: Record<KitchenType, Zone[]> = {
  studio: ["frigo", "garde_manger", "epices"],
  en_l: [...ZONES],
  ilot: [...ZONES],
  partagee: ["frigo", "garde_manger"],
};
const OTHER_ID = "autre";
const NONE_ID = "aucun";
const other = (lang: Lang): Choice => ({ id: OTHER_ID, libelle: tr(lang, "Autre appareil", "Another appliance") });
const none = (lang: Lang): Choice => ({ id: NONE_ID, libelle: tr(lang, "Rien de tout ça", "None of these") });
const yesNo = (lang: Lang): Choice[] => [{ id: "oui", libelle: tr(lang, "Oui", "Yes") }, { id: "non", libelle: tr(lang, "Non", "No") }];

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
  // An appliance the admin has since put in the catalogue (`ajouterAppareil`) is the catalogue's now: it is never listed twice.
  const byName = new Map<string, string>();
  for (const a of catalogue) for (const name of [a.nom, a.nom_en]) if (name) byName.set(normalize(name), a.id);
  const all = (Array.isArray(raw.appareilsPerso) ? raw.appareilsPerso : [])
    .map(cleanAppliance).filter((a): a is Appliance => a !== null).slice(0, 20);
  const adopted = new Map(all.flatMap((a) => (byName.has(normalize(a.nom)) ? [[a.id, byName.get(normalize(a.nom))!] as const] : [])));
  const custom = all.filter((a) => !adopted.has(a.id));
  const known = new Set([...catalogue, ...custom].map((a) => a.id));
  return {
    typeCuisine: isOneOf(KITCHEN_TYPES, raw.typeCuisine) ? raw.typeCuisine : null,
    equipement: [...new Set(strings(raw.equipement).map((id) => adopted.get(id) ?? id))].filter((id) => known.has(id)),
    appareilsPerso: custom,
    zones: ZONES.filter((z) => strings(raw.zones).includes(z)),
  };
}

function ask(
  step: Step, installation: Installation, catalogue: Appliance[], proposed: ProposedAppliance | null = null, lang: Lang = "fr",
): AssistantReply {
  const t = (fr: string, en: string) => tr(lang, fr, en);
  const zoneLabels = ZONE_LABELS[lang];
  const reply = (message: string, choix: Choice[], extra: Partial<AssistantReply> = {}): AssistantReply => ({
    etape: step, message, choix, preselection: [], multiple: false, texteLibre: true, photoPermise: false,
    appareilPropose: proposed, installation, ...extra,
  });
  const all = [...catalogue, ...installation.appareilsPerso];
  switch (step) {
    case "equipement":
      return reply(t("Qu'est-ce que tu as comme appareils ?", "What appliances do you have?"), [...all.map((a) => ({ id: a.id, libelle: nameOf(a, lang) })), other(lang), none(lang)], {
        multiple: true, preselection: installation.equipement,
      });
    case "autre_appareil":
      return reply(t("Quel est cet appareil ? Écris son nom ou prends-le en photo.", "What is this appliance? Type its name or take a photo of it."), [{ id: "passer", libelle: t("Passer", "Skip") }], { photoPermise: true });
    case "confirmer_appareil":
      return reply(
        t(`C'est bien ça : ${proposed ? nameOf(proposed, lang) : "cet appareil"} ?`, `Is it this: ${proposed ? nameOf(proposed, lang) : "this appliance"}?`),
        yesNo(lang),
      );
    case "encore_appareil":
      return reply(t("C'est noté. Un autre appareil à ajouter ?", "Got it. Another appliance to add?"), yesNo(lang));
    case "zones":
      return reply(t("Où ranges-tu ta nourriture ? Le frigo et le garde-manger sont toujours là.", "Where do you keep your food? The fridge and the pantry are always there."), ZONES.map((z) => ({ id: z, libelle: zoneLabels[z] })), {
        multiple: true, preselection: installation.zones,
      });
    case "verification": {
      const names = installation.equipement.map((id) => {
        const appliance = all.find((a) => a.id === id);
        return appliance ? nameOf(appliance, lang) : id;
      });
      const type = typeChoices(lang).find((c) => c.id === installation.typeCuisine)?.libelle ?? "";
      const zones = installation.zones.map((z) => zoneLabels[z]).join(", ");
      return reply(
        t(
          `Voici ta cuisine. Type : ${type}. Appareils : ${names.join(", ") || "aucun"}. Zones : ${zones}. J'enregistre ?`,
          `Here is your kitchen. Type: ${type}. Appliances: ${names.join(", ") || "none"}. Storage: ${zones}. Shall I save it?`,
        ),
        [{ id: "oui", libelle: t("Oui, enregistre", "Yes, save it") }, { id: "recommencer", libelle: t("Recommencer", "Start over") }],
      );
    }
    case "contenu":
      return reply(t("Ta cuisine est prête. Comment veux-tu la remplir ?", "Your kitchen is ready. How do you want to fill it?"), [
        { id: "photo", libelle: t("Prendre une photo", "Take a photo") }, { id: "liste", libelle: t("Cocher une liste", "Check a list") },
        { id: "plus_tard", libelle: t("Plus tard", "Later") },
      ]);
    default:
      return { ...reply(t("Comment est ta cuisine ?", "What is your kitchen like?"), typeChoices(lang), {
        preselection: installation.typeCuisine ? [installation.typeCuisine] : [],
      }), etape: "type_cuisine" };
  }
}

const FILLERS = new Set([
  "j", "ai", "un", "une", "le", "la", "l", "les", "des", "du", "mon", "ma", "mes",
  "i", "have", "a", "an", "the", "my", "some",
]);

/** Matches labels without AI: each part of "un four et un mixeur" must name one choice. */
export function matchLabels(text: string, choices: Choice[]): string[] {
  const parts = text.split(/,|;|\+|\bet\b|\band\b/i).map(normalize).filter(Boolean);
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
  const lang: Lang = isOneOf(LANGS, input.langue) ? input.langue : "fr";
  const t = (fr: string, en: string) => tr(lang, fr, en);
  const answer = asObject(input.reponse ?? {});
  const text = typeof answer.texte === "string" ? answer.texte.trim() : "";
  if (text.length > 200) throw fail("entree_invalide", t("Réponse trop longue.", "Answer too long."));
  const catalogue = await loadAppliances(deps.db);
  const installation = cleanInstallation(input.installation, catalogue);
  const proposed = catalogue.find((a) => a.id === (input.appareilPropose as Appliance | null)?.id) ?? cleanAppliance(input.appareilPropose);
  if (step === "debut" || step === "fin") return ask("type_cuisine", installation, catalogue, null, lang);

  const question = ask(step, installation, catalogue, proposed, lang);
  const again = (reason: string): AssistantReply => ({ ...question, message: `${reason} ${question.message}` });
  const allowed = new Set(question.choix.map((c) => c.id));
  let selected = [...new Set(strings(answer.choix))].filter((id) => allowed.has(id));

  if (step === "autre_appareil" && selected.length === 0) {
    const photoPath = answer.photoPath == null ? null : requireOwnPhoto(answer.photoPath, uid);
    const inline = answer.image == null ? undefined : parseInlineImage(answer.image);
    if (!text && !photoPath && !inline) return again(t("Il me faut un nom ou une photo.", "I need a name or a photo."));
    const known = catalogue.find((a) => [a.nom, a.nom_en].some((n) => n !== undefined && normalize(n) === normalize(text)));
    if (known && !photoPath && !inline) return ask("confirmer_appareil", installation, catalogue, known, lang);
    const recognize = (image?: { mimeType: string; base64: string }) => withQuota(deps.db, uid, "assistantCuisine", () =>
      askAi(
        deps.ai(),
        {
          task: "reconnaitre_appareil", instructions: recognizeAppliancePrompt(catalogue), schema: APPLIANCE_SCHEMA,
          ...(text ? { content: text } : {}), ...(image ? { image } : {}),
        },
        (value) => parseAppliance(value, catalogue),
      ));
    const appliance = photoPath ? await withPhoto(deps.bucket(), photoPath, recognize) : await recognize(inline);
    return appliance ? ask("confirmer_appareil", installation, catalogue, appliance, lang) : again(t("Je n'ai pas reconnu d'appareil de cuisine.", "I didn't recognize a kitchen appliance."));
  }

  if (selected.length === 0 && text) {
    selected = matchLabels(text, question.choix);
    if (selected.length === 0) {
      selected = await withQuota(deps.db, uid, "assistantCuisine", () => askAi(
        deps.ai(),
        {
          task: "interpreter_reponse", instructions: interpretAnswerPrompt(question.message, question.choix),
          content: `<reponse>${text}</reponse>`,
          schema: { type: "object", properties: { ids: { type: "array", items: { type: "string", enum: [...allowed] } } }, required: ["ids"] },
        },
        (value) => strings((value as { ids?: unknown }).ids).filter((id) => allowed.has(id)),
      ));
    }
  }
  if (selected.length === 0) return again(text ? t("Je n'ai pas compris.", "I didn't understand.") : t("Choisis une réponse.", "Choose an answer."));
  if (!question.multiple) selected = selected.slice(0, 1);
  const first = selected[0]!;

  switch (step) {
    case "type_cuisine": {
      const type = first as KitchenType;
      const zones = installation.typeCuisine === type && installation.zones.length > 0 ? installation.zones : ZONES_BY_TYPE[type];
      return ask("equipement", { ...installation, typeCuisine: type, zones }, catalogue, null, lang);
    }
    case "equipement": {
      const next = { ...installation, equipement: selected.filter((id) => id !== OTHER_ID && id !== NONE_ID) };
      return ask(selected.includes(OTHER_ID) ? "autre_appareil" : "zones", next, catalogue, null, lang);
    }
    case "autre_appareil":
      return ask("zones", installation, catalogue, null, lang);
    case "confirmer_appareil": {
      if (first !== "oui" || !proposed) return ask("autre_appareil", installation, catalogue, null, lang);
      const isCustom = !catalogue.some((a) => a.id === proposed.id);
      const next = {
        ...installation,
        equipement: [...new Set([...installation.equipement, proposed.id])],
        appareilsPerso: isCustom
          ? [...installation.appareilsPerso.filter((a) => a.id !== proposed.id), proposed].slice(-20)
          : installation.appareilsPerso,
      };
      return ask("encore_appareil", next, catalogue, null, lang);
    }
    case "encore_appareil":
      return ask(first === "oui" ? "autre_appareil" : "zones", installation, catalogue, null, lang);
    case "zones": {
      const zones = ZONES.filter((z) => selected.includes(z) || REQUIRED_ZONES.includes(z));
      const next = { ...installation, zones };
      return next.typeCuisine ? ask("verification", next, catalogue, null, lang) : ask("type_cuisine", next, catalogue, null, lang);
    }
    case "verification":
      return ask(first === "oui" ? "contenu" : "type_cuisine", installation, catalogue, null, lang);
    default:
      return { ...question, etape: "fin", message: t("C'est parti.", "Let's go."), choix: question.choix.filter((c) => c.id === first) };
  }
}

export const assistantCuisine = onCall(
  { ...CALLABLE, secrets: aiSecrets, timeoutSeconds: 90, memory: "512MiB", maxInstances: 10 },
  (request) => {
    const uid = requireUid(request);
    return assistantTurn({ db: database(), bucket: photoBucket, ai: aiProvider }, uid, request.data);
  },
);
