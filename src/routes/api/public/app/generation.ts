import { createFileRoute } from "@tanstack/react-router";
import {
  db,
  falResult,
  falStatus,
  getBalance,
  json,
  requireUser,
  resultUrls,
} from "@/lib/billing.server";

// GET ?id=... : poll a generation. Completes it, or refunds it if fal.ai failed.
export const Route = createFileRoute("/api/public/app/generation")({
  server: {
    handlers: {
      GET: async ({ request }) => {
        const user = await requireUser(request);
        if (user instanceof Response) return user;
        const id = new URL(request.url).searchParams.get("id") ?? "";
        if (!/^[0-9a-f-]{36}$/.test(id)) return json({ error: "Invalid id." }, 400);
        const sb = await db();
        const { data: g } = await sb
          .from("generations")
          .select("*")
          .eq("id", id)
          .eq("uid", user.uid)
          .single();
        if (!g) return json({ error: "Not found." }, 404);

        if ((g.status === "queued" || g.status === "running") && g.status_url && g.response_url) {
          const s = await falStatus(g.status_url);
          if (s.status === "COMPLETED") {
            const r = await falResult(g.response_url);
            const urls = r.ok ? resultUrls(r.body) : [];
            const url = urls[0];
            if (url) {
              const options = { ...((g.options as Record<string, unknown> | null) ?? {}), urls };
              await sb
                .from("generations")
                .update({
                  status: "completed",
                  result_url: url,
                  options,
                  updated_at: new Date().toISOString(),
                })
                .eq("id", id);
              g.status = "completed";
              g.result_url = url;
              g.options = options;
            } else {
              await sb.rpc("refund_generation", { _id: id, _error: "Generation failed" });
              g.status = "failed";
            }
          } else if (s.status === "IN_PROGRESS" && g.status !== "running") {
            await sb
              .from("generations")
              .update({ status: "running", updated_at: new Date().toISOString() })
              .eq("id", id);
            g.status = "running";
          } else if (
            s.status === "ERROR" ||
            Date.now() - new Date(g.created_at).getTime() > 30 * 60 * 1000
          ) {
            await sb.rpc("refund_generation", { _id: id, _error: "Generation failed" });
            g.status = "failed";
          }
        }
        return json({
          id,
          status: g.status,
          url: g.result_url,
          urls: ((g.options as { urls?: string[] } | null)?.urls ??
            (g.result_url ? [g.result_url] : [])) as string[],
          refunded: g.status === "failed",
          credits: await getBalance(user.uid),
        });
      },
    },
  },
});
