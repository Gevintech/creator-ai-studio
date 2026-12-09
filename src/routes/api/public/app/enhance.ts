import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { CHAT_MODEL, json, requireUser, unsafePrompt } from "@/lib/billing.server";

const Body = z.object({
  prompt: z.string().trim().min(2).max(1000),
  kind: z.enum(["image", "video", "music", "lyrics"]).default("image"),
  photo: z.boolean().default(false),
});

const SYSTEM =
  "You rewrite short ideas into one vivid prompt for an AI image or video generator. " +
  "Keep the user's subject and intent. Add concrete details: subject, setting, lighting, mood, style, camera. " +
  "For videos, describe the motion and camera movement. If the user is editing their own photo, describe only the change to make " +
  "and say to keep the person's face and identity unchanged. Reply with the prompt only, under 70 words, no quotes or labels.";

const MUSIC =
  "You write a short music style description for an AI music generator: genre, mood, instruments, tempo, vocal type. " +
  "Keep the user's idea. Reply with one line under 250 characters, no quotes or labels.";

const LYRICS =
  "You write original, catchy song lyrics for an AI music generator from the user's idea. " +
  "Use section tags on their own lines: [Verse], [Chorus], [Verse], [Chorus], [Bridge], [Chorus]. " +
  "Keep it under 1200 characters, family-friendly, in the user's language. Reply with the lyrics only.";

// POST: free AI prompt enhancer (tiny, cheap LLM call). Signed-in users only.
export const Route = createFileRoute("/api/public/app/enhance")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Write a few words first." }, 400);
        const { prompt, kind, photo } = parsed.data;
        const blocked = unsafePrompt(prompt);
        if (blocked) return json({ error: blocked }, 400);
        const task = photo
          ? `Edit to my ${kind === "video" ? "photo, animated as a video" : "photo"}`
          : `New ${kind}`;
        const system = kind === "lyrics" ? LYRICS : kind === "music" ? MUSIC : SYSTEM;
        try {
          const res = await fetch("https://fal.run/fal-ai/any-llm", {
            method: "POST",
            headers: {
              Authorization: `Key ${process.env["FAL_KEY"]}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              model: CHAT_MODEL,
              system_prompt: system,
              prompt: kind === "lyrics" ? prompt : `${task}: ${prompt}`,
              max_tokens: kind === "lyrics" ? 700 : 200,
            }),
          });
          const text = await res.text();
          if (!res.ok) throw new Error(`fal enhance [${res.status}]: ${text.slice(0, 300)}`);
          const out = (JSON.parse(text) as { output?: string }).output
            ?.trim()
            .replace(/^["']|["']$/g, "");
          if (!out) throw new Error("empty reply");
          return json({
            prompt: out.slice(0, kind === "lyrics" ? 3000 : kind === "music" ? 300 : 2000),
          });
        } catch (e) {
          console.error("enhance failed", e);
          return json({ error: "Could not enhance right now. Try again." }, 502);
        }
      },
    },
  },
});
