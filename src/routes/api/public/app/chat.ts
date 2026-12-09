import { createFileRoute } from "@tanstack/react-router";
import { z } from "zod";
import {
  CHAT_COST,
  CHAT_MODEL,
  db,
  ensureAccount,
  json,
  requireUser,
  unsafePrompt,
} from "@/lib/billing.server";

const Body = z.object({
  messages: z
    .array(z.object({ fromUser: z.boolean(), text: z.string().max(4000) }))
    .min(1)
    .max(30),
});

const SYSTEM =
  "You are the Creator Ai creative assistant inside a mobile app that makes AI images and videos. " +
  "Be friendly, short and practical. Help users brainstorm ideas and write prompts. " +
  "When you suggest something to create, end with one line that starts exactly with 'Prompt:' followed by a ready-to-use prompt. " +
  "Do not use markdown headings or tables.";

// POST: one chat reply via fal.ai any-llm (cheapest model). Costs CHAT_COST credits, refunded on failure.
export const Route = createFileRoute("/api/public/app/chat")({
  server: {
    handlers: {
      POST: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const parsed = Body.safeParse(await request.json().catch(() => null));
        if (!parsed.success) return json({ error: "Invalid request." }, 400);
        const lastText = parsed.data.messages[parsed.data.messages.length - 1]?.text ?? "";
        const blocked = unsafePrompt(lastText);
        if (blocked)
          return json({ reply: `${blocked} Let's create something else!`, credits: null });
        await ensureAccount(user, request.headers.get("x-device-id"));

        const sb = await db();
        const ref = crypto.randomUUID();
        const { error: spendErr } = await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: -CHAT_COST,
          _kind: "chat",
          _description: "Chat message",
          _ref: ref,
        });
        if (spendErr)
          return json({ error: "Not enough credits.", code: "insufficient_credits" }, 402);

        const history = parsed.data.messages.slice(-12);
        const last = history[history.length - 1];
        if (!last) return json({ error: "Invalid request." }, 400);
        const prior = history
          .slice(0, -1)
          .map((m) => `${m.fromUser ? "User" : "Assistant"}: ${m.text}`)
          .join("\n");
        const prompt = prior
          ? `Conversation so far:\n${prior}\n\nUser: ${last.text}\nAssistant:`
          : last.text;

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
              prompt,
              max_tokens: 600,
            }),
          });
          const text = await res.text();
          if (!res.ok) throw new Error(`fal chat [${res.status}]: ${text.slice(0, 300)}`);
          const out = (JSON.parse(text) as { output?: string }).output?.trim();
          if (!out) throw new Error("empty reply");
          const { data: acct } = await sb
            .from("accounts")
            .select("credits")
            .eq("uid", user.uid)
            .single();
          return json({ reply: out, credits: acct?.credits ?? 0 });
        } catch (e) {
          console.error("chat failed", e);
          const { data: bal } = await sb.rpc("apply_credits", {
            _uid: user.uid,
            _delta: CHAT_COST,
            _kind: "refund",
            _description: "Chat refund",
            _ref: ref,
          });
          return json(
            {
              error: "The assistant is busy right now. Your credit was refunded.",
              credits: bal ?? 0,
            },
            502,
          );
        }
      },
    },
  },
});
