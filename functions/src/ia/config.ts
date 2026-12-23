import { defineSecret, defineString } from "firebase-functions/params";
import { currentProjectId, DEMO_AI_PROJECTS } from "../common.js";
import { FakeProvider } from "./fake.js";
import { GeminiProvider } from "./gemini.js";
import type { AiProvider } from "./provider.js";

const geminiKey = defineSecret("GEMINI_API_KEY");
const geminiModel = defineString("GEMINI_MODEL", { default: "gemini-flash-latest" });
const inEmulator = process.env.FUNCTIONS_EMULATOR === "true";

/** The emulator never asks for the key, so it can never spend money. */
export const aiSecrets = inEmulator ? [] : [geminiKey];

/** Only inside a function that declares `aiSecrets`, and never in the emulator. */
export const aiKey = () => geminiKey.value();

/** The value set on the dev project until Guy adds the real key. */
export const PLACEHOLDER_KEY = "pas-encore-de-cle";

/**
 * The emulator, and a development project still without a real key, use the demo AI: it answers from fixed rules,
 * costs nothing and lets the whole journey be tried on a phone. Production always calls Gemini.
 */
export function chooseProvider(inEmulatorNow: boolean, projectId: string, key: string): "demo" | "gemini" {
  if (inEmulatorNow) return "demo";
  return DEMO_AI_PROJECTS.includes(projectId) && (key === "" || key === PLACEHOLDER_KEY) ? "demo" : "gemini";
}

/** True when this call is answered by the demo AI, so testers can tell it from Gemini. */
export function usesDemoAi(): boolean {
  return inEmulator || chooseProvider(false, currentProjectId(), geminiKey.value()) === "demo";
}

export function aiProvider(): AiProvider {
  const key = inEmulator ? "" : geminiKey.value();
  if (chooseProvider(inEmulator, currentProjectId(), key) === "gemini") return new GeminiProvider(key, geminiModel.value());
  if (!inEmulator) console.warn("ia_demo", { projectId: currentProjectId() });
  return new FakeProvider();
}
