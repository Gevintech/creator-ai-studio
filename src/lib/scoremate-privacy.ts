// ScoreMate privacy policy page (linked from Google Play), shared by the current URL
// /api/public/scoremate/privacy and the older /api/public/scoreline/privacy.
const UPDATED = "1 January 2027";
const EMAIL = "Gevintechsolutions@gmail.com";

const sections: [string, string][] = [
  [
    "Who we are",
    `ScoreMate is a free football live-scores app published by Gevintech Solutions. Contact: ${EMAIL}.`,
  ],
  [
    "No account",
    "ScoreMate has no sign-up or login. We do not ask for your name, email address, phone number, photos or contacts.",
  ],
  [
    "Data kept on your phone",
    "The teams and matches you follow, your alert choices, your score predictions and points, your visit streak and your app preferences are stored only on your device. They are never uploaded to us. Uninstalling the app or clearing its data removes them.",
  ],
  [
    "Notifications",
    "If you allow notifications, the app uses Google Firebase Cloud Messaging to deliver match alerts (goals, red cards, kick-off, half-time, full-time) and optional news. Your phone receives a random push token from Google and subscribes it to topics such as a team or match number you follow; we never link this token to your name or any other personal data, and our server only sends a message to a topic, not to individual people. You can turn alerts off at any time in More > Notifications or in your phone's settings; unfollowing a team unsubscribes it.",
  ],
  [
    "Scores and app settings",
    "To show scores and app settings, the app requests public data from our servers (football data services on Cloudflare and Google Firebase). These requests contain the match, team or competition you are viewing, not who you are. Club crests are looked up by team name from TheSportsDB (thesportsdb.com), and the app's font is downloaded from Google Fonts the first time the app runs. News stories open inside the app in a built-in browser showing the original publisher's page; that publisher may use cookies and has its own privacy policy. Like any web server, these services briefly see your IP address in order to reply; we do not store it or use it to identify you.",
  ],
  [
    "Ads",
    "ScoreMate is funded by ads served by Google AdMob (Premium subscribers see none). Google may collect and use your device's advertising ID, approximate location derived from your IP address, and ad interaction and diagnostic data to show, measure and limit ads, and to prevent fraud. In the EEA, the UK and Switzerland the app asks for your consent first, and you can change your choice at any time in More > Ad privacy choices. You can also reset or delete your advertising ID in your phone's Google settings. Google's policy: https://policies.google.com/technologies/partner-sites",
  ],
  [
    "ScoreMate Premium",
    "ScoreMate Premium is an optional subscription that removes ads. It is sold and billed by Google Play, which handles your payment details under Google's own privacy policy; we never see your card or bank details. The app only asks Google Play whether your Google account has an active Premium subscription, so it can switch ads off. You can manage or cancel it at any time in Google Play > Payments & subscriptions.",
  ],
  [
    "Sharing",
    "We do not sell personal data. Apart from the ad data handled by Google AdMob, the push token handled by Google Firebase and the ordinary web requests described above, no data is shared with third parties.",
  ],
  ["Security", "All network traffic from the app is encrypted in transit (HTTPS)."],
  [
    "Children",
    "ScoreMate is not directed at children under 13 and we do not knowingly collect data from them.",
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

export function privacyPage() {
  const body = sections
    .map(
      ([h, p]) =>
        `<h2>${esc(h)}</h2><p>${esc(p).replace(/(https:\/\/\S+)/g, '<a href="$1">$1</a>')}</p>`,
    )
    .join("\n");
  return `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ScoreMate – Privacy Policy</title>
<style>
body{margin:0;background:#0A0E13;color:#E9EEF3;font:16px/1.6 system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
main{max-width:720px;margin:0 auto;padding:40px 22px 60px}
h1{font-size:30px;margin:0 0 4px}h1 b{color:#C6FF3D}
h2{font-size:18px;margin:28px 0 6px}p{color:#B5C0CC;margin:0}a{color:#C6FF3D}
.d{color:#7D8A99;font-size:14px}
</style></head><body><main>
<h1>Score<b>Mate</b> Privacy Policy</h1><div class="d">Last updated ${UPDATED}</div>
${body}
</main></body></html>`;
}

