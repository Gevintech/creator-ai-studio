<!-- LOVABLE:BEGIN -->
> [!IMPORTANT]
> This project is connected to [Lovable](https://lovable.dev). Avoid rewriting
> published git history — force pushing, or rebasing/amending/squashing commits
> that are already pushed — as it rewrites history on Lovable's side and the
> user will likely lose their project history.
>
> Commits you push to the connected branch sync back to Lovable and show up in
> the editor, so keep the branch in a working state.
<!-- LOVABLE:END -->

## Project rules
- ScoreLine (`scoreline/`, Floodlight dark/lime design) replaces Creator Ai on Google Play with the same package `com.creatorai.pro` and the same upload key; it builds in `.github/workflows/build-scoreline.yml` with version code = run number + 2000. `creator_ai/` stays for reference and only builds when it changes. Why: user chose to replace the listing with a football live-scores app.
- ScoreLine scores come from the user's own endpoint `https://live-scores.gevintechsolutions.workers.dev/live?league=…` (`scoreline/lib/services/scores.dart`): poll every 20 s (never under 15 s, one request in flight, stopped in background), merge by game `id`, keep scores and mark them delayed on stale/503/429/network errors, no auth headers. Why: user's spec for their live endpoint.
- ScoreLine settings (feed URL, poll, leagues, featured/hidden games, ads, maintenance, min version code, announcement, info) live in Firebase Realtime Database `/config` (project creator-ai-76991), read by ScoreLine over public REST and written only by the `scoreline_admin/` app (Firebase email sign-in, admins listed at `/admins/{uid}`, rules in `database.rules.json`). `lib/remote_settings.dart` must be identical in both apps (a test checks). Admin builds as an APK in `.github/workflows/build-admin.yml` (package `com.creatorai.admin`, release tag `admin-N`). Why: user wanted full remote control via Firebase without a login in ScoreLine.
- ScoreLine has no account: followed teams and preferences stay on the phone (`AppState`); ads are AdMob with Google's UMP consent, banners between sections and a full-screen ad at most every Nth match opened and M+ minutes apart (admin-set, defaults 4 and 3). AdMob ids live in `lib/config.dart` and `tool/patch_android.py`. Why: ad-funded app that stays within Play ad policy.
- ScoreLine has a dark ("Floodlight") and a white theme (More → Appearance: Auto/White/Dark, prefs key `theme`). Colours come from `C` getters in `lib/theme.dart`; use `C.accent` for green text/icons on surfaces and `C.onLime` for content on `C.lime` fills, never hard-coded colours. The app root is keyed by the theme so everything rebuilds. Why: user asked for a white theme.
- The app icon is a football with a lime live ring (amber ring for the admin app), drawn from SVG; regenerate `assets/icon/*` rather than editing pixels. Why: user wanted a ball in the logo.
- ScoreLine's Play listing text and graphics live in `play-store/scoreline/` (outside `scoreline/` so they don't trigger app builds); its privacy policy is the public route `src/routes/api/public/scoreline/privacy.ts`. Why: Play requires a hosted policy URL.
- The product is the Flutter app in `creator_ai/`; the root web template only hosts the app's server API routes (no web UI). Why: user ships a native Android app to Play Store.
- Android platform files are generated in CI (`flutter create` + `creator_ai/tool/patch_android.py`), not committed. Why: keeps Gradle/AGP versions matched to the CI Flutter version.
- State lives in a single `AppState` ChangeNotifier exposed via `AppScope` and persisted with shared_preferences. Why: on-device storage only, no extra state packages.
- Sign-in uses Firebase Auth (email/password) via `lib/services/auth_service.dart`, initialised from `lib/firebase_options.dart`; `AuthGate` is the app root. Why: real user accounts without a Gradle google-services plugin.
- Signed-in Firebase users enter the app and use its API without email-verification gating; trial deduplication still uses email and device. Why: production sign-up must not require an email link.
- Production CI requires passing analysis/tests and valid release signing, and offsets the workflow run number by 1000 for the Android version code. Why: prevent invalid production downloads and advance beyond testing builds.
- The mobile API uses the published project address. Why: installed phones need a publicly deployed server rather than a preview address.
- Sign-up field comparison uses the pure `AuthValidation` helper with focused tests. Why: reject mismatched passwords before contacting Firebase and test without a live account.
- Phone notifications use `flutter_local_notifications` with a daily repeat, mirrored in an on-device inbox in `AppState`. Why: no push backend needed.
- Shared Flutter backdrops and glass panels provide a Material surface beneath interactive children. Why: decorated ancestors otherwise hide ListTile ink and fail Flutter 3.50 widget checks.
- Credits, fal.ai generation and Google Play purchase verification live server-side in this repo's TanStack routes under `src/routes/api/public/app/*` (Firebase ID token auth, Lovable Cloud tables, FAL_KEY secret); the Flutter app calls them via `lib/services/api.dart`. The web UI itself stays unused. Why: AI keys and balances must never be in the APK.
- CI builds Android with JDK 21 and `patch_android.py` disables plugin `lintVital*` release tasks. Why: Android lint crashed on JDK 17 inside firebase_core (NoSuchMethodError List.removeLast), blocking release builds; app code is still gated by flutter analyze/tests.
- Credit prices live in `src/lib/billing.server.ts` (with the AI cost behind each) and are mirrored in the app (`imageCosts`, `musicCost`, `voiceCost`, talking/tool costs, `Products.plans`) with `test/credits_test.dart` keeping them in sync. Every action must earn ~1.7x its AI cost even at the cheapest credit price sold (yearly plan). Why: avoid losses.
- Free credits are bounded: daily credits only when balance < 20 (streak bonus every 7th day), invite codes once per account and device within 7 days of sign-up. Why: free users can't farm or hoard credits for expensive videos.
- Subscriptions (`pro_weekly`, `pro_yearly`) are verified server-side (`/subscription`, subscriptionsv2) and credited once per Google order id (monthly for yearly); the app re-syncs on launch. Why: renewals add credits without a push backend.
- Prompts are screened by `unsafePrompt` on the server and every creation has a Report button (emails support, hides locally). Why: Google Play AI-generated content policy.
- User photos are sent as data URIs only to fal.ai and never stored; creations stay on the device (no cloud library). Why: user's choice and privacy.

