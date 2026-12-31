import { createFileRoute } from "@tanstack/react-router";

// Public privacy policy page for the ScoreLine Android app (linked from Google Play).
const UPDATED = "31 December 2026";
const EMAIL = "Gevintechsolutions@gmail.com";

const sections: [string, string][] = [
  [
    "Who we are",
    `ScoreLine is a free football live-scores app published by Gevintech Solutions. Contact: ${EMAIL}.`,
  ],
  [
    "No account",
    "ScoreLine has no sign-up or login. We do not ask for your name, email address, phone number, photos or contacts.",
  ],
  [
    "Data kept on your phone",
    "The teams you follow and your app preferences are stored only on your device. Uninstalling the app or clearing its data removes them. We never receive them.",
  ],
  [
    "Scores and app settings",
    "To show scores and app settings, the app requests public data from our servers (a live-scores service and Google Firebase). These requests contain the competition you are viewing, not who you are. Like any web server, these services briefly see your IP address in order to reply; we do not store it or use it to identify you.",
  ],
  [
    "Ads",
    "ScoreLine is funded by ads served by Google AdMob. Google may collect and use your device's advertising ID, approximate location derived from your IP address, and ad interaction and diagnostic data to show, measure and limit ads, and to prevent fraud. In the EEA, the UK and Switzerland the app asks for your consent first, and you can change your choice at any time in More > Ad privacy choices. You can also reset or delete your advertising ID in your phone's Google settings. Google's policy: https://policies.google.com/technologies/partner-sites",
  ],
  [
    "Sharing",
    "We do not sell personal data. Apart from the ad data handled by Google AdMob described above, no data is shared with third parties.",
  ],
  ["Security", "All network traffic from the app is encrypted in transit (HTTPS)."],
  [
    "Children",
    "ScoreLine is not directed at children under 13 and we do not knowingly collect data from them.",
  ],
  [
    "Deleting your data",
    `We hold no account data about you. Data on your phone can be deleted by clearing the app's storage or uninstalling it. For any question or request, email ${EMAIL}.`,
  ],
  ["Changes", "If this policy changes we will update this page and the date below."],
];

function esc(s: string) {
  return s.replace(
    /[&<>"]/g,
    (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!,
  );
}

function page() {
  const body = sections
    .map(
      ([h, p]) =>
        `<h2>${esc(h)}</h2><p>${esc(p).replace(/(https:\/\/\S+)/g, '<a href="$1">$1</a>')}</p>`,
    )
    .join("\n");
  return `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ScoreLine – Privacy Policy</title>
<style>
body{margin:0;background:#0A0E13;color:#E9EEF3;font:16px/1.6 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
main{max-width:720px;margin:0 auto;padding:40px 22px 60px}
h1{font-size:30px;margin:0 0 4px}h1 b{color:#C6FF3D}
h2{font-size:18px;margin:28px 0 6px}p{color:#B5C0CC;margin:0}a{color:#C6FF3D}
.d{color:#7D8A99;font-size:14px}
</style></head><body><main>
<h1>Score<b>Line</b> Privacy Policy</h1><div class="d">Last updated ${UPDATED}</div>
${body}
</main></body></html>`;
}

export const Route = createFileRoute("/api/public/scoreline/privacy")({
  server: {
    handlers: {
      GET: async () =>
        new Response(page(), {
          headers: {
            "Content-Type": "text/html; charset=utf-8",
            "Cache-Control": "public, max-age=3600",
          },
        }),
    },
  },
});
