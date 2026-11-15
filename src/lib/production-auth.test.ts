/// <reference types="bun" />
import { describe, expect, mock, test } from "bun:test";

const grants: unknown[] = [];
let trialGranted = false;
mock.module("@/integrations/supabase/client.server", () => ({
  supabaseAdmin: {
    from: (table: string) => ({
      upsert: async () => ({}),
      select: () => ({ eq: () => ({ single: async () => ({ data: { credits: 0, trial_granted: trialGranted } }) }) }),
      update: () => ({ eq: () => ({ eq: () => ({ select: async () => ({ data: [{ uid: "user-1" }] }) }) }) }),
      insert: async () => ({ error: table === "trial_claims" ? null : "unexpected table" }),
    }),
    rpc: async (name: string, args: unknown) => { grants.push({ name, args }); return {}; },
  },
}));

const { ensureAccount, requireUser } = await import("./billing.server");

describe("production account access", () => {
  test("an unverified signed-in account receives the existing 30-credit trial", async () => {
    grants.length = 0;
    trialGranted = false;
    const result = await ensureAccount({ uid: "user-1", email: "test@example.com", emailVerified: false }, "device-123");
    expect(result).toBe("You received 30 free credits.");
    expect(grants).toEqual([{ name: "apply_credits", args: {
      _uid: "user-1", _delta: 30, _kind: "trial", _description: "Free trial credits", _ref: null,
    } }]);
  });

  test("removing verification does not grant a trial again", async () => {
    grants.length = 0;
    trialGranted = true;
    expect(await ensureAccount({ uid: "user-1", email: "test@example.com", emailVerified: false }, "device-123")).toBeNull();
    expect(grants).toHaveLength(0);
  });

  test("API access still requires sign-in", async () => {
    const response = await requireUser(new Request("https://example.com/api/public/app/me"));
    expect(response).toBeInstanceOf(Response);
    if (!(response instanceof Response)) throw new Error("Expected rejection");
    expect(response.status).toBe(401);
  });
});