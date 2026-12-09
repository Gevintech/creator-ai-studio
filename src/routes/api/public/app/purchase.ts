import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  CREDIT_PACKS,
  db,
  ensureAccount,
  json,
  requireUser,
  verifyPlayPurchase,
} from "@/lib/billing.server";

const Body = z.object({
  productId: z.string().max(100),
  purchaseToken: z.string().min(10).max(2000),
});

// POST: verify a Google Play purchase with Google, then add credits once per purchase token.
export const Route = createFileRoute("/api/public/app/purchase")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Invalid request." }, 400);
        const pack = CREDIT_PACKS[parsed.data.productId];
        if (!pack) return json({ error: "Unknown product." }, 400);

        const verified = await verifyPlayPurchase(parsed.data.productId, parsed.data.purchaseToken);
        if (!verified.ok) return json({ error: verified.error }, 402);

        await ensureAccount(user, request.headers.get("x-device-id"));
        const sb = await db();
        const { data: balance, error } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: pack.credits,
          _kind: "purchase",
          _description: `${pack.name} pack · ${pack.credits} credits`,
          _ref: parsed.data.purchaseToken,
        });
        if (error) {
          // Unique index on purchase token: this purchase was already credited.
          const { data: acct } = await sb
            .from("accounts")
            .select("credits")
            .eq("uid", user.uid)
            .single();
          return json({ credits: acct?.credits ?? 0, alreadyCredited: true });
        }
        return json({ credits: balance, added: pack.credits });
      },
    },
  },
});
