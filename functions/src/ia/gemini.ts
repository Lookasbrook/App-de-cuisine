import { GoogleGenAI } from "@google/genai";
import type { AiProvider, AiRequest } from "./provider.js";

const TIMEOUT_MS = 30_000;

/** The only file that talks to Gemini. */
export class GeminiProvider implements AiProvider {
  private readonly client: GoogleGenAI;

  constructor(apiKey: string, private readonly model: string) {
    this.client = new GoogleGenAI({ apiKey, httpOptions: { timeout: TIMEOUT_MS } });
  }

  async generate(request: AiRequest): Promise<string> {
    const parts = [
      ...(request.image ? [{ inlineData: { mimeType: request.image.mimeType, data: request.image.base64 } }] : []),
      { text: request.content ?? "Analyse l'image selon la consigne." },
    ];
    const response = await this.client.models.generateContent({
      model: this.model,
      contents: [{ role: "user", parts }],
      config: {
        systemInstruction: request.instructions,
        temperature: 0,
        responseMimeType: "application/json",
        responseJsonSchema: request.schema,
      },
    });
    return response.text ?? "";
  }
}
