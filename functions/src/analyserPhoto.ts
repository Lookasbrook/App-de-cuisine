import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { CALLABLE, asObject, database, fail, requireUid } from "./common.js";
import { aiProvider, aiSecrets, usesDemoAi } from "./ia/config.js";
import { askAi, type AiProvider, type AiRequest } from "./ia/provider.js";
import { isOneOf, loadIngredients, type Ingredient, type Zone } from "./model.js";
import { photoBucket, requireOwnPhoto, withPhoto, type Bucket } from "./photos.js";
import { PROMPT_VERSION, analysePhotoPrompt, receiptPhotoPrompt } from "./prompts/index.js";
import { withQuota } from "./quota.js";

const MIN_CONFIDENCE = 0.3;

const TROUBLES = ["sombre", "floue", "sans_aliment"] as const;
export type PhotoTrouble = (typeof TROUBLES)[number];

/** What the picture shows: the food itself, or the receipt of a grocery run. */
const MODES = ["aliments", "facture"] as const;
export type PhotoMode = (typeof MODES)[number];

/** Versions of the app from before receipts send no mode. */
export function parsePhotoMode(value: unknown): PhotoMode {
  if (value === undefined) return "aliments";
  if (!isOneOf(MODES, value)) throw fail("entree_invalide", "Demande invalide.");
  return value;
}

export interface PhotoResult {
  ingredients: { ingredientId: string; zone: Zone; confiance: number }[];
  ignores: number;
  /** Only when something spoiled the photo. */
  qualite?: PhotoTrouble;
}

export const PHOTO_SCHEMA = {
  type: "object",
  properties: {
    ingredients: {
      type: "array",
      items: {
        type: "object",
        // What is seen comes before the name: the model describes first, and names what it described.
        properties: { vu: { type: "string" }, id: { type: "string" }, confiance: { type: "number" } },
        required: ["vu", "id", "confiance"],
      },
    },
    horsListe: { type: "integer" },
    qualite: { type: "string", enum: ["bonne", "sombre", "floue", "sans_aliment"] },
  },
  required: ["ingredients", "horsListe", "qualite"],
};

export function photoRequest(mode: PhotoMode, list: Map<string, Ingredient>, image: { mimeType: string; base64: string }): AiRequest {
  const prompt = mode === "facture" ? receiptPhotoPrompt : analysePhotoPrompt;
  return { task: "analyse_photo", instructions: prompt(list.values()), demoContent: { mode }, image, schema: PHOTO_SCHEMA };
}

/** The closed list is enforced here, whatever the model answers. */
export function filterPhotoAnswer(answer: unknown, list: Map<string, Ingredient>): PhotoResult {
  const { ingredients, horsListe, qualite } = answer as { ingredients?: unknown; horsListe?: unknown; qualite?: unknown };
  if (!Array.isArray(ingredients)) throw new Error("réponse sans liste");
  let ignored = typeof horsListe === "number" && horsListe > 0 ? Math.floor(horsListe) : 0;
  const best = new Map<string, number>();
  for (const item of ingredients as ({ id?: unknown; confiance?: unknown } | null)[]) {
    const id = item?.id;
    if (typeof id !== "string" || !list.has(id)) {
      ignored++;
      continue;
    }
    const confidence = typeof item?.confiance === "number" ? Math.min(1, Math.max(0, item.confiance)) : 0;
    if (confidence >= MIN_CONFIDENCE) best.set(id, Math.max(confidence, best.get(id) ?? 0));
  }
  return {
    ingredients: [...best]
      .map(([ingredientId, confiance]) => ({ ingredientId, zone: list.get(ingredientId)!.zoneParDefaut, confiance }))
      .sort((a, b) => b.confiance - a.confiance),
    ignores: ignored,
    // « Aucun aliment » next to a list of foods: the list is what was seen.
    ...(isOneOf(TROUBLES, qualite) && !(qualite === "sans_aliment" && best.size > 0) ? { qualite } : {}),
  };
}

/** Base64 length of a 3 MB image: far above what the app sends (about 200 KB). */
const MAX_BASE64 = 4 * 1024 * 1024;
const SIGNATURES: [string, string][] = [["/9j/", "image/jpeg"], ["iVBORw0KGgo", "image/png"], ["UklGR", "image/webp"]];

/** The photo sent with the call itself: one round trip, and nothing is ever stored. The type is read from the content. */
export function parseInlineImage(value: unknown): { mimeType: string; base64: string } {
  if (typeof value !== "string" || value.length < 16 || value.length > MAX_BASE64 || !/^[A-Za-z0-9+/]+={0,2}$/.test(value)) {
    throw fail("entree_invalide", "Photo illisible. Reprends-la.");
  }
  const mimeType = SIGNATURES.find(([start]) => value.startsWith(start))?.[1];
  if (!mimeType) throw fail("entree_invalide", "Ce format d'image n'est pas pris en charge.");
  return { mimeType, base64: value };
}

export async function analysePhoto(
  deps: { db: Firestore; bucket: () => Bucket; ai: () => AiProvider }, uid: string, data: unknown,
): Promise<PhotoResult> {
  const input = asObject(data);
  const mode = parsePhotoMode(input.mode);
  const analyse = (image: { mimeType: string; base64: string }) => withQuota(deps.db, uid, "analyserPhoto", async () => {
    const started = Date.now();
    const list = await loadIngredients(deps.db);
    const result = await askAi(
      deps.ai(),
      photoRequest(mode, list, image),
      (answer) => filterPhotoAnswer(answer, list),
    );
    console.info("photo_analysee", {
      version: PROMPT_VERSION, mode, ms: Date.now() - started, trouves: result.ingredients.length, ignores: result.ignores,
      doutes: result.ingredients.filter((i) => i.confiance < 0.6).length, qualite: result.qualite ?? "bonne",
    });
    return result;
  });
  if (input.image !== undefined) return analyse(parseInlineImage(input.image));
  // Older versions of the app upload to Storage first.
  return withPhoto(deps.bucket(), requireOwnPhoto(input.photoPath, uid), analyse);
}

export const analyserPhoto = onCall(
  { ...CALLABLE, secrets: aiSecrets, timeoutSeconds: 90, memory: "512MiB", maxInstances: 10 },
  async (request) => {
    const uid = requireUid(request);
    // Sent when the photo screen opens, so that the server is awake by the time the photo is taken.
    if (asObject(request.data).reveil === true) return { ingredients: [], ignores: 0 };
    const result = await analysePhoto({ db: database(), bucket: photoBucket, ai: aiProvider }, uid, request.data);
    // The demo AI never looks at the picture: the app has to say so.
    return { ...result, demo: usesDemoAi() };
  },
);
