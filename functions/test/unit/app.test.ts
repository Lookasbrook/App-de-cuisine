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
