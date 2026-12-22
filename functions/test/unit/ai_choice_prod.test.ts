import { describe, expect, it } from "vitest";
import { chooseProvider, PLACEHOLDER_KEY } from "../../src/ia/config.js";

describe("l'IA de démonstration ne sert jamais un vrai projet", () => {
  it("un autre projet « -dev », même sans clé, appelle Gemini", () => {
    expect(chooseProvider(false, "app-cuisine-staging-dev", PLACEHOLDER_KEY)).toBe("gemini");
    expect(chooseProvider(false, "app-cuisine-prod", PLACEHOLDER_KEY)).toBe("gemini");
  });
});
