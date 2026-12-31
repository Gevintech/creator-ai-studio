import { createFileRoute } from "@tanstack/react-router";
import {
  footballError,
  footballJson,
  leagueOverview,
  POPULAR_LEAGUES,
} from "@/lib/football.server";

// GET ?id=<league id>: current season table, next and last fixtures.
// GET without id: the leagues listed on the app's Leagues tab.
export const Route = createFileRoute("/api/public/football/league")({
  server: {
    handlers: {
      GET: async ({ request }) => {
        const raw = new URL(request.url).searchParams.get("id");
        if (!raw) return footballJson({ leagues: POPULAR_LEAGUES }, 3600);
        const id = Number(raw);
        if (!Number.isInteger(id) || id <= 0) {
          return footballJson({ error: "bad_request", message: "Invalid league." }, 0);
        }
        try {
          const data = await leagueOverview(id);
          if (!data) return footballJson({ error: "not_found", message: "League not found." }, 300);
          return footballJson(data, 300);
        } catch (err) {
          return footballError(err);
        }
      },
    },
  },
});
