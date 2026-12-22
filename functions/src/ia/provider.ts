import { fail } from "../common.js";

export type AiTask =
  | "analyse_photo" | "structurer_recette" | "reconnaitre_appareil" | "interpreter_reponse"
  | "repondre_question" | "juger_reponse" | "discuter";

export interface AiRequest {
  task: AiTask;
  instructions: string;
  /** User content. Always sent apart from the instructions, as data. */
  content?: string;
  image?: { mimeType: string; base64: string };
  schema: Record<string, unknown>;
}

export interface AiProvider {
  /** Returns the raw model text, expected to be JSON. */
  generate(request: AiRequest): Promise<string>;
}

/**
 * Calls the model and parses its answer. An unreadable answer is retried once; an outage is not.
 * `parse` throws when the shape is wrong.
 */
export async function askAi<T>(provider: AiProvider, request: AiRequest, parse: (value: unknown) => T): Promise<T> {
  for (let attempt = 1; ; attempt++) {
    let raw: string;
    try {
      raw = await provider.generate(request);
    } catch (error) {
      // Only the error name: messages may quote the request.
      console.error("ia_panne", { task: request.task, error: error instanceof Error ? error.name : "inconnue" });
      throw fail("ia_indisponible", "L'assistant ne répond pas en ce moment. Réessaie, ou continue sans lui.");
    }
    try {
      return parse(JSON.parse(raw));
    } catch {
      console.warn("ia_reponse_illisible", { task: request.task, attempt });
      if (attempt === 2) throw fail("ia_indisponible", "Je n'ai pas réussi à lire la réponse. Réessaie, ou continue sans l'assistant.");
    }
  }
}
