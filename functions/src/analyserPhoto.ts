import type { Firestore } from "firebase-admin/firestore";
import { onCall } from "firebase-functions/v2/https";
import { REGION, asObject, database, requireUid } from "./common.js";
import { aiProvider, aiSecrets } from "./ia/config.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { loadIngredients, type Ingredient, type Zone } from "./model.js";
import { photoBucket, requireOwnPhoto, withPhoto, type Bucket } from "./photos.js";
import { PROMPT_VERSION, analysePhotoPrompt } from "./prompts/index.js";
import { consumeQuota } from "./quota.js";

const MIN_CONFIDENCE = 0.3;

export interface PhotoResult {
  ingredients: { ingredientId: string; zone: Zone; confiance: number }[];
  ignores: number;
}

export const PHOTO_SCHEMA = {
  type: "object",
  properties: {
    ingredients: {
      type: "array",
      items: {
        type: "object",
        properties: { id: { type: "string" }, confiance: { type: "number" } },
        required: ["id", "confiance"],
      },
    },
    horsListe: { type: "integer" },
  },
  required: ["ingredients", "horsListe"],
};

/** The closed list is enforced here, whatever the model answers. */
export function filterPhotoAnswer(answer: unknown, list: Map<string, Ingredient>): PhotoResult {
  const { ingredients, horsListe } = answer as { ingredients?: unknown; horsListe?: unknown };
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
  };
}

export async function analysePhoto(
  deps: { db: Firestore; bucket: Bucket; ai: () => AiProvider }, uid: string, data: unknown,
): Promise<PhotoResult> {
  const path = requireOwnPhoto(asObject(data).photoPath, uid);
  return withPhoto(deps.bucket, path, async (image) => {
    await consumeQuota(deps.db, uid, "analyserPhoto");
    const list = await loadIngredients(deps.db);
    const started = Date.now();
    const result = await askAi(
      deps.ai(),
      { task: "analyse_photo", instructions: analysePhotoPrompt(list.values()), image, schema: PHOTO_SCHEMA },
      (answer) => filterPhotoAnswer(answer, list),
    );
    console.info("photo_analysee", {
      version: PROMPT_VERSION, ms: Date.now() - started, trouves: result.ingredients.length, ignores: result.ignores,
    });
    return result;
  });
}

export const analyserPhoto = onCall(
  { region: REGION, secrets: aiSecrets, timeoutSeconds: 90, memory: "512MiB", maxInstances: 10 },
  (request) => {
    const uid = requireUid(request);
    return analysePhoto({ db: database(), bucket: photoBucket(), ai: aiProvider }, uid, request.data);
  },
);
