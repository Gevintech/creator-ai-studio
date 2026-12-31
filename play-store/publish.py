#!/usr/bin/env python3
"""Publishes ScoreMate to Google Play with the Play Developer API.

Needs the service-account JSON key of a Play Console user with release and
monetisation rights, in the environment variable PLAY_SERVICE_ACCOUNT_JSON.

  python3 play-store/publish.py --aab app-release.aab   # upload a build to the track in publish.json
  python3 play-store/publish.py --listing               # store text, icon, feature graphic, screenshots
  python3 play-store/publish.py --premium               # ScoreMate Premium subscription (remove ads)

Steps can be combined. Settings: play-store/scoreline/publish.json.
"""

import argparse
import json
import os
import re
import sys
import time
from pathlib import Path

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

ROOT = Path(__file__).resolve().parent
STORE = ROOT / "scoreline"
API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"
REGIONS_VERSION = {"regionsVersion.version": "2022/02"}  # replaced by the version Play converts prices with

# Must match scoreline/lib/services/billing.dart.
PREMIUM_ID = "scoremate_premium"
TRIAL_OFFER = "freetrial"


class PlayError(Exception):
    pass


class Play:
    def __init__(self, package):
        raw = os.environ.get("PLAY_SERVICE_ACCOUNT_JSON", "").strip()
        if not raw:
            raise PlayError("PLAY_SERVICE_ACCOUNT_JSON is not set.")
        info = json.loads(raw)
        creds = service_account.Credentials.from_service_account_info(
            info, scopes=["https://www.googleapis.com/auth/androidpublisher"])
        self.s = AuthorizedSession(creds)
        self.pkg = package
        print(f"Signed in as {info.get('client_email')}")

    def call(self, method, path, body=None, params=None, ok404=False, base=API, data=None, headers=None):
        url = f"{base}/{self.pkg}{path}"
        for attempt in range(4):
            r = self.s.request(method, url, json=body if data is None else None, data=data,
                               params=params, headers=headers, timeout=900)
            if r.status_code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(5 * (attempt + 1))
                continue
            break
        if ok404 and r.status_code == 404:
            return None
        if r.status_code >= 400:
            try:
                msg = r.json().get("error", {}).get("message", r.text)
            except ValueError:
                msg = r.text
            raise PlayError(f"{method} {path.split('?')[0]} -> {r.status_code}: {msg}")
        return r.json() if r.content else {}


# ---------- store listing text (from LISTING.md) ----------

def listing_block(label):
    text = (STORE / "LISTING.md").read_text(encoding="utf-8")
    i = text.find(f"**{label}**")
    if i < 0:
        raise PlayError(f"'{label}' not found in LISTING.md")
    m = re.search(r"```\n(.*?)\n```", text[i:], re.S)
    if not m:
        raise PlayError(f"No text block after '{label}' in LISTING.md")
    return m.group(1).strip()


def settings():
    return json.loads((STORE / "publish.json").read_text(encoding="utf-8"))


# ---------- one edit: build, listing, graphics ----------

