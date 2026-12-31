import { createFileRoute } from "@tanstack/react-router";

import { privacyPage } from "@/lib/scoremate-privacy";

// Old address of the ScoreMate privacy policy; same page as /api/public/scoremate/privacy.
export const Route = createFileRoute("/api/public/scoreline/privacy")({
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
