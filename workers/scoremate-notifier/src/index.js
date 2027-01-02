// ScoreMate notifier. Runs every minute (Cloudflare cron):
//  1. sends pushes the admin queued in the Realtime Database (/push/outbox)
//  2. compares the football API's live list with the last run and sends match
//     alerts (goal, red card, kick-off, half-time, full-time) to FCM topics
//  3. writes its status and a log for the admin app (/notifier)
// Phones receive alerts even when ScoreMate is closed: Android shows FCM
// notification messages itself.

import { cardResponse, cardUrl } from './card.js';
import { alertBody, diff, digest, finalAlert, lastEventText, snapshot, topicsFor, adminTopic, DEFAULT_BIG_LEAGUES } from './diff.js';
import { buildMessage, send } from './fcm.js';
import { accessToken } from './google.js';
import { Rtdb } from './rtdb.js';
import { TSDB_LEAGUES, fetchLeague, pickStale, publicPayload } from './fixtures.js';

const int = (v, d) => {
  const n = parseInt(String(v ?? ''), 10);
  return Number.isFinite(n) ? n : d;
};
const dayKey = (t) => new Date(t).toISOString().slice(0, 10).replace(/-/g, '');
const list = (v) => (Array.isArray(v) ? v : v && typeof v === 'object' ? Object.values(v) : []);

/**
 * Calls the football API. Cloudflare does not let a Worker fetch another Worker of the
 * same account through its workers.dev address (error 1042), so when the API Worker is
 * bound as a service (wrangler.toml [[services]] binding = "API") that binding is used.
 */
const SELF_URL = 'https://scoremate-notifier.gevintechsolutions.workers.dev';

export function apiFetch(env, url, init, fetchImpl = fetch) {
  const base = String(env.API_URL || '').replace(/\/$/, '');
  if (env.API && typeof env.API.fetch === 'function' && base && String(url).startsWith(base)) {
    return env.API.fetch(new Request(url, init));
  }
  return fetchImpl(url, init);
}