def publish_edit(play, aab=None, listing=False, cfg=None):
    cfg = cfg or settings()
    edit = play.call("POST", "/edits", {})["id"]
    e = f"/edits/{edit}"
    details = play.call("GET", f"{e}/details")
    lang = details.get("defaultLanguage") or "en-US"
    print(f"Edit {edit} (store language {lang})")
    changed = False

    if aab:
        track = cfg.get("track", "production")
        existing = set()
        for t in play.call("GET", f"{e}/tracks").get("tracks", []):
            for rel in t.get("releases", []):
                existing.update(int(v) for v in rel.get("versionCodes", []))
        print(f"Uploading {aab} ({Path(aab).stat().st_size // 1024} KB)…")
        try:
            bundle = play.call("POST", f"{e}/bundles", base=UPLOAD, params={"uploadType": "media"},
                               data=Path(aab).read_bytes(), headers={"Content-Type": "application/octet-stream"})
            code = int(bundle["versionCode"])
        except PlayError as err:
            if "already been used" in str(err):
                print(f"::notice::This build is already on Google Play; nothing to upload. ({err})")
                code = None
            else:
                raise
        if code is not None and code in existing:
            print(f"::notice::Version {code} is already on Google Play; the release is left as it is.")
            code = None
        if code is not None:
            if existing and code <= max(existing):
                raise PlayError(f"Version code {code} is not above the newest on Play ({max(existing)}).")
            fraction = float(cfg.get("rollout", 1.0))
            release = {
                "name": f"{cfg.get('versionName', '')} ({code})".strip(),
                "versionCodes": [str(code)],
                "status": "completed" if fraction >= 1 else "inProgress",
                "releaseNotes": [{"language": lang, "text": listing_block("Release notes")[:500]}],
            }
            if fraction < 1:
                release["userFraction"] = fraction
            play.call("PUT", f"{e}/tracks/{track}", {"track": track, "releases": [release]})
            print(f"Version {code} added to the {track} track ({fraction:.0%} rollout).")
            changed = True

    if listing:
        site = cfg.get("website")
        if site and details.get("contactWebsite") != site:
            try:
                play.call("PATCH", f"{e}/details", {"contactWebsite": site})
                print(f"Website set to {site} (AdMob reads app-ads.txt there)")
            except Exception as err:  # never block the release for the website field
                print(f"::warning::Could not set the website: {err}")
        title = listing_block("App name")
        short = listing_block("Short description")
        full = listing_block("Full description")
        for name, value, limit in (("title", title, 30), ("short description", short, 80), ("full description", full, 4000)):
            if len(value) > limit:
                raise PlayError(f"The {name} is {len(value)} characters; Play allows {limit}.")
        play.call("PUT", f"{e}/listings/{lang}",
                  {"language": lang, "title": title, "shortDescription": short, "fullDescription": full})
        print(f"Store text updated: {title}")
        images = {
            "icon": [STORE / "icon-512.png"],
            "featureGraphic": [STORE / "feature-graphic-1024x500.png"],
            "phoneScreenshots": sorted(STORE.glob("screenshot-*.png")),
        }
        for kind, files in images.items():
            play.call("DELETE", f"{e}/listings/{lang}/{kind}")
            for f in files:
                play.call("POST", f"{e}/listings/{lang}/{kind}", base=UPLOAD, params={"uploadType": "media"},
                          data=f.read_bytes(), headers={"Content-Type": "image/png"})
            print(f"Uploaded {len(files)} {kind}")
        changed = True

    if not changed:
        play.call("DELETE", e)
        print("Nothing to change.")
        return
    play.call("POST", f"{e}:validate")
    try:
        play.call("POST", f"{e}:commit")
        print("Committed: Google Play reviews the changes, usually within a few hours to a few days.")
    except PlayError as err:
        if "changesNotSentForReview" not in str(err):
            raise
        play.call("POST", f"{e}:commit", params={"changesNotSentForReview": "true"})
        print("::warning::Saved, but Play needs you to press 'Send for review' in Play Console → Publishing overview.")


# ---------- ScoreMate Premium subscription ----------

def money(usd):
    units, cents = divmod(round(usd * 100), 100)
    return {"currencyCode": "USD", "units": str(units), "nanos": cents * 10_000_000}


def base_plan(play, plan_id, period, usd):
    conv = play.call("POST", "/pricing:convertRegionPrices", {"price": money(usd)})
    version = conv.get("regionVersion", {}).get("version")
    if version:
        REGIONS_VERSION["regionsVersion.version"] = version
    regional = [{"regionCode": code, "newSubscriberAvailability": True, "price": p["price"]}
                for code, p in sorted(conv.get("convertedRegionPrices", {}).items())]
    other = conv.get("convertedOtherRegionsPrice", {})
    plan = {
        "basePlanId": plan_id,
        "autoRenewingBasePlanType": {
            "billingPeriodDuration": period,
            "gracePeriodDuration": "P3D" if period == "P1M" else "P7D",
            "resubscribeState": "RESUBSCRIBE_STATE_ACTIVE",
            "prorationMode": "SUBSCRIPTION_PRORATION_MODE_CHARGE_ON_NEXT_BILLING_DATE",
            "legacyCompatible": False,
        },
        "regionalConfigs": regional,
    }
    if other:
        plan["otherRegionsConfig"] = {"usdPrice": other["usdPrice"], "eurPrice": other["eurPrice"],
                                      "newSubscriberAvailability": True}
    return plan


