# ScoreMate – Google Play listing

Package: `com.creatorai.pro` (replaces Creator Ai / ScoreMate). Upload: `app-release.aab` from the newest **scoreline-N** release (version 3.0.0).

## Main store listing

**App name** (30 max)
```
ScoreMate: Football Live Score
```

**Short description** (80 max)
```
Football live scores, fixtures, results & goal alerts for every big league.
```

**Full description** (4000 max)
```
ScoreMate is your football mate for every match: fast live scores, instant goal alerts, fixtures with exact kick-off times, results and league tables, in a clean and simple soccer app.

Follow the Premier League, Champions League, La Liga, Serie A, Bundesliga, Ligue 1, Europa League, Championship, Eredivisie, Primeira Liga, Süper Lig, Saudi Pro League, Brasileirão, Liga MX and hundreds more competitions worldwide.

⚽ LIVE SCORES
• Livescore and match minute from hundreds of competitions worldwide
• Club crests, recent form and head-to-head at a glance
• Kick-off times, half-time and final results
• Red cards and scorers on every match card
• Filter by Live, Upcoming, Finished or the teams you follow

📅 FIXTURES AND RESULTS
• Upcoming matches for the next week with exact kick-off times in your time zone
• Pick a day – yesterday, today, tomorrow and beyond – to see every game
• Final scores and recent results for each league

🔔 GOAL ALERTS – EVEN WHEN THE APP IS CLOSED
• Follow a team and get notified of goals, red cards, kick-off, half-time and full-time
• Ring the bell on any match for alerts on that game only
• Choose exactly which alerts you want, or turn on big-match and news alerts

📋 FULL MATCH CENTRE
• Timeline of goals, cards, VAR decisions and substitutions
• Line-ups drawn on the pitch with formations and substitutes
• Live match stats: possession, shots, corners, fouls and more
• Live commentary, head-to-head record and the competition table

🏆 TABLES, TEAMS AND PLAYERS
• League tables (standings) with form and qualification zones
• League pages with fixtures, results, season stats and star players
• Team pages with next match, recent results, fixtures, squad and trophies
• Most valuable players across Europe

🎯 PREDICT THE SCORE
• Predict upcoming matches: exact score 3 points, right result 1 point
• Climb from Rookie to Legend and keep your daily streak going
• Just for fun: points have no cash value

📰 FOOTBALL NEWS
• The latest headlines with big pictures, read inside the app

⭐ MADE FOR YOU
• Follow your teams – their games always come first
• Dark night-match theme or a clean white theme
• No sign-up, no account, small download

ScoreMate is free and supported by ads.

👑 SCOREMATE PREMIUM
• Remove every ad with an optional subscription – monthly or yearly
• Try the yearly plan free for 7 days; cancel any time in Google Play

ScoreMate is an independent app and is not affiliated with, endorsed by or connected to any league, club or federation. All team and competition names and logos belong to their respective owners.
```

**Graphics** (all in this folder)
| Play Console field | File |
|---|---|
| App icon 512×512 | `icon-512.png` |
| Feature graphic 1024×500 | `feature-graphic-1024x500.png` |
| Phone screenshots (2–8) | `screenshot-1-live-scores.png` … `screenshot-8-light-theme.png` (1080×1920, in order) |

Screenshots use made-up clubs, crests, players and headlines so they are safe to publish.

**Release notes** (What's new)
```
New: goal alerts with club crests and the live score. Upcoming fixtures with exact kick-off times - pick a day at the top of Matches. League pages now have an overview, fixtures, results, season stats and star players. Big-league goals and the latest news come to everyone, and crests load much faster.
```

## Store settings
- **App category:** Sports
- **Tags:** Football, Sports news, Live scores
- **Contact email:** Gevintechsolutions@gmail.com
- **Website:** https://genai-creative-suite.lovable.app (AdMob reads https://genai-creative-suite.lovable.app/app-ads.txt from it)
- **Privacy policy URL:** `https://genai-creative-suite.lovable.app/api/public/scoremate/privacy`
  (goes live after you press Publish/Update in Lovable; also paste it into the admin app → Info & links → Privacy policy URL)

## App content (Policy → App content)
- **Privacy policy:** URL above.
- **Ads:** Yes, my app contains ads.
- **App access:** All functionality is available without special access (no login).
- **Content rating:** redo the questionnaire. Category “All other app types” → no violence, no user-generated content, no sharing of location, digital purchases: yes (Premium subscription), no gambling (ScoreMate shows no betting odds). Expect Everyone / PEGI 3.
- **Target audience:** 13–15, 16–17, 18+ (do NOT pick under-13; ads would then need Families rules).
- **News app:** No (football headlines are a small extra, not the app's main purpose).
- **Data safety:** see below.
- **Advertising ID:** Yes – used for Advertising or marketing (AdMob).
- **Government app / financial features / health:** No.
- **AI-generated content:** remove/answer No – ScoreMate has no AI features (Creator Ai did).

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
| Financial info | Purchase history | App functionality (Google Play Billing checks whether Premium is active – collected, not shared) |
| Device or other IDs | Device or other IDs | Advertising or marketing; Fraud prevention; **App functionality** (Firebase Cloud Messaging push token for alerts – collected, not shared) |

Untick everything Creator Ai declared that ScoreMate does not collect: **Personal info (name, email, user IDs), Photos and videos, Audio, and every Financial info type except Purchase history.**

## Monetization – required before rollout
- **ScoreMate Premium** (`scoremate_premium`, removes ads) is created automatically: base plans `monthly` ($1.99) and `yearly` ($9.99) with local prices in every country, and offer `freetrial` (7 days free on yearly, new subscribers only). Change prices in Monetize → Subscriptions.
- **Old Creator Ai subscriptions `pro_weekly` / `pro_yearly`:** deactivate their base plans in Monetize → Subscriptions, and cancel/refund any active Creator Ai subscribers (Order management) so nobody keeps paying for features that no longer exist.
- **In-app products (credit packs):** deactivate.
- **AdMob:** create (or use) the ScoreMate app in AdMob, then send me the **app id** (`ca-app-pub-…~…`) to build into the app, and put the **banner** and **interstitial** unit ids into the admin app → Ads. The current build uses Google's test ids, which earn nothing.
- In AdMob, link the app to the Play listing and set up the GDPR/UMP consent message (Privacy & messaging) – the app already shows it.
