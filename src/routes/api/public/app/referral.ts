import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  REFERRAL_CREDITS,
  REFERRAL_MAX_PER_USER,
  db,
  ensureAccount,
  inviteCodeFor,
  json,
  requireUser,
} from "@/lib/billing.server";

const Body = z.object({ code: z.string().trim().min(6).max(16) });
const NEW_ACCOUNT_DAYS = 7;

// POST: a new user enters a friend's invite code. Both get free credits once.
// Guarded by account age, one redemption per account and per device, and a cap per inviter.
export const Route = createFileRoute("/api/public/app/referral")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Enter a valid invite code." }, 400);
        const deviceId = request.headers.get("x-device-id");
        if (!deviceId || deviceId.length < 8)
          return json({ error: "Invite codes work only in the Android app." }, 400);
        await ensureAccount(user, deviceId);
        const sb = await db();

        const code = parsed.data.code.toUpperCase();
        if (inviteCodeFor(user.uid) === code)
          return json({ error: "You can't use your own code." }, 400);

        const { data: me } = await sb
          .from("accounts")
          .select("created_at")
          .eq("uid", user.uid)
          .single();
        if (!me || Date.now() - new Date(me.created_at).getTime() > NEW_ACCOUNT_DAYS * 86400000) {
          return json(
            { error: `Invite codes can be used within ${NEW_ACCOUNT_DAYS} days of signing up.` },
            400,
          );
        }

        // Firebase ids mix upper and lower case; match the code case-insensitively.
        const { data: matches } = await sb
          .from("accounts")
          .select("uid")
          .ilike("uid", `${code}%`)
          .limit(2);
        if (!matches || matches.length !== 1)
          return json({ error: "That invite code was not found." }, 404);
        const inviter = matches[0]!.uid;

        const { count } = await sb
          .from("credit_ledger")
          .select("id", { count: "exact", head: true })
          .eq("uid", inviter)
          .eq("kind", "referral");
        if ((count ?? 0) >= REFERRAL_MAX_PER_USER)
          return json({ error: "This invite code has reached its limit." }, 400);

        // One redemption per account and per phone (unique keys).
        const { error: claimErr } = await sb.from("trial_claims").insert([
          { key: `referred:${user.uid}`, uid: user.uid },
          { key: `referred-device:${deviceId}`, uid: user.uid },
        ]);
        if (claimErr)
          return json({ error: "An invite code was already used on this account or phone." }, 400);

        const { data: balance } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: REFERRAL_CREDITS,
          _kind: "referral_bonus",
          _description: "Invite code bonus",
          _ref: null as unknown as string,
        });
        await sb.rpc("apply_credits", {
          _uid: inviter,
          _delta: REFERRAL_CREDITS,
          _kind: "referral",
          _description: "A friend joined with your code",
          _ref: null as unknown as string,
        });
        return json({
          credits: balance,
          added: REFERRAL_CREDITS,
          message: `+${REFERRAL_CREDITS} credits added. Your friend got credits too!`,
        });
      },
    },
  },
});
