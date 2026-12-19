// Checks how server messages become short codes. Owns no code. Run with: npm test

import { describe, expect, it, vi } from "vitest";

vi.stubEnv("VITE_SUPABASE_URL", "http://127.0.0.1:54321");
vi.stubEnv("VITE_SUPABASE_KEY", "test-public-key");

describe("codeOf", () => {
  it("keeps one-word codes, names network trouble, keeps other text", async () => {
    const { codeOf } = await import("./api");
    expect(codeOf("not_admin")).toBe("not_admin");
    expect(codeOf(" email_does_not_match ")).toBe("email_does_not_match");
    expect(codeOf("TypeError: Failed to fetch")).toBe("network");
    expect(codeOf("permission denied for function admin_search_users")).toBe("permission denied for function admin_search_users");
    expect(codeOf(undefined)).toBe("unknown");
  });
});
