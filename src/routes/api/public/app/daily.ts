import { createFileRoute } from "@tanstack/react-router";
import {
  DAILY_CREDITS,
  db,
  ensureAccount,
  getBalance,
  json,
  requireUser,
} from "@/lib/billing.server";

// POST: claim the free daily credits (once per UTC day).
export const Route = createFileRoute("/api/public/app/daily")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        await ensureAccount(user, request.headers.get("x-device-id"));
        const sb = await db();
        const today = new Date();
        today.setUTCHours(0, 0, 0, 0);
        const { data: claimed } = await sb
          .from("credit_ledger")
          .select("id")
          .eq("uid", user.uid)
          .eq("kind", "daily")
          .gte("created_at", today.toISOString())
          .limit(1);
        if (claimed && claimed.length) {
          return json({
            claimed: false,
            credits: await getBalance(user.uid),
            message: "Come back tomorrow for more free credits.",
          });
        }
        const { data: balance, error } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: DAILY_CREDITS,
          _kind: "daily",
          _description: "Daily free credits",
          _ref: null as unknown as string,
        });
        if (error) return json({ error: "Could not claim right now. Try again." }, 500);
        return json({
          claimed: true,
          amount: DAILY_CREDITS,
          credits: balance,
          message: `+${DAILY_CREDITS} free credits added.`,
        });
      },
    },
  },
});
