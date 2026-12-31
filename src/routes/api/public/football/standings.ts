import { createFileRoute } from "@tanstack/react-router";
import { footballError, footballJson, standings } from "@/lib/football.server";

// GET ?league=<id>&season=<year>: the league table (one group per table).
export const Route = createFileRoute("/api/public/football/standings")({
  server: {
    handlers: {
      GET: async ({ request }) => {
        const url = new URL(request.url);
        const league = Number(url.searchParams.get("league"));
        const season = Number(url.searchParams.get("season"));
        if (
          !Number.isInteger(league) ||
          league <= 0 ||
          !Number.isInteger(season) ||
          season < 1990
        ) {
          return footballJson({ error: "bad_request", message: "Invalid league." }, 0);
        }
        try {
          return footballJson(await standings(league, season), 300);
        } catch (err) {
          return footballError(err);
        }
      },
    },
  },
});
