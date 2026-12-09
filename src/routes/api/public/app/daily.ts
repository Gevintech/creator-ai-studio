import { createFileRoute } from "@tanstack/react-router";
import {
  DAILY_CREDITS,
  DAILY_MAX_BALANCE,
  DAILY_STREAK_BONUS,
  db,
  ensureAccount,
  getBalance,
  json,
  requireUser,
} from "@/lib/billing.server";

const DAY = 24 * 60 * 60 * 1000;
const dayKey = (d: Date) => d.toISOString().slice(0, 10);

// POST: claim the free daily credits (once per UTC day, only while the balance is low).
// Every 7th day in a row adds a streak bonus.
export const Route = createFileRoute("/api/public/app/daily")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        await ensureAccount(user, request.headers.get("x-device-id"));
        const sb = await db();
        const { data: recent } = await sb
          .from("credit_ledger")
          .select("created_at")
          .eq("uid", user.uid)
          .eq("kind", "daily")
          .order("created_at", { ascending: false })
          .limit(60);
        const days = new Set((recent ?? []).map((r) => dayKey(new Date(r.created_at))));
        const now = new Date();
        let streak = 0;
        for (
          let d = new Date(now.getTime() - DAY);
          days.has(dayKey(d));
          d = new Date(d.getTime() - DAY)
        )
          streak++;

        if (days.has(dayKey(now))) {
          return json({
            claimed: false,
            streak,
            credits: await getBalance(user.uid),
            message: "Already claimed today. Come back tomorrow!",
          });
        }
        const balanceNow = await getBalance(user.uid);
        if (balanceNow >= DAILY_MAX_BALANCE) {
          return json({
            claimed: false,
            streak,
            credits: balanceNow,
            message: `Daily credits are for balances under ${DAILY_MAX_BALANCE}. Use your credits first!`,
          });
        }

        const newStreak = streak + 1;
        const { data: balance, error } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: DAILY_CREDITS,
          _kind: "daily",
          _description: `Daily free credits · day ${newStreak}`,
          _ref: null as unknown as string,
        });
        if (error) return json({ error: "Could not claim right now. Try again." }, 500);
        let credits = balance as number;
        let bonus = 0;
        if (newStreak % 7 === 0) {
          const { data: b2, error: e2 } = await sb.rpc("apply_credits", {
            _uid: user.uid,
            _delta: DAILY_STREAK_BONUS,
            _kind: "streak",
            _description: `${newStreak}-day streak bonus`,
            _ref: null as unknown as string,
          });
          if (!e2) {
            credits = b2 as number;
            bonus = DAILY_STREAK_BONUS;
          }
        }
        return json({
          claimed: true,
          amount: DAILY_CREDITS + bonus,
          streak: newStreak,
          credits,
          message: bonus
            ? `+${DAILY_CREDITS} credits and a ${newStreak}-day streak bonus of +${bonus}!`
            : `+${DAILY_CREDITS} free credits · day ${newStreak} streak`,
        });
      },
    },
  },
});
