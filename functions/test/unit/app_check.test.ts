import { readdirSync, readFileSync } from "node:fs";
import { describe, expect, it, vi } from "vitest";

const sources = readdirSync("src").filter((f) => f.endsWith(".ts")).map((f) => [f, readFileSync(`src/${f}`, "utf8")] as const);

describe("App Check", () => {
  it("protège chaque fonction appelable, même une nouvelle", () => {
    const calls = sources.flatMap(([file, text]) => [...text.matchAll(/onCall\(\s*(.{0,14})/g)].map((m) => [file, m[1]]));
    expect(calls.length).toBeGreaterThanOrEqual(9);
    for (const [file, options] of calls) expect(options, file).toMatch(/^\{ \.\.\.CALLABLE/);
  });
  it("n'est coupé que dans l'émulateur", async () => {
    const enforced = async (emulator: string | undefined) => {
      vi.resetModules();
      vi.stubEnv("FUNCTIONS_EMULATOR", emulator);
      const { CALLABLE } = await import("../../src/common.js");
      vi.unstubAllEnvs();
      return CALLABLE.enforceAppCheck;
    };
    expect(await enforced(undefined)).toBe(true);
    expect(await enforced("true")).toBe(false);
  });
});
