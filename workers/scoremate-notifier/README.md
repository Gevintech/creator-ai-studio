# ScoreMate notifier

A Cloudflare Worker that runs every minute and sends ScoreMate's push notifications
through Firebase Cloud Messaging (FCM). Because the server sends them, phones get
alerts even when the app is closed, like Flashscore.

What it does each minute:

1. **Admin pushes**: sends messages queued from the admin app (`/push/outbox` in the
   Realtime Database), now or at their scheduled time, to everyone, news subscribers,
   a team's followers or a match.
2. **Match alerts**: reads the football API's `/live`, compares it with the last
   minute and sends goal, disallowed goal, red card, kick-off, half-time and full-time
   alerts (with the scorer's name) to topics:
   `team_{id}_{kind}`, `match_{id}_{kind}` and, for matches the admin features,
   `featured_{kind}`. One message per alert reaches every phone that follows either
   team or rang the match bell.
3. **Status**: writes `/notifier/status` and a 7-day log (`/notifier/log`) that the
   admin app shows.

The app subscribes each phone to the topics it needs. A phone must open ScoreMate
once (to register) before it can receive alerts.

## One-time setup

1. **Firebase service account.** Firebase console → project *creator-ai-76991* →
   Project settings → Service accounts → *Generate new private key*. Keep the JSON
   file private; never commit it.
2. **Cloud Messaging API.** In the same project, make sure *Firebase Cloud Messaging
   API (V1)* is enabled (Project settings → Cloud Messaging).
3. **Database rules.** Publish `database.rules.json` from the repository root
   (Realtime Database → Rules), so the admin app can queue pushes and read the log.
4. **Deploy**, either way:
   - *GitHub Actions (easiest):* add the repository secrets `CLOUDFLARE_API_TOKEN`
     (Cloudflare → My Profile → API Tokens → "Edit Cloudflare Workers"),
     `CLOUDFLARE_ACCOUNT_ID` and `FIREBASE_SERVICE_ACCOUNT` (the whole JSON file),
     then run **Deploy ScoreMate notifier** from the Actions tab.
   - *From a computer:* in this folder run
     `npx wrangler deploy -c wrangler.toml` and then
     `npx wrangler secret put FIREBASE_SERVICE_ACCOUNT -c wrangler.toml` (paste the JSON).

Check it works: the admin app's Dashboard shows "Notifier running" with the last
check time, and Match alerts → "Sent today" lists what was sent.

## Settings (`wrangler.toml`)

- `CYCLES`: checks per minute. `1` fits the Workers free plan (50 outgoing requests
  per run). On the paid plan use `2` or `3` for faster alerts.
- `MAX_SENDS`: notifications per check; extra alerts wait for the next check and
  are dropped if older than 10 minutes.
- `API_URL`: the football API (the admin's *Main API URL* setting overrides it).

## Tests

`npm test` (Node 20+). No network needed.

## Is it working?

Open https://scoremate-notifier.gevintechsolutions.workers.dev/check in a browser. It says
which step fails (key, Google, database) in plain words and never shows the key.

If the GitHub secret `FIREBASE_SERVICE_ACCOUNT` is set, every deploy copies it over the key
saved in Cloudflare. Keep the current key in GitHub secrets (or delete that secret and keep it
only in Cloudflare), never an old one.
