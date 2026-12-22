import { defineSecret, defineString } from "firebase-functions/params";
import { currentProjectId, isDevProject } from "../common.js";
import { FakeProvider } from "./fake.js";
import { GeminiProvider } from "./gemini.js";
import type { AiProvider } from "./provider.js";

const geminiKey = defineSecret("GEMINI_API_KEY");
const geminiModel = defineString("GEMINI_MODEL", { default: "gemini-flash-latest" });
const inEmulator = process.env.FUNCTIONS_EMULATOR === "true";

/** The emulator never asks for the key, so it can never spend money. */
export const aiSecrets = inEmulator ? [] : [geminiKey];

/** The value set on the dev project until Guy adds the real key. */
export const PLACEHOLDER_KEY = "pas-encore-de-cle";

/**
 * The emulator, and a development project still without a real key, use the demo AI: it answers from fixed rules,
 * costs nothing and lets the whole journey be tried on a phone. Production always calls Gemini.
 */
export function chooseProvider(inEmulatorNow: boolean, projectId: string, key: string): "demo" | "gemini" {
  if (inEmulatorNow) return "demo";
  return isDevProject(projectId) && (key === "" || key === PLACEHOLDER_KEY) ? "demo" : "gemini";
}

export function aiProvider(): AiProvider {
  const key = inEmulator ? "" : geminiKey.value();
  return chooseProvider(inEmulator, currentProjectId(), key) === "demo"
    ? new FakeProvider()
    : new GeminiProvider(key, geminiModel.value());
}
