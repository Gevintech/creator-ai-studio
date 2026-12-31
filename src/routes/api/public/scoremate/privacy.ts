import { createFileRoute } from "@tanstack/react-router";

import { privacyPage } from "@/lib/scoremate-privacy";

// ScoreMate privacy policy (Google Play listing link).
export const Route = createFileRoute("/api/public/scoremate/privacy")({
  server: {
    handlers: {
      GET: async () =>
        new Response(privacyPage(), {
          headers: {
            "Content-Type": "text/html; charset=utf-8",
            "Cache-Control": "public, max-age=3600",
          },
        }),
    },
  },
});
