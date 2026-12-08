import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import { CHAT_MODEL, json, requireUser } from "@/lib/billing.server";

const Body = z.object({
  prompt: z.string().trim().min(2).max(1000),
  kind: z.enum(["image", "video"]).default("image"),
  photo: z.boolean().default(false),
});

const SYSTEM =
  "You rewrite short ideas into one vivid prompt for an AI image or video generator. " +
  "Keep the user's subject and intent. Add concrete details: subject, setting, lighting, mood, style, camera. " +
  "For videos, describe the motion and camera movement. If the user is editing their own photo, describe only the change to make " +
  "and say to keep the person's face and identity unchanged. Reply with the prompt only, under 70 words, no quotes or labels.";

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
        const task = photo
          ? `Edit to my ${kind === "video" ? "photo, animated as a video" : "photo"}`
          : `New ${kind}`;
        try {
          const res = await fetch("https://fal.run/fal-ai/any-llm", {
            method: "POST",
            headers: {
              Authorization: `Key ${process.env["FAL_KEY"]}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              model: CHAT_MODEL,
              system_prompt: SYSTEM,
              prompt: `${task}: ${prompt}`,
              max_tokens: 200,
            }),
          });
          const text = await res.text();
          if (!res.ok) throw new Error(`fal enhance [${res.status}]: ${text.slice(0, 300)}`);
          const out = (JSON.parse(text) as { output?: string }).output
            ?.trim()
            .replace(/^["']|["']$/g, "");
          if (!out) throw new Error("empty reply");
          return json({ prompt: out.slice(0, 2000) });
        } catch (e) {
          console.error("enhance failed", e);
          return json({ error: "Could not enhance right now. Try again." }, 502);
        }
      },
    },
  },
});
