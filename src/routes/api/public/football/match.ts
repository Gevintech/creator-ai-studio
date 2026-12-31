import { createFileRoute } from "@tanstack/react-router";
import { footballError, footballJson, liveTtl, matchDetail } from "@/lib/football.server";

// GET ?id=<fixture id>: score, events, statistics, lineups and last meetings.
export const Route = createFileRoute("/api/public/football/match")({
  server: {
    handlers: {
      GET: async ({ request }) => {
        const id = Number(new URL(request.url).searchParams.get("id"));
        if (!Number.isInteger(id) || id <= 0) {
          return footballJson({ error: "bad_request", message: "Invalid match." }, 0);
        }
        try {
          const detail = await matchDetail(id);
          if (!detail) return footballJson({ error: "not_found", message: "Match not found." }, 60);
          return footballJson(detail, Math.min(liveTtl(), 30));
        } catch (err) {
          return footballError(err);
        }
      },
    },
  },
});
