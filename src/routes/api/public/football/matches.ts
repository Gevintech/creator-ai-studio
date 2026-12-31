import { createFileRoute } from "@tanstack/react-router";
import { footballError, footballJson, liveTtl, matchesOn } from "@/lib/football.server";

// GET ?date=YYYY-MM-DD&offset=<minutes ahead of UTC>: that local day's matches, grouped by league.
export const Route = createFileRoute("/api/public/football/matches")({
  server: {
    handlers: {
      GET: async ({ request }) => {
        const url = new URL(request.url);
        const date = url.searchParams.get("date") ?? new Date().toISOString().slice(0, 10);
        const offset = Number(url.searchParams.get("offset") ?? 0);
        if (
          !/^\d{4}-\d{2}-\d{2}$/.test(date) ||
          !Number.isFinite(offset) ||
          Math.abs(offset) > 14 * 60
        ) {
          return footballJson({ error: "bad_request", message: "Invalid date." }, 0);
        }
        try {
          const leagues = await matchesOn(date, Math.round(offset));
          return footballJson(
            { date, leagues, updatedAt: new Date().toISOString() },
            Math.min(liveTtl(), 30),
          );
        } catch (err) {
          return footballError(err);
        }
      },
    },
  },
});