/** The newest headline (last 24 h) not sent yet, or null. Larger BBC picture for the notification. */
export function pickNews(body, sent, now) {
  const items = body && Array.isArray(body.items) ? body.items : Array.isArray(body) ? body : [];
  const seen = new Set(sent || []);
  const fresh = items
    .filter((n) => n && typeof n.title === 'string' && n.title.trim() && typeof n.link === 'string' && n.link.startsWith('https://'))
    .filter((n) => !seen.has(n.link))
    .map((n) => ({ ...n, at: Number(n.ts) * 1000 || 0 }))
    .filter((n) => !n.at || now - n.at < 24 * 3600 * 1000)
    .sort((a, b) => b.at - a.at);
  const n = fresh[0];
  if (!n) return null;
  const img = typeof n.image === 'string' && n.image.startsWith('https://') ? n.image.replace(/\/ace\/standard\/\d+\//, '/ace/standard/976/') : '';
  return { title: n.title.trim(), body: String(n.description || '').trim().slice(0, 240), link: n.link, image: img };
}

/** Calls the backup feed Worker, through its service binding (FEED) when there is one. */
export function feedFetch(env, url, fetchImpl = fetch) {
  const init = { headers: { accept: 'application/json' } };
  const base = String(env.FEED_URL || '').replace(/\/$/, '');
  if (env.FEED && typeof env.FEED.fetch === 'function' && base && String(url).startsWith(base)) return env.FEED.fetch(new Request(url, init));
  return fetchImpl(url, init);
}

/** Reads the service account secret, forgiving common paste mistakes. Throws a plain-words error. */
export function readServiceAccount(raw) {
  let text = String(raw || '').trim();
  if (!text) throw new Error('The FIREBASE_SERVICE_ACCOUNT secret is empty or missing');
  // Pasted wrapped in quotes, or as an escaped JSON string.
  if (text.startsWith('"') && text.endsWith('"')) {
    try {
      text = JSON.parse(text);
    } catch {
      text = text.slice(1, -1);
    }
  }
  let sa;
  try {
    sa = JSON.parse(text);
  } catch {
    throw new Error('The FIREBASE_SERVICE_ACCOUNT secret is not the whole JSON key file: paste everything from { to }');
  }
  if (!sa || typeof sa !== 'object' || !sa.client_email || !sa.private_key) {
    throw new Error('The FIREBASE_SERVICE_ACCOUNT secret has no client_email or private_key: use the key file from Firebase > Project settings > Service accounts');
  }
  // A key whose line breaks were pasted as the two characters \ and n.
  if (!sa.private_key.includes('\n') && sa.private_key.includes('\\n')) sa.private_key = sa.private_key.replace(/\\n/g, '\n');
  return sa;
}

/**
 * Safe self-check for the admin (GET /check): says which step fails, in plain words.
 * Returns no part of the key; only the project id, which is public anyway.
 */
export async function check(env, fetchImpl = fetch) {
  const out = { service: 'scoremate-notifier', key: '', project: '', google: '', database: '', api: '', lastRun: null, lastError: '', ok: false };
  let sa;
  try {
    sa = readServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
    out.key = 'OK: key file found';
    out.project = sa.project_id || '';
    if (env.FIREBASE_PROJECT_ID && sa.project_id && sa.project_id !== env.FIREBASE_PROJECT_ID) {
      out.key = `Wrong project: this key is for "${sa.project_id}", ScoreMate uses "${env.FIREBASE_PROJECT_ID}"`;
      return out;
    }
  } catch (e) {
    out.key = String(e.message || e);
    return out;
  }
  let token;
  try {
    token = await accessToken(sa, fetchImpl);
    out.google = 'OK: Google accepted the key';
  } catch (e) {
    const m = String(e.message || e);
    out.google = /invalid_grant|JWT Signature|account not found/i.test(m)
      ? 'Google refused the key (it was deleted or replaced). Make a new key in Firebase and save it in Cloudflare AND in GitHub secrets. Details: ' + m
      : 'Google sign-in failed: ' + m;
    return out;
  }
  try {
    const db = new Rtdb(env.RTDB_URL, token, fetchImpl);
    const st = await db.get('notifier/status');
    out.database = 'OK: Firebase database reachable';
    out.lastRun = st && st.lastRun ? new Date(st.lastRun).toISOString() : null;
    out.lastError = (st && st.error) || '';
    if (st) out.lastStats = `${st.liveMatches ?? 0} live matches watched, ${st.alerts ?? 0} alerts found, ${st.sent ?? 0} sent, ${st.failed ?? 0} failed`;
    try {
      const day = new Date().toISOString().slice(0, 10).replace(/-/g, '');
      const log = (await db.get(`notifier/log/${day}`)) || {};
      const items = Object.values(log);
      const goals = items.filter((e) => e && /goal/i.test(String(e.kind || e.title || ''))).length;
      out.today = `${items.length} notifications sent today (${goals} goal alerts)`;
      const who = (e) => {
        const to = String(e.to || e.topic || '');
        if (!to) return '';
        if (to === 'all') return 'everyone';
        if (to === 'news') return 'everyone with news on';
        if (to.includes('featured_')) return 'everyone (big match) + followers';
        return 'followers of the teams/match only';
      };
      out.recent = items
        .filter((e) => e && e.at)
        .sort((a, b) => b.at - a.at)
        .slice(0, 12)
        .map((e) => `${new Date(e.at).toISOString().slice(11, 16)} UTC · ${e.ok === false ? 'FAILED · ' : ''}${String(e.title || e.kind || '').slice(0, 70)}${who(e) ? ` → ${who(e)}` : ''}`);
    } catch {}
  } catch (e) {
    out.database = 'Database failed: ' + String(e.message || e);
    return out;
  }
  const via = env.API && typeof env.API.fetch === 'function' ? 'service binding' : 'public address';
  try {
    const r = await apiFetch(env, `${String(env.API_URL || '').replace(/\/$/, '')}/live`, { headers: { accept: 'application/json' } }, fetchImpl);
    const body = await r.text();
    if (r.ok) {
      let n = 0;
      try {
        n = Object.keys(snapshot(JSON.parse(body))).length;
      } catch {}
      out.api = `OK via ${via}: ${n} live match${n === 1 ? '' : 'es'} now`;
      out.ok = true;
    } else {
      out.api = `Football API answered HTTP ${r.status} via ${via}: ${body.slice(0, 160)}`;
    }
  } catch (e) {
    out.api = `Football API request failed via ${via}: ${String(e.message || e).slice(0, 160)}`;
  }
  return out;
}

/** Sends the admin's queued pushes (/push/outbox). Claims each one first so a cron run
 *  and a "send now" request don't both send it. */
async function outboxPass({ db, now, doSend, status }) {
  const outbox = (await db.get('push/outbox', '?orderBy=%22status%22&equalTo=%22pending%22&limitToFirst=5')) || {};
  for (const [key, p] of Object.entries(outbox)) {
    if (!p || p.status !== 'pending') continue;
    if (p.sendAt && p.sendAt > now) continue; // scheduled for later
    await db.patch('', { [`push/outbox/${key}/status`]: 'sending' });
    const topic = adminTopic(p.target, p.targetId);
    const update = {};
    if (!topic || !p.title) {
      update[`push/outbox/${key}/status`] = 'error';
      update[`push/outbox/${key}/error`] = 'Missing title or target';
    } else {
      const payload = buildMessage({
        topics: [topic],
        title: String(p.title).slice(0, 120),
        body: String(p.body || '').slice(0, 400),
        data: { kind: 'admin', matchId: p.matchId || (p.target === 'match' ? p.targetId : ''), link: p.link || '' },
        ttlSeconds: 6 * 3600,
        image: typeof p.image === 'string' && p.image.startsWith('https://') ? p.image : undefined,
      });
      const ok = await doSend(payload, { kind: 'admin', title: p.title, body: p.body || '', topic });
      update[`push/outbox/${key}/status`] = ok ? 'sent' : 'error';
      update[`push/outbox/${key}/sentAt`] = now;
      if (!ok) update[`push/outbox/${key}/error`] = 'Sending failed, see the alerts log';
    }
    status.outbox++;
    await db.patch('', update);
  }

}

export async function runOnce(env, fetchImpl = fetch, now = Date.now()) {
  const sa = readServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
  const projectId = env.FIREBASE_PROJECT_ID || sa.project_id;
  const token = await accessToken(sa, fetchImpl);
  const db = new Rtdb(env.RTDB_URL, token, fetchImpl);
  const maxSends = int(env.MAX_SENDS, 20);
  const status = { lastRun: now, ok: true, apiOk: null, liveMatches: 0, alerts: 0, sent: 0, failed: 0, queued: 0, outbox: 0, error: '' };
  const logs = {};
  let n = 0;
  const log = (entry) => {
    logs[`log/${dayKey(now)}/${now}_${String(n++).padStart(3, '0')}`] = { at: now, ...entry };
  };
  const doSend = async (payload, entry) => {
    try {
      await send(projectId, token, payload, fetchImpl);
      status.sent++;
      log({ ...entry, ok: true });
      return true;
    } catch (e) {
      status.failed++;
      log({ ...entry, ok: false, error: String(e.message || e).slice(0, 200) });
      return false;
    }
  };

  const [config, state] = await Promise.all([db.get('config'), db.get('notifier/state')]);
  const cfg = config || {};
  const api = typeof cfg.apiUrl === 'string' && cfg.apiUrl.startsWith('https://') ? cfg.apiUrl.replace(/\/$/, '') : env.API_URL;

  // 1. Admin pushes.
  await outboxPass({ db, now, doSend, status });

  // 2. Match alerts.
  if (cfg.alertsEnabled !== false) {
    let snap = null;
    let apiError = '';
    try {
      const r = await apiFetch(env, `${api}/live`, { headers: { accept: 'application/json' } }, fetchImpl);
      if (r.ok) snap = snapshot(await r.json());
      else apiError = `Football API answered HTTP ${r.status}: ${(await r.text()).slice(0, 120)}`;
    } catch (e) {
      snap = null;
      apiError = `Football API request failed: ${String(e.message || e).slice(0, 160)}`;
    }
    status.apiOk = snap !== null;
    if (snap) {
      status.liveMatches = Object.keys(snap).length;
      const { alerts, state: next, needFinalCheck } = diff(state, snap);
      const featured = new Set(list(cfg.featured).map(String));
      const big = cfg.bigLeagueAlerts === false ? new Set() : new Set(Array.isArray(cfg.bigLeagues) ? cfg.bigLeagues.map(String) : DEFAULT_BIG_LEAGUES);
      const details = new Map();
      const detail = async (id) => {
        if (!details.has(id)) {
          let d = null;
          try {
            const r = await apiFetch(env, `${api}/match/${encodeURIComponent(id)}`, undefined, fetchImpl);
            if (r.ok) d = await r.json();
          } catch {
            d = null;
          }
          details.set(id, d);
        }
        return details.get(id);
      };
      // Matches that dropped out of the live list: confirm how they ended.
      for (const id of needFinalCheck.slice(0, 3)) {
        const fa = finalAlert(next.matches[id], await detail(id));
        if (fa) {
          alerts.push(fa);
          delete next.matches[id];
          delete next.missing[id];
        }
      }
      // Scorer and player names (a few lookups per run).
      let lookups = 0;
      for (const a of alerts) {
        if (lookups >= 4) break;
        if ((a.kind === 'goal' && a.scorerSide) || a.kind === 'red') {
          lookups++;
          const d = await detail(a.matchId);
          const who = a.kind === 'goal' ? lastEventText(d, ['goal', 'penalty', 'owngoal'], a.scorerSide) : lastEventText(d, ['redcard', 'yellowred'], a.cardSide);
          if (who) a.who = who;
        }
      }
      status.alerts = alerts.length;
      // Alerts not sent last time (over the cap) go first; anything older than 10 min is dropped.
      const queue = [...list(state && state.queue), ...alerts.map((a) => ({ ...a, at: now }))].filter((a) => now - (a.at || 0) < 10 * 60 * 1000);
      const sendNow = queue.slice(0, maxSends);
      next.queue = queue.slice(maxSends);
      status.queued = next.queue.length;
      // Club crests for the scoreboard picture (saved by the fixtures step).
      let logos = null;
      if (sendNow.length && cfg.alertPictures !== false) {
        try {
          logos = await db.get('public/logos');
        } catch {
          logos = null;
        }
      }
      const self = (env.SELF_URL || SELF_URL).replace(/\/$/, '');
      for (const a of sendNow) {
        const topics = topicsFor(a, featured, big);
        const body = alertBody(a);
        const image = logos && a.card ? cardUrl(self, a.card, logos, a.card.label) : '';
        const payload = buildMessage({
          topics,
          title: a.title,
          body,
          image: image || undefined,
          data: { kind: a.kind, matchId: a.matchId },
          tag: `match_${a.matchId}`,
          ttlSeconds: a.kind === 'ft' ? 3600 : 600,
        });
        await doSend(payload, { kind: a.kind, matchId: a.matchId, title: a.title, body, ...(image ? { image } : {}), to: topics.join(' | ').slice(0, 300) });
      }
      // Once a day at the admin's hour: today's big-league games that haven't started.
      next.digestDay = state && state.digestDay;
      const today = dayKey(now);
      const hour = Number.isInteger(cfg.digestHourUtc) ? cfg.digestHourUtc : 8;
      if (cfg.dailyDigest !== false && big.size && new Date(now).getUTCHours() === hour && next.digestDay !== today) {
        next.digestDay = today;
        try {
          const base = typeof cfg.scoresUrl === 'string' && cfg.scoresUrl.startsWith('https://') ? cfg.scoresUrl : env.FEED_URL;
          const r = await feedFetch(env, `${String(base).replace(/\/$/, '')}/live?league=all`, fetchImpl);
          const d = r.ok ? digest(await r.json(), [...big], list(cfg.leagues)) : null;
          if (d) {
            await doSend(
              buildMessage({ topics: ['featured_start'], title: d.title, body: d.body, data: { kind: 'digest' }, tag: `digest_${today}`, ttlSeconds: 6 * 3600 }),
              { kind: 'digest', title: d.title, body: d.body, to: 'featured_start' },
            );
          }
        } catch (e) {
          log({ kind: 'digest', ok: false, error: String(e.message || e).slice(0, 200) });
        }
      }
      // Automatic news: the newest headline not sent yet, at most newsPushPerDay a day,
      // 3 hours apart, 07:00-21:00 UTC, checked every 15 minutes.
      const news = (next.news = { ...((state && state.news) || {}) });
      const newsDay = dayKey(now);
      const perDay = Number.isInteger(cfg.newsPushPerDay) ? Math.min(Math.max(cfg.newsPushPerDay, 0), 10) : 3;
      const hourNow = new Date(now).getUTCHours();
      if (news.day !== newsDay) Object.assign(news, { day: newsDay, count: 0 });
      if (
        cfg.newsEnabled !== false &&
        cfg.newsPushEnabled !== false &&
        perDay > 0 &&
        news.count < perDay &&
        hourNow >= 7 &&
        hourNow < 21 &&
        now - (news.lastSent || 0) >= 3 * 3600 * 1000 &&
        now - (news.checked || 0) >= 15 * 60 * 1000 &&
        status.sent <= 15
      ) {
        news.checked = now;
        try {
          const r = await apiFetch(env, `${api}/news`, { headers: { accept: 'application/json' } }, fetchImpl);
          const pick = r.ok ? pickNews(await r.json(), list(news.sent), now) : null;
          if (pick) {
            const ok = await doSend(
              buildMessage({
                topics: ['news'],
                title: `📰 ${pick.title}`.slice(0, 120),
                body: pick.body,
                data: { kind: 'news', link: pick.link },
                tag: 'news',
                ttlSeconds: 6 * 3600,
                image: pick.image || undefined,
              }),
              { kind: 'news', title: pick.title, body: pick.body, to: 'news' },
            );
            if (ok) {
              news.count++;
              news.lastSent = now;
            }
            news.sent = [pick.link, ...list(news.sent)].slice(0, 40);
          }
        } catch (e) {
          status.news = `News check failed: ${String(e.message || e).slice(0, 120)}`;
        }
      }
      // Fixtures and crests: one competition per run, each refreshed every 3 hours,
      // skipped on busy runs so the run stays within the free plan's request limit.
      next.fixturesAt = { ...((state && state.fixturesAt) || {}) };
      if (status.sent <= 15) {
        const keys = Array.isArray(cfg.leagues) && cfg.leagues.length ? cfg.leagues.map((l) => l && l.key).filter(Boolean) : Object.keys(TSDB_LEAGUES);
        const ordered = [...keys.filter((k) => big.has(k)), ...keys.filter((k) => !big.has(k))];
        const key = pickStale(ordered, Object.fromEntries(Object.entries(next.fixturesAt).map(([k, at]) => [k, { updatedAt: at }])), now);
        if (key) {
          next.fixturesAt[key] = now; // even on failure, so one bad league can't block the rest
          try {
            const l = await fetchLeague(TSDB_LEAGUES[key], fetchImpl, typeof cfg.logoApiKey === 'string' ? cfg.logoApiKey : '123');
            const update = { [`fixtures/${key}`]: { name: l.name, badge: l.badge, season: l.season, round: l.round, events: l.events, updatedAt: now } };
            for (const [k, url] of Object.entries(l.logos)) if (k) update[`logos/${k}`] = url;
            await db.patch('public', update);
            status.fixtures = `${key}: ${l.events.length} games`;
          } catch (e) {
            status.fixtures = `${key}: ${String(e.message || e).slice(0, 120)}`;
          }
        }
      }
      next.updatedAt = now;
      await db.put('notifier/state', next);
    } else {
      status.ok = false;
      status.error = (apiError || 'Football API did not answer') + ' (will retry next minute)';
    }
  }

  // 3. Status, log and clean-up (logs are kept 7 days).
  await db.patch('notifier', { status, ...logs });
  if (new Date(now).getUTCMinutes() === 0) {
    const old = await db.get('notifier/log', '?shallow=true');
    const cutoff = dayKey(now - 7 * 24 * 3600 * 1000);
    for (const k of Object.keys(old || {})) if (k < cutoff) await db.delete(`notifier/log/${k}`);
  }
  return status;
}

/** Reads the uid from a Firebase ID token (the signature is checked by the database below). */
function uidOf(idToken) {
  try {
    const part = idToken.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    const j = JSON.parse(atob(part + '='.repeat((4 - (part.length % 4)) % 4)));
    return typeof j.user_id === 'string' ? j.user_id : typeof j.sub === 'string' ? j.sub : '';
  } catch {
    return '';
  }
}

/**
 * POST /send-now from the admin app, with the admin's Firebase ID token: sends the queued
 * pushes at once instead of at the next minute. The database checks the token and that
 * /admins/{uid} is true (rules let each user read only their own entry).
 */
export async function sendNow(env, idToken, fetchImpl = fetch, now = Date.now()) {
  const uid = uidOf(idToken || '');
  if (!uid || !/^[A-Za-z0-9_-]{1,128}$/.test(uid)) return { ok: false, status: 401, error: 'Sign in again' };
  const base = String(env.RTDB_URL || '').replace(/\/$/, '');
  const r = await fetchImpl(`${base}/admins/${uid}.json?auth=${encodeURIComponent(idToken)}`);
  if (!r.ok || (await r.json()) !== true) return { ok: false, status: 403, error: 'Not an admin' };
  const sa = readServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
  const projectId = env.FIREBASE_PROJECT_ID || sa.project_id;
  const token = await accessToken(sa, fetchImpl);
  const db = new Rtdb(env.RTDB_URL, token, fetchImpl);
  const status = { sent: 0, failed: 0, outbox: 0 };
  const logs = {};
  let n = 0;
  const doSend = async (payload, entry) => {
    const at = `log/${dayKey(now)}/${now}_${String(n++).padStart(3, '0')}`;
    try {
      await send(projectId, token, payload, fetchImpl);
      status.sent++;
      logs[at] = { at: now, ...entry, ok: true };
      return true;
    } catch (e) {
      status.failed++;
      logs[at] = { at: now, ...entry, ok: false, error: String(e.message || e).slice(0, 200) };
      return false;
    }
  };
  await outboxPass({ db, now, doSend, status });
  if (Object.keys(logs).length) await db.patch('notifier', logs);
  return { ok: true, status: 200, ...status };
}

async function runAll(env) {
  const cycles = Math.min(Math.max(int(env.CYCLES, 1), 1), 3);
  for (let i = 0; i < cycles; i++) {
    const started = Date.now();
    try {
      await runOnce(env);
    } catch (e) {
      console.error('notifier run failed', e);
      try {
        const sa = readServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
        const db = new Rtdb(env.RTDB_URL, await accessToken(sa));
        await db.patch('notifier', { status: { lastRun: started, ok: false, error: String(e.message || e).slice(0, 300) } });
      } catch {
        // nothing more we can do; Cloudflare logs keep the error
      }
    }
    if (i < cycles - 1) {
      const wait = 60000 / cycles - (Date.now() - started);
      if (wait > 0) await new Promise((r) => setTimeout(r, wait));
    }
  }
}

export default {
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(runAll(env));
  },
  // Health check; /check says which setup step fails. Nothing private is returned.
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/card.png') {
      // Scoreboard picture for notifications, drawn once and kept at the edge for a day.
      const cache = typeof caches !== 'undefined' ? caches.default : null;
      const cacheKey = new Request(url.toString());
      const hit = cache && (await cache.match(cacheKey));
      if (hit) return hit;
      const res = await cardResponse(url);
      if (cache && res.ok) await cache.put(cacheKey, res.clone());
      return res;
    }
    if (url.pathname === '/fixtures') {
      // Cached at Cloudflare's edge for 10 minutes: phones share one copy.
      const cache = typeof caches !== 'undefined' ? caches.default : null;
      const cacheKey = new Request(`${url.origin}/fixtures`);
      const hit = cache && (await cache.match(cacheKey));
      if (hit) return hit;
      let res;
      try {
        const sa = readServiceAccount(env.FIREBASE_SERVICE_ACCOUNT);
        const db = new Rtdb(env.RTDB_URL, await accessToken(sa));
        const body = JSON.stringify(publicPayload(await db.get('public'), Date.now()));
        res = new Response(body, {
          headers: { 'content-type': 'application/json', 'cache-control': 'public, max-age=600', 'access-control-allow-origin': '*' },
        });
        if (cache) await cache.put(cacheKey, res.clone());
      } catch (e) {
        res = new Response(JSON.stringify({ error: String(e.message || e).slice(0, 160) }), { status: 503, headers: { 'content-type': 'application/json' } });
      }
      return res;
    }
    if (url.pathname === '/send-now') {
      const cors = { 'access-control-allow-origin': '*', 'access-control-allow-headers': 'authorization, content-type', 'access-control-allow-methods': 'POST, OPTIONS' };
      if (request.method === 'OPTIONS') return new Response(null, { headers: cors });
      if (request.method !== 'POST') return new Response('POST only', { status: 405, headers: cors });
      const auth = request.headers.get('authorization') || '';
      let r;
      try {
        r = await sendNow(env, auth.replace(/^Bearer\s+/i, ''));
      } catch (e) {
        r = { ok: false, status: 500, error: String(e.message || e).slice(0, 200) };
      }
      return new Response(JSON.stringify(r), { status: r.status, headers: { ...cors, 'content-type': 'application/json' } });
    }
    if (url.pathname === '/check') {
      const r = await check(env);
      const row = (k, v) => `<p style="white-space:pre-line"><b>${k}</b><br>${String(v ?? '').replace(/[<>&]/g, (c) => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;' })[c])}</p>`;
      const html = `<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1"><title>ScoreMate notifier check</title>
<body style="font-family:sans-serif;background:#0a0e13;color:#e9eef3;padding:18px;line-height:1.4">
<h2 style="color:${r.ok ? '#c6ff3d' : '#ffb020'}">${r.ok ? 'Notifier is set up' : 'Notifier needs a fix'}</h2>
${row('1. Key', r.key)}${r.project ? row('Project', r.project) : ''}${r.google ? row('2. Google', r.google) : ''}${r.database ? row('3. Database', r.database) : ''}${r.api ? row('4. Football API', r.api) : ''}
${r.database.startsWith('OK') ? row('Last run', r.lastRun || 'not yet (runs every minute)') + (r.lastStats ? row('Last run found', r.lastStats) : '') + (r.today ? row('Today', r.today) : '') + (r.recent && r.recent.length ? row('Recent (newest first)', r.recent.join('\n')) : '') + (r.lastError ? row('Last error', r.lastError) : '') : ''}</body>`;
      return new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' } });
    }
    return new Response(JSON.stringify({ service: 'scoremate-notifier', ok: true, check: '/check' }), {
      headers: { 'content-type': 'application/json' },
    });
  },
};
