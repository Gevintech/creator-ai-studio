import { createFileRoute } from "@tanstack/react-router";
import { db, ensureAccount, json, requireUser } from "@/lib/billing.server";

// GET: balance, purchase history and generation history for the signed-in app user.
export const Route = createFileRoute("/api/public/app/me")({
  server: {
    handlers: {
      GET: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const trialMessage = await ensureAccount(user, request.headers.get("x-device-id"));
        const sb = await db();
        const [acct, ledger, gens] = await Promise.all([
          sb.from("accounts").select("credits, trial_granted").eq("uid", user.uid).single(),
          sb.from("credit_ledger").select("delta, kind, description, balance_after, created_at").eq("uid", user.uid).order("created_at", { ascending: false }).limit(50),
          sb.from("generations").select("id, kind, prompt, options, cost, status, result_url, error, created_at").eq("uid", user.uid).order("created_at", { ascending: false }).limit(50),
        ]);
        return json({
          credits: acct.data?.credits ?? 0,
          emailVerified: user.emailVerified,
          trialMessage,
          ledger: ledger.data ?? [],
          generations: gens.data ?? [],
        });
      },
    },
  },
});
