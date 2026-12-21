import { defineSecret, defineString } from "firebase-functions/params";
import { FakeProvider } from "./fake.js";
import { GeminiProvider } from "./gemini.js";
import type { AiProvider } from "./provider.js";

const geminiKey = defineSecret("GEMINI_API_KEY");
const geminiModel = defineString("GEMINI_MODEL", { default: "gemini-flash-latest" });
const inEmulator = process.env.FUNCTIONS_EMULATOR === "true";

/** The emulator never asks for the key, so it can never spend money. */
export const aiSecrets = inEmulator ? [] : [geminiKey];

export function aiProvider(): AiProvider {
  return inEmulator ? new FakeProvider() : new GeminiProvider(geminiKey.value(), geminiModel.value());
}
