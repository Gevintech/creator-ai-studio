import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  IMAGE_COST,
  MODELS,
  MUSIC_COST,
  REMOVE_BG_COST,
  TALKING_COST,
  TALKING_SHORT_CHARS,
  UPSCALE_COST,
  VIDEO_COST,
  VOICE_COST,
  db,
  ensureAccount,
  falRun,
  falSubmit,
  json,
  requireUser,
  resultUrls,
  unsafePrompt,
} from "@/lib/billing.server";

// A user photo as a base64 data URI (the app resizes it to ~1.5k px first).
const Photo = z
  .string()
  .max(8_000_000)
  .regex(/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/);
// Or a result the user already made (served from fal's media CDN).
const SourceUrl = z
  .string()
  .max(1000)
  .regex(/^https:\/\/([a-z0-9-]+\.)*fal\.media\//);

const VOICES = [
  "Wise_Woman",
  "Friendly_Person",
  "Deep_Voice_Man",
  "Calm_Woman",
  "Casual_Guy",
  "Lively_Girl",
] as const;

const Body = z.discriminatedUnion("kind", [
  z.object({
    kind: z.literal("image"),
    prompt: z.string().trim().min(3).max(2000),
    quality: z.enum(["fast", "low", "medium", "high"]).default("low"),
    aspect: z.enum(["1:1", "4:5", "9:16", "16:9"]).default("1:1"),
    count: z.union([z.literal(1), z.literal(2), z.literal(4)]).default(1),
    image: Photo.optional(),
  }),
  z.object({
    kind: z.literal("video"),
    prompt: z.string().trim().min(3).max(2000),
    duration: z.union([z.literal(5), z.literal(10)]).default(5),
    resolution: z.enum(["480p", "720p"]).default("480p"),
    aspect: z.enum(["16:9", "9:16", "1:1"]).default("16:9"),
    image: Photo.optional(),
  }),
  z.object({
    kind: z.literal("music"),
    prompt: z.string().trim().min(10).max(300),
    mode: z.enum(["song", "instrumental"]).default("song"),
    lyrics: z.string().trim().max(3000).optional(),
  }),
  z.object({
    kind: z.literal("voice"),
    prompt: z.string().trim().min(2).max(500),
    voice: z.enum(VOICES).default("Friendly_Person"),
  }),
  z.object({
    kind: z.literal("talking"),
    prompt: z.string().trim().min(2).max(300),
    voice: z.enum(VOICES).default("Friendly_Person"),
    image: Photo,
  }),
  z.object({
    kind: z.literal("upscale"),
    image: Photo.optional(),
    source: SourceUrl.optional(),
    prompt: z.string().max(200).default("HD upscale"),
  }),
  z.object({
    kind: z.literal("removebg"),
    image: Photo.optional(),
    source: SourceUrl.optional(),
    prompt: z.string().max(200).default("Background removed"),
  }),
]);
type Req = z.infer<typeof Body>;

const imageSize: Record<string, string> = {
  "1:1": "square_hd",
  "4:5": "portrait_4_3",
  "9:16": "portrait_16_9",
  "16:9": "landscape_16_9",
};

function costOf(b: Req): number {
  switch (b.kind) {
    case "image":
      return (IMAGE_COST[b.quality] ?? 0) * b.count;
    case "video":
      return VIDEO_COST[`${b.duration}_${b.resolution}`] ?? 0;
    case "music":
      return MUSIC_COST[b.mode] ?? 0;
    case "voice":
      return VOICE_COST;
    case "talking":
      return b.prompt.length <= TALKING_SHORT_CHARS ? TALKING_COST.short : TALKING_COST.long;
    case "upscale":
      return UPSCALE_COST;
    case "removebg":
      return REMOVE_BG_COST;
  }
}

function labelOf(b: Req): string {
  switch (b.kind) {
    case "image":
      return `${b.image ? "Photo edit" : "Image"} (${b.quality}${b.count > 1 ? ` ×${b.count}` : ""})`;
    case "video":
      return `${b.image ? "Photo to video" : "Video"} ${b.duration}s ${b.resolution}`;
    case "music":
      return b.mode === "song" ? "Song" : "Instrumental";
    case "voice":
      return "Voice-over";
    case "talking":
      return "Talking photo";
    case "upscale":
      return "HD upscale";
    case "removebg":
      return "Remove background";
  }
}

/** Picks the model and its input. Talking photos first make the speech (sync) then the video. */
async function buildJob(b: Req): Promise<{ model: string; input: Record<string, unknown> }> {
  switch (b.kind) {
    case "image": {
      if (b.image) {
        // Photo edits always use GPT Image 2 edit (FLUX schnell can't edit).
        const quality = b.quality === "fast" ? "low" : b.quality;
        return {
          model: MODELS.imageEdit,
          input: {
            prompt: b.prompt,
            image_urls: [b.image],
            quality,
            image_size: imageSize[b.aspect],
            num_images: b.count,
            output_format: "jpeg",
          },
        };
      }
      if (b.quality === "fast") {
        return {
          model: MODELS.imageFast,
          input: {
            prompt: b.prompt,
            image_size: imageSize[b.aspect],
            num_images: b.count,
            enable_safety_checker: true,
            output_format: "jpeg",
          },
        };
      }
      return {
        model: MODELS.image,
        input: {
          prompt: b.prompt,
          quality: b.quality,
          image_size: imageSize[b.aspect],
          num_images: b.count,
          output_format: "jpeg",
        },
      };
    }
    case "video":
      return b.image
        ? {
            model: MODELS.videoFromPhoto,
            input: {
              prompt: b.prompt,
              start_image_url: b.image,
              resolution: b.resolution,
              duration: b.duration,
            },
          }
        : {
            model: MODELS.video,
            input: {
              prompt: b.prompt,
              resolution: b.resolution,
              duration: b.duration,
              aspect_ratio: b.aspect,
              audio: true,
            },
          };
    case "music":
      return b.mode === "song"
        ? {
            model: MODELS.song,
            input: {
              prompt: b.prompt,
              lyrics_prompt: (b.lyrics && b.lyrics.length >= 10
                ? b.lyrics
                : "[Verse]\nLa la la, feel the music\n[Chorus]\nOh oh oh, sing along"
              ).slice(0, 3000),
            },
          }
        : { model: MODELS.instrumental, input: { prompt: `${b.prompt}, instrumental, no vocals` } };
    case "voice":
      return {
        model: MODELS.voice,
        input: {
          text: b.prompt,
          voice_setting: { voice_id: b.voice, speed: 1 },
          output_format: "url",
        },
      };
    case "talking": {
      const speech = await falRun(MODELS.voice, {
        text: b.prompt,
        voice_setting: { voice_id: b.voice, speed: 1 },
        output_format: "url",
      });
      const audioUrl = resultUrls(speech)[0];
      if (!audioUrl) throw new Error("speech failed");
      return {
        model: MODELS.talking,
        input: {
          image_url: b.image,
          audio_url: audioUrl,
          prompt: "The person talks naturally with subtle head movement and expressions.",
        },
      };
    }
    case "upscale":
      return {
        model: MODELS.upscale,
        input: {
          image_url: b.image ?? b.source,
          scale: 2,
          model: "RealESRGAN_x4plus",
          output_format: "jpeg",
        },
      };
    case "removebg":
      return {
        model: MODELS.removeBg,
        input: { image_url: b.image ?? b.source, output_format: "png" },
      };
  }
}

// POST: reserve credits, start a fal.ai job, refund automatically if it cannot start.
export const Route = createFileRoute("/api/public/app/generate")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Invalid request." }, 400);
        const b = parsed.data;
        if ((b.kind === "upscale" || b.kind === "removebg") && !b.image && !b.source) {
          return json({ error: "Choose a photo first." }, 400);
        }
        const blocked = unsafePrompt(`${b.prompt} ${b.kind === "music" ? (b.lyrics ?? "") : ""}`);
        if (blocked) return json({ error: blocked, code: "unsafe" }, 400);
        await ensureAccount(user, request.headers.get("x-device-id"));

        const cost = costOf(b);
        if (cost <= 0) return json({ error: "Invalid options." }, 400);
        const sb = await db();
        // Never store the photo itself in the database.
        const options = { ...b, image: undefined, photo: "image" in b && Boolean(b.image) };
        const { data: gen, error: insErr } = await sb
          .from("generations")
          .insert({
            uid: user.uid,
            kind: b.kind,
            prompt: b.prompt,
            options,
            cost,
            status: "starting",
          })
          .select("id")
          .single();
        if (insErr || !gen) return json({ error: "Could not start. Try again." }, 500);

        const { data: balance, error: spendErr } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: -cost,
          _kind: "generation",
          _description: labelOf(b),
          _ref: gen.id,
        });
        if (spendErr) {
          await sb.from("generations").delete().eq("id", gen.id);
          return json({ error: "Not enough credits.", code: "insufficient_credits", cost }, 402);
        }

        try {
          const { model, input } = await buildJob(b);
          const job = await falSubmit(model, input);
          await sb
            .from("generations")
            .update({
              status: "queued",
              status_url: job.status_url,
              response_url: job.response_url,
              updated_at: new Date().toISOString(),
            })
            .eq("id", gen.id);
          return json({ id: gen.id, status: "queued", cost, credits: balance });
        } catch (e) {
          console.error("generate failed", e);
          await sb.rpc("refund_generation", { _id: gen.id, _error: "Could not start generation" });
          const { data: acct } = await sb
            .from("accounts")
            .select("credits")
            .eq("uid", user.uid)
            .single();
          return json(
            {
              error: "Generation could not start. Your credits were refunded.",
              credits: acct?.credits ?? 0,
            },
            502,
          );
        }
      },
    },
  },
});
