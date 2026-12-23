import { describe, expect, it, vi } from "vitest";
import { remember } from "../../src/cache.js";

describe("mémoire du catalogue", () => {
  it("relit après le délai, partage une lecture en cours, et ne garde jamais un échec", async () => {
    const owner = {};
    let clock = 0;
    const now = () => clock;
    let n = 0;
    const load = vi.fn(async () => ++n);
    expect(await Promise.all([remember(owner, "a", 1000, load, now), remember(owner, "a", 1000, load, now)])).toEqual([1, 1]);
    clock = 999;
    expect(await remember(owner, "a", 1000, load, now)).toBe(1);
    clock = 1000;
    expect(await remember(owner, "a", 1000, load, now)).toBe(2);
    expect(await remember({}, "a", 1000, load, now)).toBe(3);
    const down = vi.fn().mockRejectedValueOnce(new Error("panne")).mockResolvedValue("ok");
    await expect(remember(owner, "b", 1000, down, now)).rejects.toThrow("panne");
    expect(await remember(owner, "b", 1000, down, now)).toBe("ok");
  });
});
