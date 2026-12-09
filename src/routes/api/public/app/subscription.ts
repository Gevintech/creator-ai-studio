import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  SUBSCRIPTIONS,
  db,
  ensureAccount,
  getBalance,
  json,
  requireUser,
  verifyPlaySubscription,
} from "@/lib/billing.server";

const Body = z.object({
  productId: z.string().max(100),
  purchaseToken: z.string().min(10).max(2000),
});
const MONTH = 30.44 * 24 * 60 * 60 * 1000;

// POST: verify a Google Play subscription and add this period's credits once.
// The app calls it after buying and on every launch, so renewals are credited too.
// Credits are keyed by Google's order id (and month for yearly plans), so they are never added twice.
export const Route = createFileRoute("/api/public/app/subscription")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Invalid request." }, 400);
        const plan = SUBSCRIPTIONS[parsed.data.productId];
        if (!plan) return json({ error: "Unknown plan." }, 400);

        const v = await verifyPlaySubscription(parsed.data.purchaseToken);
        if (!v.ok) return json({ error: v.error }, 402);
        const sub = v.sub;
        await ensureAccount(user, request.headers.get("x-device-id"));
        if (!sub.active || !sub.orderId || sub.productId !== parsed.data.productId) {
          return json({ active: false, credits: await getBalance(user.uid) });
        }

        // Billing-period key. Yearly plans add credits monthly.
        let ref = `sub:${sub.orderId}`;
        if (plan.perMonth && sub.expiry) {
          const periodStart = new Date(sub.expiry).getTime() - 365 * 24 * 60 * 60 * 1000;
          const month = Math.min(11, Math.max(0, Math.floor((Date.now() - periodStart) / MONTH)));
          ref = `${ref}:m${month}`;
        }
        const sb = await db();
        const { data: balance, error } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: plan.credits,
          _kind: "subscription",
          _description: `${plan.name} · ${plan.credits} credits`,
          _ref: ref,
        });
        // An error here means this period was already credited (unique ref).
        return json({
          active: true,
          plan: parsed.data.productId,
          expiry: sub.expiry,
          autoRenewing: sub.autoRenewing,
          added: error ? 0 : plan.credits,
          credits: error ? await getBalance(user.uid) : balance,
        });
      },
    },
  },
});
