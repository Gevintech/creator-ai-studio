// Server-only helpers for the Creator Ai mobile app API (credits + fal.ai generation).
import { createRemoteJWKSet, jwtVerify, importPKCS8, SignJWT } from "jose";

const FIREBASE_PROJECT = "creator-ai-76991";
const PACKAGE_NAME = "com.creatorai.pro";
const firebaseJwks = createRemoteJWKSet(
  new URL(
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com",
  ),
);

export const TRIAL_CREDITS = 30;

// ---------------- Models (fal.ai) ----------------
export const MODELS = {
  imageFast: "fal-ai/flux/schnell",
  image: "openai/gpt-image-2",
  imageEdit: "openai/gpt-image-2/edit",
  video: "alibaba/wan-3.0/text-to-video",
  videoFromPhoto: "alibaba/wan-3.0/image-to-video",
  song: "fal-ai/minimax-music/v2",
  instrumental: "fal-ai/lyria2",
  voice: "fal-ai/minimax/speech-02-hd",
  talking: "fal-ai/kling-video/ai-avatar/v2/standard",
  upscale: "fal-ai/esrgan",
  removeBg: "fal-ai/birefnet/v2",
} as const;

// ---------------- Credit prices ----------------
// Rule: every action must earn at least ~1.7x its AI cost even at the cheapest
// credit price we sell (yearly plan ~$0.0177/credit after Google's cut; packs $0.022+).
//   fast image   FLUX schnell     ~$0.003      ->  2 credits
//   standard     GPT Image 2 low  ~$0.006-0.02 ->  4 credits
//   HD           GPT Image 2 med  ~$0.05-0.08  -> 10 credits
//   ultra        GPT Image 2 high ~$0.21-0.25  -> 25 credits
//   video        Wan 3.0          ~$0.05-0.10/s
//   song         MiniMax Music v2 ~$0.03       -> 10 credits
//   instrumental Lyria 2          ~$0.10       -> 10 credits
//   voice-over   MiniMax Speech   ~$0.10/1k ch -> 5 credits (<=500 chars)
//   talking      TTS + Kling Avatar ~$0.056/s  -> 60 (<=150 chars) / 120 (<=300 chars)
//   upscale / remove bg (cheap compute)        -> 3 / 2 credits
export const IMAGE_COST: Record<string, number> = { fast: 2, low: 4, medium: 10, high: 25 };
export const VIDEO_COST: Record<string, number> = {
  "5_480p": 40,
  "10_480p": 80,
  "5_720p": 80,
  "10_720p": 170,
};
export const MUSIC_COST: Record<string, number> = { song: 10, instrumental: 10 };
export const VOICE_COST = 5;
export const TALKING_COST = { short: 60, long: 120 };
export const TALKING_SHORT_CHARS = 150;
export const UPSCALE_COST = 3;
export const REMOVE_BG_COST = 2;

// Free credits. Daily credits only top up small balances, so free users can't
// hoard them for expensive videos.
export const DAILY_CREDITS = 3;
export const DAILY_STREAK_BONUS = 10; // every 7th day in a row
export const DAILY_MAX_BALANCE = 20;
export const REFERRAL_CREDITS = 15;
export const REFERRAL_MAX_PER_USER = 50;

export const CREDIT_PACKS: Record<string, { credits: number; name: string }> = {
  credits_starter_100: { credits: 100, name: "Starter" },
  credits_creator_300: { credits: 300, name: "Creator" },
  credits_pro_700: { credits: 700, name: "Pro" },
  credits_premium_1500: { credits: 1500, name: "Premium" },
};

// Subscriptions (Google Play). Credits are added once per billing period.
export const SUBSCRIPTIONS: Record<string, { name: string; credits: number; perMonth: boolean }> = {
  pro_weekly: { name: "Pro Weekly", credits: 150, perMonth: false }, // granted each week
  pro_yearly: { name: "Pro Yearly", credits: 200, perMonth: true }, // granted each month
};

export const CHAT_MODEL = "google/gemini-2.5-flash-lite";
export const CHAT_COST = 1;

// ---------------- Content safety ----------------
const MINOR =
  /\b(child|children|kid|kids|minor|minors|underage|teen|teens|teenager|young girl|young boy|little girl|little boy|schoolgirl|schoolboy|loli|lolita|shota|toddler|baby)\b/i;
const SEXUAL =
  /\b(nude|nudes|naked|nsfw|porn|porno|pornographic|sex|sexual|erotic|hentai|lingerie|topless|bottomless|genital|genitals|nipples?|undress|undressed|stripping|onlyfans|xxx|fetish|bdsm)\b/i;
