import { deleteApp, getApps, initializeApp } from "firebase-admin/app";
import { afterEach, describe, expect, it } from "vitest";
import { database, defaultApp } from "../../src/common.js";

afterEach(async () => {
  await Promise.all(getApps().map((app) => deleteApp(app)));
});

describe("app Firebase par défaut", () => {
  it("est créée même quand une app nommée existe déjà (celle du SDK des fonctions en production)", () => {
    initializeApp({ projectId: "demo-app-cuisine" }, "__sdk_des_fonctions__");
    expect(() => database()).not.toThrow();
    expect(defaultApp().name).toBe("[DEFAULT]");
  });

  it("n'est créée qu'une fois", () => {
    expect(defaultApp()).toBe(defaultApp());
  });
});

describe("choix de l'IA", async () => {
  const { chooseProvider, PLACEHOLDER_KEY } = await import("../../src/ia/config.js");
  it("l'émulateur et un projet de développement sans vraie clé utilisent l'IA de démonstration", () => {
    expect(chooseProvider(true, "demo-app-cuisine", "")).toBe("demo");
    expect(chooseProvider(false, "app-cuisine-dev-4c96", PLACEHOLDER_KEY)).toBe("demo");
    expect(chooseProvider(false, "app-cuisine-dev-4c96", "")).toBe("demo");
  });
  it("avec une vraie clé, ou en production même sans clé, c'est Gemini", () => {
    expect(chooseProvider(false, "app-cuisine-dev-4c96", "AIza-vraie")).toBe("gemini");
    expect(chooseProvider(false, "app-cuisine", PLACEHOLDER_KEY)).toBe("gemini");
    expect(chooseProvider(false, "app-cuisine-prod", "")).toBe("gemini");
    expect(chooseProvider(false, "", PLACEHOLDER_KEY)).toBe("gemini");
  });
});
