import { fail } from "../common.js";

export type AiTask =
  | "analyse_photo" | "structurer_recette" | "reconnaitre_appareil" | "interpreter_reponse"
  | "repondre_question" | "juger_reponse" | "discuter" | "interviewer_cuisiniere";

export interface AiRequest {
  task: AiTask;
  instructions: string;
  /** User content. Always sent apart from the instructions, as data. */
  content?: string;
  /** For the demo AI only, never sent to a model: what `content` was shortened from, or the photo `mode`. */
  demoContent?: unknown;
  image?: { mimeType: string; base64: string };
  schema: Record<string, unknown>;
}

export interface AiProvider {
  /** Returns the raw model text, expected to be JSON. */
  generate(request: AiRequest, timeoutMs: number): Promise<string>;
}

/** Everything, retry included, must end before the function itself is stopped (60 s for the shortest one). */
const BUDGET_MS = 50_000;
const FIRST_TIMEOUT_MS = 30_000;
/** Gemini refuses a deadline under 10 seconds. */
const MIN_TIMEOUT_MS = 10_000;
/** Busy or briefly down: worth one more try. Anything else fails at once. */
const PASSING = new Set([429, 500, 502, 503, 504]);

/**
 * Calls the model and parses its answer, twice at most: once more after an unreadable answer or a passing outage.
 * `parse` throws when the shape is wrong.
 */
export async function askAi<T>(
  provider: AiProvider, request: AiRequest, parse: (value: unknown) => T, clock: { now: () => number; pauseMs: number } = { now: Date.now, pauseMs: 800 },
): Promise<T> {
  const end = clock.now() + BUDGET_MS;
  for (let attempt = 1; ; attempt++) {
    const last = () => attempt === 2 || end - clock.now() - clock.pauseMs < MIN_TIMEOUT_MS;
    let raw: string;
    try {
      raw = await provider.generate(
        // At temperature 0 the same request gives the same answer: the second one says what was wrong.
        attempt === 1 ? request : { ...request, instructions: `${request.instructions}\nRéponds uniquement par un JSON complet et conforme au schéma.` },
        Math.min(FIRST_TIMEOUT_MS, end - clock.now()),
      );
    } catch (error) {
      const status = (error as { status?: unknown } | null)?.status;
      // Only the error name and code: messages may quote the request.
      console.error("ia_panne", { task: request.task, attempt, error: error instanceof Error ? error.name : "inconnue", status: typeof status === "number" ? status : null });
      if (typeof status !== "number" || !PASSING.has(status) || last()) {
        throw fail("ia_indisponible", "L'assistant ne répond pas en ce moment. Réessaie, ou continue sans lui.");
      }
      await new Promise((resolve) => setTimeout(resolve, clock.pauseMs));
      continue;
    }
    try {
      return parse(JSON.parse(raw));
    } catch {
      console.warn("ia_reponse_illisible", { task: request.task, attempt });
      if (last()) throw fail("ia_indisponible", "La réponse est illisible. Réessaie, ou continue sans l'assistant.");
    }
  }
}
