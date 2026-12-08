// Server-only helpers for the Creator Ai mobile app API (credits + fal.ai generation).
import { createRemoteJWKSet, jwtVerify, importPKCS8, SignJWT } from "jose";

const FIREBASE_PROJECT = "creator-ai-76991";
const PACKAGE_NAME = "com.creatorai.pro";
const firebaseJwks = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"),
);

export const TRIAL_CREDITS = 30;
export const IMAGE_MODEL = "openai/gpt-image-2";
export const VIDEO_MODEL = "alibaba/wan-3.0/text-to-video";
// Photo inputs: edit/restyle a photo, and animate a photo into a video.
export const IMAGE_EDIT_MODEL = "openai/gpt-image-2/edit";
export const VIDEO_I2V_MODEL = "alibaba/wan-3.0/image-to-video";
// Free daily credits, claimable once per UTC day.
export const DAILY_CREDITS = 3;

export const CREDIT_PACKS: Record<string, { credits: number; name: string }> = {
  credits_starter_100: { credits: 100, name: "Starter" },
  credits_creator_300: { credits: 300, name: "Creator" },
  credits_pro_700: { credits: 700, name: "Pro" },
  credits_premium_1500: { credits: 1500, name: "Premium" },
};

export const CHAT_MODEL = "google/gemini-2.5-flash-lite";
export const CHAT_COST = 1;
export const IMAGE_COST: Record<string, number> = { low: 5, medium: 10, high: 20 };
export const VIDEO_COST: Record<string, number> = { "5_480p": 40, "10_480p": 80, "5_720p": 80, "10_720p": 170 };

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
    if (!payload.sub || typeof payload["email"] !== "string") return json({ error: "Please sign in." }, 401);
    return { uid: payload.sub, email: payload["email"] as string, emailVerified: payload["email_verified"] === true };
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
  await sb.from("accounts").upsert({ uid: user.uid, email: user.email }, { onConflict: "uid", ignoreDuplicates: true });
  const { data: acct } = await sb.from("accounts").select("credits, trial_granted").eq("uid", user.uid).single();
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
      const { error } = await sb.from("trial_claims").insert(keys.map((key) => ({ key, uid: user.uid })));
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
export async function verifyPlayPurchase(productId: string, purchaseToken: string) {
  const raw = process.env["GOOGLE_PLAY_SERVICE_ACCOUNT"];
  if (!raw) return { ok: false as const, error: "Purchases are not set up yet. Please try again later." };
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
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!tokenRes.ok) return { ok: false as const, error: "Could not verify the purchase." };
  const { access_token } = (await tokenRes.json()) as { access_token: string };
  const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE_NAME}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(purchaseToken)}`;
  const res = await fetch(url, { headers: { Authorization: `Bearer ${access_token}` } });
  if (!res.ok) return { ok: false as const, error: "This purchase could not be verified." };
  const p = (await res.json()) as { purchaseState?: number };
  if (p.purchaseState !== 0) return { ok: false as const, error: "This purchase is not completed." };
  return { ok: true as const };
}
