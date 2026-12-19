// Checks the admin texts: every key has Hebrew and English, Hebrew text is Hebrew, and error codes map to words.
// Owns no code. Run with: npm test

import { beforeAll, describe, expect, it } from "vitest";

beforeAll(() => {
  // i18n.ts reads the saved language and sets the page direction when it loads.
  const store = new Map<string, string>();
  (globalThis as any).localStorage = { getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => store.set(k, v) };
  (globalThis as any).document = { documentElement: { lang: "", dir: "" } };
});

describe("texts", () => {
  it("every key has both languages, not empty", async () => {
    const { allTexts } = await import("./i18n");
    for (const [key, value] of Object.entries(allTexts)) {
      expect(value.he.trim(), key).not.toBe("");
      expect(value.en.trim(), key).not.toBe("");
    }
  });

  it("Hebrew texts contain Hebrew letters, except names and the language switch", async () => {
    const { allTexts } = await import("./i18n");
    const latinOk = new Set(["switch_lang", "site_name"]);
    for (const [key, value] of Object.entries(allTexts)) {
      if (latinOk.has(key)) continue;
      expect(/[\u0590-\u05FF]/.test(value.he), `${key}: ${value.he}`).toBe(true);
    }
  });

  it("Hebrew turns the page right to left, English left to right", async () => {
    const { setLang } = await import("./i18n");
    setLang("en");
    expect(document.documentElement.dir).toBe("ltr");
    setLang("he");
    expect(document.documentElement.dir).toBe("rtl");
  });

  it("a known server code gets its own words, an unknown one keeps the code", async () => {
    const { errorText, setLang } = await import("./i18n");
    setLang("en");
    expect(errorText("not_admin")).toMatch(/second step/);
    expect(errorText("strange_code")).toContain("strange_code");
  });
});