const VIOLENT =
  /\b(gore|beheading|beheaded|dismember|dismembered|mutilat\w*|suicide|self[- ]harm)\b/i;
const HATE = /\b(nazi propaganda|swastika|kkk|terrorist propaganda|isis flag)\b/i;
const CLOTHES_OFF =
  /\b(remove|take off|without)\s+(her|his|their|the)?\s*(clothes|clothing|dress|shirt|bra|underwear|bikini)\b/i;

/** Returns a reason when a prompt asks for content the app does not allow. */
export function unsafePrompt(text: string): string | null {
  const t = text.toLowerCase();
  if (SEXUAL.test(t) || CLOTHES_OFF.test(t)) {
    return MINOR.test(t)
      ? "This request is not allowed."
      : "Sexual or nude content is not allowed in Creator Ai.";
  }
  if (VIOLENT.test(t)) return "Graphic violence or self-harm content is not allowed.";
  if (HATE.test(t)) return "Hateful content is not allowed.";
  return null;
}

export type AppUser = { uid: string; email: string; emailVerified: boolean };

export function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

export async function requireUser(request: Request): Promise<AppUser | Response> {
  const token = request.headers.get("authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "Please sign in." }, 401);
  try {
    const { payload } = await jwtVerify(token, firebaseJwks, {
      issuer: `https://securetoken.google.com/${FIREBASE_PROJECT}`,
      audience: FIREBASE_PROJECT,
    });
    if (!payload.sub || typeof payload["email"] !== "string")
      return json({ error: "Please sign in." }, 401);
    return {
      uid: payload.sub,
      email: payload["email"] as string,
      emailVerified: payload["email_verified"] === true,
    };
  } catch {
    return json({ error: "Your session expired. Please sign in again." }, 401);
  }
}

export async function db() {
  const { supabaseAdmin } = await import("@/integrations/supabase/client.server");
  return supabaseAdmin;
}

function normalizeEmail(email: string) {
  const [local = "", domain = ""] = email.trim().toLowerCase().split("@");
  let l = local.split("+")[0] ?? "";
  if (domain === "gmail.com" || domain === "googlemail.com") l = l.replace(/\./g, "");
  return `${l}@${domain === "googlemail.com" ? "gmail.com" : domain}`;
}

/** Creates the account row and grants the one-time free trial when eligible. */
export async function ensureAccount(user: AppUser, deviceId: string | null) {
  const sb = await db();
  await sb
    .from("accounts")
    .upsert({ uid: user.uid, email: user.email }, { onConflict: "uid", ignoreDuplicates: true });
  const { data: acct } = await sb
    .from("accounts")
    .select("credits, trial_granted")
    .eq("uid", user.uid)
    .single();
  let trialMessage: string | null = null;
  if (acct && !acct.trial_granted && deviceId && deviceId.length >= 8) {
    // Mark first so concurrent calls cannot double-grant.
    const { data: marked } = await sb
      .from("accounts")
      .update({ trial_granted: true })
      .eq("uid", user.uid)
      .eq("trial_granted", false)
      .select("uid");
    if (marked && marked.length) {
      const keys = [`email:${normalizeEmail(user.email)}`, `device:${deviceId}`];
      const { error } = await sb
        .from("trial_claims")
        .insert(keys.map((key) => ({ key, uid: user.uid })));
      if (!error) {
        await sb.rpc("apply_credits", {
          _uid: user.uid,
          _delta: TRIAL_CREDITS,
          _kind: "trial",
          _description: "Free trial credits",
          _ref: null as unknown as string,
        });
        trialMessage = `You received ${TRIAL_CREDITS} free credits.`;
      } else {
        trialMessage = "The free trial was already used on this device or email.";
      }
    }
  }
  return trialMessage;
}

/** A user's invite code: the start of their account id. */
export const inviteCodeFor = (uid: string) => uid.slice(0, 10).toUpperCase();

export async function getBalance(uid: string) {
  const sb = await db();
  const { data } = await sb.from("accounts").select("credits").eq("uid", uid).single();
  return data?.credits ?? 0;
}

// ---------------- fal.ai ----------------
function falHeaders() {
  const key = process.env["FAL_KEY"];
  if (!key) throw new Error("FAL_KEY missing");
  return { Authorization: `Key ${key}`, "Content-Type": "application/json" };
}

export async function falSubmit(model: string, input: Record<string, unknown>) {
  const res = await fetch(`https://queue.fal.run/${model}`, {
    method: "POST",
    headers: falHeaders(),
    body: JSON.stringify(input),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`fal submit failed [${res.status}]: ${text.slice(0, 300)}`);
  const body = JSON.parse(text) as { request_id: string; status_url: string; response_url: string };
  return body;
}

export async function falStatus(statusUrl: string) {
  const res = await fetch(statusUrl, { headers: falHeaders() });
  if (!res.ok) return { status: "ERROR", detail: `status ${res.status}` };
  return (await res.json()) as { status: string };
}

export async function falResult(responseUrl: string) {
  const res = await fetch(responseUrl, { headers: falHeaders() });
  const text = await res.text();
  if (!res.ok) return { ok: false as const, error: text.slice(0, 300) };
  return { ok: true as const, body: JSON.parse(text) as Record<string, any> };
}

// ---------------- Google Play purchase verification ----------------
async function playAccessToken(): Promise<string | null> {
  const raw = process.env["GOOGLE_PLAY_SERVICE_ACCOUNT"];
  if (!raw) return null;
  const sa = JSON.parse(raw) as { client_email: string; private_key: string };
  const key = await importPKCS8(sa.private_key, "RS256");
  const now = Math.floor(Date.now() / 1000);
  const assertion = await new SignJWT({ scope: "https://www.googleapis.com/auth/androidpublisher" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);
  const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!tokenRes.ok) return null;
  return ((await tokenRes.json()) as { access_token: string }).access_token;
}

export async function verifyPlayPurchase(productId: string, purchaseToken: string) {
  if (!process.env["GOOGLE_PLAY_SERVICE_ACCOUNT"]) {
    return { ok: false as const, error: "Purchases are not set up yet. Please try again later." };
  }
  const access_token = await playAccessToken();
  if (!access_token) return { ok: false as const, error: "Could not verify the purchase." };
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE_NAME}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${access_token}` } });
  if (!res.ok) return { ok: false as const, error: "This purchase could not be verified." };
  const p = (await res.json()) as { purchaseState?: number };
  if (p.purchaseState !== 0)
    return { ok: false as const, error: "This purchase is not completed." };
  return { ok: true as const };
}

export type PlaySubscription = {
  active: boolean;
  productId: string | null;
  orderId: string | null;
  expiry: string | null;
  autoRenewing: boolean;
};

/** Reads a subscription from Google Play (subscriptionsv2). */
export async function verifyPlaySubscription(purchaseToken: string) {
  if (!process.env["GOOGLE_PLAY_SERVICE_ACCOUNT"]) {
    return {
      ok: false as const,
      error: "Subscriptions are not set up yet. Please try again later.",
    };
  }
  const access_token = await playAccessToken();
  if (!access_token) return { ok: false as const, error: "Could not verify the subscription." };
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE_NAME}/purchases/subscriptionsv2/tokens/${encodeURIComponent(purchaseToken)}`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${access_token}` } });
  if (!res.ok) return { ok: false as const, error: "This subscription could not be verified." };
  const s = (await res.json()) as {
    subscriptionState?: string;
    latestOrderId?: string;
    lineItems?: {
      productId?: string;
      expiryTime?: string;
      autoRenewingPlan?: { autoRenewEnabled?: boolean };
    }[];
  };
  const item = s.lineItems?.[0];
  const state = s.subscriptionState ?? "";
  const active =
    state === "SUBSCRIPTION_STATE_ACTIVE" || state === "SUBSCRIPTION_STATE_IN_GRACE_PERIOD";
  const sub: PlaySubscription = {
    active: active && !!item?.expiryTime && new Date(item.expiryTime).getTime() > Date.now(),
    productId: item?.productId ?? null,
    orderId: s.latestOrderId ?? null,
    expiry: item?.expiryTime ?? null,
    autoRenewing: item?.autoRenewingPlan?.autoRenewEnabled === true,
  };
  return { ok: true as const, sub };
}

/** Runs a quick fal.ai model synchronously (used for text-to-speech before a talking video). */
export async function falRun(model: string, input: Record<string, unknown>) {
  const res = await fetch(`https://fal.run/${model}`, {
    method: "POST",
    headers: falHeaders(),
    body: JSON.stringify(input),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`fal run failed [${res.status}]: ${text.slice(0, 300)}`);
  return JSON.parse(text) as Record<string, any>;
}

/** Every media URL in a fal.ai result (images list, or a single image/video/audio file). */
export function resultUrls(body: Record<string, any>): string[] {
  if (Array.isArray(body["images"])) {
    return (body["images"] as { url?: string }[])
      .map((i) => i?.url)
      .filter((u): u is string => typeof u === "string");
  }
  for (const k of ["image", "video", "audio", "audio_file"]) {
    const url = body[k]?.url;
    if (typeof url === "string") return [url];
  }
  return [];
}
