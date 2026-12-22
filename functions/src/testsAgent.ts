import { getApps, initializeApp } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { pathToFileURL } from "node:url";
import { FakeProvider } from "./ia/fake.js";
import { GeminiProvider } from "./ia/gemini.js";
import { askAi, type AiProvider } from "./ia/provider.js";
import { judgeAnswerPrompt } from "./prompts/index.js";
import { reasonOf } from "./common.js";
import { answer, loadRecipeContext, type AgentAnswer } from "./repondreQuestion.js";

export interface AgentTest {
  id: string;
  recetteId: string;
  question: string;
  etape: number | null;
  langue: "fr" | "en";
  attendu: string;
}
export interface TestFailure {
  testId: string;
  question: string;
  attendu: string;
  obtenu: string;
  raison: string;
}
export interface TestReport {
  total: number;
  reussis: number;
  echecs: TestFailure[];
  /** Tests whose recipe is no longer validated: not run, and not counted as failures. */
  ignores: string[];
}

const JUDGE_SCHEMA = {
  type: "object",
  properties: { conforme: { type: "boolean" }, raison: { type: "string" } },
  required: ["conforme", "raison"],
};

export async function loadTests(db: Firestore, cuisineId?: string): Promise<AgentTest[]> {
  const base = db.collection("testsAgent");
  const snapshot = await (cuisineId ? base.where("cuisineId", "==", cuisineId) : base).get();
  return snapshot.docs.map((d) => ({
    id: d.id,
    recetteId: String(d.get("recetteId")),
    question: String(d.get("question")),
    etape: Number.isInteger(d.get("etape")) ? (d.get("etape") as number) : null,
    langue: d.get("langue") === "en" ? "en" : "fr",
    attendu: String(d.get("attendu")),
  }));
}

/**
 * Replays every rated question against the current prompt and model, then has the model compare each new answer
 * with what the cook expected. Run before changing a prompt or the model: a failure is a regression.
 */
export async function runAgentTests(db: Firestore, ai: AiProvider, tests: AgentTest[]): Promise<TestReport> {
  const report: TestReport = { total: tests.length, reussis: 0, echecs: [], ignores: [] };
  for (const test of tests) {
    let context;
    try {
      context = await loadRecipeContext(db, test.recetteId);
    } catch (error) {
      // Only a recipe taken down is skipped; a permission or network error must fail the run, never read as a pass.
      if (reasonOf(error) !== "introuvable") throw error;
      report.ignores.push(test.id);
      continue;
    }
    let obtained: AgentAnswer;
    let verdict: { conforme: boolean; raison: string };
    try {
      obtained = await answer(ai, context, test.etape, test.question, test.langue);
      verdict = await askAi(
      ai,
      {
        task: "juger_reponse", instructions: judgeAnswerPrompt(), schema: JUDGE_SCHEMA,
        content: JSON.stringify({ question: test.question, attendu: test.attendu, obtenu: obtained.reponse }),
      },
      (value) => {
        const raw = value as { conforme?: unknown; raison?: unknown };
        if (typeof raw?.conforme !== "boolean") throw new Error("verdict invalide");
        return { conforme: raw.conforme, raison: typeof raw.raison === "string" ? raw.raison.slice(0, 300) : "" };
      },
    );
    } catch (error) {
      // One unavailable answer is a failure of that case; the rest of the run still reports.
      report.echecs.push({ testId: test.id, question: test.question, attendu: test.attendu, obtenu: "", raison: `ia_indisponible (${(error as Error).name})` });
      continue;
    }
    if (verdict.conforme) report.reussis++;
    else report.echecs.push({ testId: test.id, question: test.question, attendu: test.attendu, obtenu: obtained.reponse, raison: verdict.raison });
  }
  return report;
}

/** npm run tests-agent [-- --cuisine=senegal] ; on a real project: GCLOUD_PROJECT=… GEMINI_API_KEY=… npm run tests-agent -- --confirmer */
async function main(): Promise<void> {
  const emulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
  const projectId = process.env.GCLOUD_PROJECT ?? (emulator ? "demo-app-cuisine" : "");
  if (!projectId) throw new Error("Définis GCLOUD_PROJECT, ou lance l'émulateur.");
  if (getApps().length === 0) initializeApp({ projectId });
  const db = getFirestore();
  const cuisineId = process.argv.find((a) => a.startsWith("--cuisine="))?.split("=")[1];
  const tests = await loadTests(db, cuisineId);
  let ai: AiProvider;
  if (emulator) {
    ai = new FakeProvider();
  } else {
    if (!process.argv.includes("--confirmer")) {
      console.log(`${tests.length} tests, soit environ ${tests.length * 2} appels payants à Gemini. Relance avec : npm run tests-agent -- --confirmer`);
      return;
    }
    const key = process.env.GEMINI_API_KEY;
    if (!key) throw new Error("GEMINI_API_KEY manque dans l'environnement.");
    ai = new GeminiProvider(key, process.env.GEMINI_MODEL ?? "gemini-flash-latest");
  }
  const report = await runAgentTests(db, ai, tests);
  for (const failure of report.echecs) {
    console.log(`ÉCHEC ${failure.testId} : « ${failure.question} »\n  attendu : ${failure.attendu}\n  obtenu  : ${failure.obtenu}\n  ${failure.raison}`);
  }
  console.log(`${report.reussis}/${report.total - report.ignores.length} tests réussis${report.ignores.length ? `, ${report.ignores.length} ignorés (recette retirée)` : ""}.`);
  if (report.echecs.length > 0) process.exitCode = 1;
  if (report.total > 0 && report.total === report.ignores.length) {
    console.log("Aucun test n'a tourné : toutes les recettes sont retirées.");
    process.exitCode = 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  });
}
