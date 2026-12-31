# ScoreLine – Google Play listing

Package: `com.creatorai.pro` (replaces Creator Ai). Upload: `app-release.aab` from the newest **scoreline-N** release (version 2.2.0).

## Main store listing

**App name** (30 max)
```
ScoreLine: Football Scores
```

**Short description** (80 max)
```
Live football scores from top leagues, updated every 20 seconds. Free & simple.
```

**Full description** (4000 max)
```
ScoreLine is the fast, clean way to follow football live.

Scores from the biggest competitions refresh every 20 seconds, so you always know what is happening – goals, half-time and full-time – without digging through clutter.

⚽ LIVE SCORES
• Live scores and match minute for games in progress
• Kick-off times for upcoming matches
• Final results that stay put after the whistle
• Filter by Live, Upcoming, Finished or the teams you follow

⭐ FOLLOW YOUR TEAMS
• Tap Follow on any match to star a club
• Your teams' games show first and in their own Following tab
• No account needed – everything stays on your phone

🏆 TOP COMPETITIONS
Premier League, Championship, La Liga, Serie A, Bundesliga, Ligue 1, Eredivisie, Primeira Liga, Süper Lig, Saudi Pro League, MLS, Liga MX, Brasileirão, Liga Profesional Argentina, Champions League and Europa League.

🌗 DARK OR WHITE
• Night-match dark theme or a clean white theme – or let it follow your phone

⚡ BUILT TO BE LIGHT
• Search any team or competition
• Clear “delayed” marker if scores ever lag, so you're never misled
• Small download, no sign-up, free

ScoreLine is free and supported by ads.

ScoreLine is an independent app and is not affiliated with, endorsed by or connected to any league, club or federation. All team and competition names belong to their respective owners.
```

**Graphics** (all in this folder)
| Play Console field | File |
|---|---|
| App icon 512×512 | `icon-512.png` |
| Feature graphic 1024×500 | `feature-graphic-1024x500.png` |
| Phone screenshots (2–8) | `screenshot-1-live-scores.png` … `screenshot-6-leagues.png` (1080×1920, in order) |

Screenshots use made-up team names so they are safe to publish.

**Release notes** (What's new)
```
Welcome to ScoreLine – live football scores from the top leagues, updated every 20 seconds. Follow your teams, filter live games, and choose a dark or white theme.
```

## Store settings
- **App category:** Sports
- **Tags:** Football, Sports news, Live scores
- **Contact email:** Gevintechsolutions@gmail.com
- **Website:** (optional) leave blank
- **Privacy policy URL:** `https://genai-creative-suite.lovable.app/api/public/scoreline/privacy`
  (goes live after you press Publish/Update in Lovable; also paste it into the admin app → App → Privacy policy URL)

## App content (Policy → App content)
- **Privacy policy:** URL above.
- **Ads:** Yes, my app contains ads.
- **App access:** All functionality is available without special access (no login).
- **Content rating:** redo the questionnaire. Category “All other app types” → no violence, no user-generated content, no sharing of location, no purchases, no gambling. Expect Everyone / PEGI 3.
- **Target audience:** 13–15, 16–17, 18+ (do NOT pick under-13; ads would then need Families rules).
- **News app:** No.
- **Data safety:** see below.
- **Advertising ID:** Yes – used for Advertising or marketing (AdMob).
- **Government app / financial features / health:** No.
- **AI-generated content:** remove/answer No – ScoreLine has no AI features (Creator Ai did).

## Data safety answers
- Does your app collect or share any of the required user data types? **Yes**
- Is all user data encrypted in transit? **Yes**
- Do you provide a way for users to request that their data is deleted? **No** (no account; nothing stored on our side) – or Yes with the support email.

Data types (all collected by the Google AdMob SDK, **collected and shared**, **not** processed ephemerally, **optional? No**, purposes in brackets):
| Category | Type | Purpose |
|---|---|---|
| Location | Approximate location | Advertising or marketing; Fraud prevention, security |
| App activity | App interactions | Advertising or marketing; Analytics |
| App info and performance | Crash logs, Diagnostics | Analytics; Fraud prevention |
| Device or other IDs | Device or other IDs | Advertising or marketing; Fraud prevention |

Untick everything Creator Ai declared that ScoreLine no longer collects: **Personal info (name, email, user IDs), Photos, Audio, Purchase history, Financial info.**

## Monetization – required before rollout
- **Subscriptions `pro_weekly` / `pro_yearly`:** ScoreLine has no purchases. Deactivate them in Monetize → Subscriptions, and cancel/refund any active Creator Ai subscribers (Order management) so nobody keeps paying for features that no longer exist.
- **In-app products (credit packs):** deactivate.
- **AdMob:** create (or use) the ScoreLine app in AdMob, then send me the **app id** (`ca-app-pub-…~…`) to build into the app, and put the **banner** and **interstitial** unit ids into the admin app → Ads. The current build uses Google's test ids, which earn nothing.
- In AdMob, link the app to the Play listing and set up the GDPR/UMP consent message (Privacy & messaging) – the app already shows it.
