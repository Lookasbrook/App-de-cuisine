import { GoogleGenAI, ThinkingLevel } from "@google/genai";
import type { AiProvider, AiRequest } from "./provider.js";

/** Far above any answer expected here (thinking included): a runaway answer must not run up the bill. */
const MAX_OUTPUT_TOKENS = 16_384;

/** Vertex AI Express keys start with "AQ." and use Vertex AI publisher models rather than AI Studio aliases. */
const VERTEX_DEFAULT_MODEL = "gemini-3-flash-preview";

/** Everything asked of Gemini goes through here, except the voice (parlerTexte.ts). */
export class GeminiProvider implements AiProvider {
  private readonly client: GoogleGenAI;
  private readonly resolvedModel: string;

  constructor(apiKey: string, model: string) {
    const isVertexKey = apiKey.startsWith("AQ.");
    this.client = new GoogleGenAI(isVertexKey ? { apiKey, vertexai: true } : { apiKey });
    this.resolvedModel = isVertexKey && model === "gemini-flash-latest" ? VERTEX_DEFAULT_MODEL : model;
  }

  async generate(request: AiRequest, timeoutMs: number): Promise<string> {
    const parts = [
      ...(request.image ? [{ inlineData: { mimeType: request.image.mimeType, data: request.image.base64 } }] : []),
      { text: request.content ?? "Analyse l'image selon la consigne." },
    ];
    const started = Date.now();
    const response = await this.client.models.generateContent({
      model: this.resolvedModel,
      contents: [{ role: "user", parts }],
      config: {
        systemInstruction: request.instructions,
        // Retries are decided in askAi, within the time the function has.
        httpOptions: { timeout: timeoutMs, retryOptions: { attempts: 1 } },
        maxOutputTokens: MAX_OUTPUT_TOKENS,
        temperature: 0,
        // Keep latency ~1-2s instead of 25s of default hidden reasoning tokens.
        thinkingConfig: { thinkingLevel: ThinkingLevel.MINIMAL },
        responseMimeType: "application/json",
        responseJsonSchema: request.schema,
      },
    });
    // Counts and time only, to follow the cost and the wait, and spot blocked or cut answers.
    console.info("ia_appel", {
      task: request.task, modele: response.modelVersion ?? this.resolvedModel, fin: response.candidates?.[0]?.finishReason ?? response.promptFeedback?.blockReason ?? null,
      ms: Date.now() - started, entree: response.usageMetadata?.promptTokenCount ?? null, cache: response.usageMetadata?.cachedContentTokenCount ?? null, total: response.usageMetadata?.totalTokenCount ?? null,
    });
    return response.text ?? "";
  }
}
