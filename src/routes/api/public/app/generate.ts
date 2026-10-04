import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  IMAGE_COST, IMAGE_MODEL, VIDEO_COST, VIDEO_MODEL,
  db, ensureAccount, falSubmit, json, requireUser,
} from "@/lib/billing.server";

const Body = z.discriminatedUnion("kind", [
  z.object({
    kind: z.literal("image"),
    prompt: z.string().trim().min(3).max(2000),
    quality: z.enum(["low", "medium", "high"]).default("low"),
    aspect: z.enum(["1:1", "4:5", "9:16"]).default("1:1"),
  }),
  z.object({
    kind: z.literal("video"),
    prompt: z.string().trim().min(3).max(2000),
    duration: z.union([z.literal(5), z.literal(10)]).default(5),
    resolution: z.enum(["480p", "720p"]).default("480p"),
    aspect: z.enum(["16:9", "9:16", "1:1"]).default("16:9"),
  }),
]);

const imageSize: Record<string, string> = { "1:1": "square_hd", "4:5": "portrait_4_3", "9:16": "portrait_16_9" };

// POST: reserve credits, start a fal.ai job, refund automatically if it cannot start.
export const Route = createFileRoute("/api/public/app/generate")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        if (!user.emailVerified) return json({ error: "Verify your email first." }, 403);
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Invalid request." }, 400);
        const b = parsed.data;
        await ensureAccount(user, request.headers.get("x-device-id"));

        const cost = (b.kind === "image" ? IMAGE_COST[b.quality] : VIDEO_COST[`${b.duration}_${b.resolution}`]) ?? 0;
        if (cost <= 0) return json({ error: "Invalid options." }, 400);
        const sb = await db();
        const { data: gen, error: insErr } = await sb
          .from("generations")
          .insert({ uid: user.uid, kind: b.kind, prompt: b.prompt, options: b, cost, status: "starting" })
          .select("id")
          .single();
        if (insErr || !gen) return json({ error: "Could not start. Try again." }, 500);

        const label = b.kind === "image" ? `Image (${b.quality})` : `Video ${b.duration}s ${b.resolution}`;
        const { data: balance, error: spendErr } = await sb.rpc("apply_credits", {
          _uid: user.uid, _delta: -cost, _kind: "generation", _description: label, _ref: gen.id,
        });
        if (spendErr) {
          await sb.from("generations").delete().eq("id", gen.id);
          return json({ error: "Not enough credits.", code: "insufficient_credits", cost }, 402);
        }

        try {
          const input =
            b.kind === "image"
              ? { prompt: b.prompt, quality: b.quality, image_size: imageSize[b.aspect], num_images: 1, output_format: "jpeg" }
              : { prompt: b.prompt, resolution: b.resolution, duration: b.duration, aspect_ratio: b.aspect, audio: true };
          const job = await falSubmit(b.kind === "image" ? IMAGE_MODEL : VIDEO_MODEL, input);
          await sb
            .from("generations")
            .update({ status: "queued", status_url: job.status_url, response_url: job.response_url, updated_at: new Date().toISOString() })
            .eq("id", gen.id);
          return json({ id: gen.id, status: "queued", cost, credits: balance });
        } catch (e) {
          console.error("generate failed", e);
          await sb.rpc("refund_generation", { _id: gen.id, _error: "Could not start generation" });
          const { data: acct } = await sb.from("accounts").select("credits").eq("uid", user.uid).single();
          return json({ error: "Generation could not start. Your credits were refunded.", credits: acct?.credits ?? 0 }, 502);
        }
      },
    },
  },
});