def setup_premium(play, cfg=None):
    cfg = (cfg or settings())["premium"]
    path = f"/subscriptions/{PREMIUM_ID}"
    wanted = {"monthly": ("P1M", cfg["monthlyUsd"]), "yearly": ("P1Y", cfg["yearlyUsd"])}
    listing = {
        "languageCode": "en-US",
        "title": "ScoreMate Premium",
        "benefits": ["No ads anywhere", "No full-screen ads", "Support ScoreMate"],
        "description": "Remove all ads from ScoreMate.",
    }
    sub = play.call("GET", path, ok404=True)
    # Learn Play's current regions version (needed for every create/patch, even with no new plans).
    base_plan(play, "probe", "P1M", 1)
    print(f"Regions version {REGIONS_VERSION['regionsVersion.version']}")
    if sub is None:
        plans = [base_plan(play, pid, period, usd) for pid, (period, usd) in wanted.items()]
        params = {"productId": PREMIUM_ID, **REGIONS_VERSION}
        sub = play.call("POST", "/subscriptions", {"packageName": play.pkg, "productId": PREMIUM_ID,
                                                   "listings": [listing], "basePlans": plans}, params=params)
        print(f"Created subscription {PREMIUM_ID}: monthly ${cfg['monthlyUsd']}, yearly ${cfg['yearlyUsd']}")
    else:
        have = {b["basePlanId"] for b in sub.get("basePlans", [])}
        missing = [base_plan(play, pid, period, usd) for pid, (period, usd) in wanted.items() if pid not in have]
        if missing:
            sub["basePlans"] = sub.get("basePlans", []) + missing
            sub = play.call("PATCH", path, sub, params={"updateMask": "basePlans", **REGIONS_VERSION})
            print(f"Added base plans: {', '.join(b['basePlanId'] for b in missing)}")
        else:
            print(f"Subscription {PREMIUM_ID} already exists (prices are kept; change them in Play Console).")

    for b in sub.get("basePlans", []):
        if b["basePlanId"] in wanted and b.get("state") != "ACTIVE":
            play.call("POST", f"{path}/basePlans/{b['basePlanId']}:activate",
                      {"packageName": play.pkg, "productId": PREMIUM_ID, "basePlanId": b["basePlanId"]})
            print(f"Activated base plan {b['basePlanId']}")

    # 1-week free trial on the yearly plan, for people who never had Premium.
    yearly = next(b for b in sub["basePlans"] if b["basePlanId"] == "yearly")
    offer_path = f"{path}/basePlans/yearly/offers/{TRIAL_OFFER}"
    offer = play.call("GET", offer_path, ok404=True)
    if offer is None:
        regions = [c["regionCode"] for c in yearly.get("regionalConfigs", [])]
        body = {
            "packageName": play.pkg, "productId": PREMIUM_ID, "basePlanId": "yearly", "offerId": TRIAL_OFFER,
            "phases": [{
                "recurrenceCount": 1,
                "duration": f"P{int(cfg.get('trialDays', 7)) // 7}W" if int(cfg.get("trialDays", 7)) % 7 == 0
                else f"P{int(cfg.get('trialDays', 7))}D",
                "regionalConfigs": [{"regionCode": r, "free": {}} for r in regions],
                "otherRegionsConfig": {"free": {}},
            }],
            "targeting": {"acquisitionRule": {"scope": {"thisSubscription": {}}}},
            "regionalConfigs": [{"regionCode": r, "newSubscriberAvailability": True} for r in regions],
            "otherRegionsConfig": {"otherRegionsNewSubscriberAvailability": True},
        }
        offer = play.call("POST", f"{path}/basePlans/yearly/offers", body,
                          params={"offerId": TRIAL_OFFER, **REGIONS_VERSION})
        print(f"Created {cfg.get('trialDays', 7)}-day free trial on the yearly plan")
    if offer.get("state") != "ACTIVE":
        play.call("POST", f"{offer_path}:activate", {"packageName": play.pkg, "productId": PREMIUM_ID,
                                                     "basePlanId": "yearly", "offerId": TRIAL_OFFER})
        print("Activated the free trial")


# ---------- old subscriptions ----------

def retire(play, product_ids):
    """Deactivates every base plan of these subscriptions: no new sign-ups.
    People already subscribed keep their subscription (Google keeps billing them)."""
    for pid in product_ids:
        sub = play.call("GET", f"/subscriptions/{pid}", ok404=True)
        if sub is None:
            print(f"{pid}: not found on Google Play (nothing to do)")
            continue
        for b in sub.get("basePlans", []):
            bp, state = b["basePlanId"], b.get("state")
            if state == "ACTIVE":
                play.call("POST", f"/subscriptions/{pid}/basePlans/{bp}:deactivate",
                          {"packageName": play.pkg, "productId": pid, "basePlanId": bp})
                print(f"{pid} / {bp}: deactivated")
            else:
                print(f"{pid} / {bp}: already {state}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--aab", help="App bundle to upload")
    ap.add_argument("--listing", action="store_true", help="Update store text and graphics")
    ap.add_argument("--premium", action="store_true", help="Create/activate ScoreMate Premium")
    ap.add_argument("--retire", help="Comma-separated subscription ids whose base plans to deactivate")
    a = ap.parse_args()
    cfg = settings()
    try:
        play = Play(cfg.get("package", "com.creatorai.pro"))
        if a.retire:
            retire(play, [x.strip() for x in a.retire.split(",") if x.strip()])
        if a.premium:
            setup_premium(play, cfg)
        if a.aab or a.listing:
            publish_edit(play, aab=a.aab, listing=a.listing, cfg=cfg)
    except PlayError as err:
        print(f"::error::{err}")
        sys.exit(1)


if __name__ == "__main__":
    main()
