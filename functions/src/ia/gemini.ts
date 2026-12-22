import { GoogleGenAI } from "@google/genai";
import type { AiProvider, AiRequest } from "./provider.js";

/** Far above any answer expected here (thinking included): a runaway answer must not run up the bill. */
const MAX_OUTPUT_TOKENS = 16_384;

/** The only file that talks to Gemini. */
export class GeminiProvider implements AiProvider {
  private readonly client: GoogleGenAI;

  constructor(apiKey: string, private readonly model: string) {
    this.client = new GoogleGenAI({ apiKey });
  }

  async generate(request: AiRequest, timeoutMs: number): Promise<string> {
    const parts = [
      ...(request.image ? [{ inlineData: { mimeType: request.image.mimeType, data: request.image.base64 } }] : []),
      { text: request.content ?? "Analyse l'image selon la consigne." },
    ];
    const response = await this.client.models.generateContent({
      model: this.model,
      contents: [{ role: "user", parts }],
      config: {
        systemInstruction: request.instructions,
        // Retries are decided in askAi, within the time the function has.
        httpOptions: { timeout: timeoutMs, retryOptions: { attempts: 1 } },
        maxOutputTokens: MAX_OUTPUT_TOKENS,
        temperature: 0,
        responseMimeType: "application/json",
        responseJsonSchema: request.schema,
      },
    });
    // Counts only, to follow the cost and spot blocked or cut answers.
    console.info("ia_appel", {
      task: request.task, modele: response.modelVersion ?? this.model, fin: response.candidates?.[0]?.finishReason ?? response.promptFeedback?.blockReason ?? null,
      entree: response.usageMetadata?.promptTokenCount ?? null, total: response.usageMetadata?.totalTokenCount ?? null,
    });
    return response.text ?? "";
  }
}
