import { describe, expect, it } from "vitest";
import { checkExpected, scorePhoto, summarize } from "../../src/bench.js";

describe("banc d'essai de la vision", () => {
  it("pénalise les oublis et les inventions", () => {
    const score = scorePhoto("a.jpg", ["tomate", "oignon"], ["tomate", "ail"]);
    expect(score).toMatchObject({ trouves: ["tomate"], oublies: ["oignon"], inventes: ["ail"] });
    expect(summarize([score])).toMatchObject({ precision: 0.5, rappel: 0.5, f1: 0.5, reussi: false });
  });
  it("un modèle qui cite tout ne réussit pas ; sans résultat, 0 et non une erreur", () => {
    expect(summarize([scorePhoto("a", ["tomate"], ["tomate", ..."abcdefgh"])]).reussi).toBe(false);
    expect(summarize([]).f1).toBe(0);
    expect(summarize([scorePhoto("a", ["tomate"], ["tomate"])]).reussi).toBe(true);
  });
  it("signale un id attendu hors de la liste", () => {
    expect(checkExpected({ "a.jpg": ["tomate", "tomatte"] }, new Set(["tomate"]))).toHaveLength(1);
  });
});
