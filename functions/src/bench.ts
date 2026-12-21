import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { extname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { PHOTO_SCHEMA, filterPhotoAnswer } from "./analyserPhoto.js";
import { GeminiProvider } from "./ia/gemini.js";
import { askAi } from "./ia/provider.js";
import { PROMPT_VERSION, analysePhotoPrompt } from "./prompts/index.js";
import { seedIngredients } from "./seedData.js";

/** Vision test bench, see banc_essai/LISEZMOI.md. Every photo is one paid call. */
export const TARGET_F1 = 0.8;

export interface PhotoScore {
  photo: string;
  trouves: string[];
  oublies: string[];
  inventes: string[];
}

export function scorePhoto(photo: string, expected: string[], actual: string[]): PhotoScore {
  const [want, got] = [new Set(expected), new Set(actual)];
  return {
    photo,
    trouves: [...got].filter((id) => want.has(id)),
    oublies: [...want].filter((id) => !got.has(id)),
    inventes: [...got].filter((id) => !want.has(id)),
  };
}

/** Counts every ingredient of every photo together. */
export function summarize(scores: PhotoScore[]): { precision: number; rappel: number; f1: number; reussi: boolean } {
  const count = (key: "trouves" | "oublies" | "inventes") => scores.reduce((sum, s) => sum + s[key].length, 0);
  const [found, missed, invented] = [count("trouves"), count("oublies"), count("inventes")];
  const precision = found + invented === 0 ? 0 : found / (found + invented);
  const recall = found + missed === 0 ? 0 : found / (found + missed);
  const f1 = precision + recall === 0 ? 0 : (2 * precision * recall) / (precision + recall);
  return { precision, rappel: recall, f1, reussi: f1 >= TARGET_F1 };
}

export function checkExpected(expected: Record<string, string[]>, known: Set<string>): string[] {
  return Object.entries(expected).flatMap(([photo, ids]) => ids.filter((id) => !known.has(id)).map((id) => `${photo} : « ${id} » n'est pas dans la liste`));
}

const MIME: Record<string, string> = { ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".png": "image/png", ".webp": "image/webp" };

async function main(): Promise<void> {
  const root = fileURLToPath(new URL("../../banc_essai/", import.meta.url));
  const expectedFile = `${root}attendus.json`;
  if (!existsSync(expectedFile)) throw new Error("Crée banc_essai/attendus.json (voir banc_essai/LISEZMOI.md).");
  const expected = JSON.parse(readFileSync(expectedFile, "utf8")) as Record<string, string[]>;
  const list = new Map(seedIngredients().map((i) => [i.id, i]));
  const problems = [
    ...checkExpected(expected, new Set(list.keys())),
    ...Object.keys(expected).filter((p) => !existsSync(`${root}photos/${p}`) || !MIME[extname(p).toLowerCase()]).map((p) => `${p} : photo absente ou format non pris en charge`),
  ];
  if (problems.length > 0) throw new Error(problems.join("\n"));
  const photos = Object.keys(expected);
  if (!process.argv.includes("--confirmer")) {
    console.log(`${photos.length} photos prêtes, soit ${photos.length} appels payants à Gemini (le double au pire). Relance avec : npm run banc -- --confirmer`);
    return;
  }
  const key = process.env.GEMINI_API_KEY;
  if (!key) throw new Error("GEMINI_API_KEY manque dans l'environnement.");
  const model = process.env.GEMINI_MODEL ?? "gemini-flash-latest";
  const provider = new GeminiProvider(key, model);
  const scores: PhotoScore[] = [];
  for (const photo of photos) {
    const image = { mimeType: MIME[extname(photo).toLowerCase()]!, base64: readFileSync(`${root}photos/${photo}`).toString("base64") };
    const result = await askAi(
      provider,
      { task: "analyse_photo", instructions: analysePhotoPrompt(list.values()), image, schema: PHOTO_SCHEMA },
      (answer) => filterPhotoAnswer(answer, list),
    );
    const score = scorePhoto(photo, expected[photo]!, result.ingredients.map((i) => i.ingredientId));
    scores.push(score);
    console.log(`${photo} : ${score.trouves.length} trouvés, oubliés [${score.oublies.join(", ")}], inventés [${score.inventes.join(", ")}]`);
  }
  const summary = summarize(scores);
  mkdirSync(`${root}resultats`, { recursive: true });
  const output = `${root}resultats/${new Date().toISOString().replaceAll(":", "-")}.json`;
  writeFileSync(output, JSON.stringify({ model, consigne: PROMPT_VERSION, ...summary, scores }, null, 1));
  console.log(`Précision ${summary.precision.toFixed(2)}, rappel ${summary.rappel.toFixed(2)}, F1 ${summary.f1.toFixed(2)} : ${summary.reussi ? "réussi" : "sous 0,80"}. Détail : ${output}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  });
}
