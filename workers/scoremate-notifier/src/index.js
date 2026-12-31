// ScoreMate notifier. Runs every minute (Cloudflare cron):
//  1. sends pushes the admin queued in the Realtime Database (/push/outbox)
//  2. compares the football API's live list with the last run and sends match
//     alerts (goal, red card, kick-off, half-time, full-time) to FCM topics
//  3. writes its status and a log for the admin app (/notifier)
// Phones receive alerts even when ScoreMate is closed: Android shows FCM
// notification messages itself.

import { diff, finalAlert, lastEventText, snapshot, topicsFor, adminTopic } from './diff.js';
import { buildMessage, send } from './fcm.js';
import { accessToken } from './google.js';
import { Rtdb } from './rtdb.js';

const int = (v, d) => {
  const n = parseInt(String(v ?? ''), 10);
  return Number.isFinite(n) ? n : d;
};
const dayKey = (t) => new Date(t).toISOString().slice(0, 10).replace(/-/g, '');
const list = (v) => (Array.isArray(v) ? v : v && typeof v === 'object' ? Object.values(v) : []);

export async function runOnce(env, fetchImpl = fetch, now = Date.now()) {
  const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT || '{}');
  if (!sa.client_email || !sa.private_key) throw new Error('FIREBASE_SERVICE_ACCOUNT secret is missing');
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
  const outbox = (await db.get('push/outbox', '?orderBy=%22status%22&equalTo=%22pending%22&limitToFirst=5')) || {};
  for (const [key, p] of Object.entries(outbox)) {
    if (!p || p.status !== 'pending') continue;
    if (p.sendAt && p.sendAt > now) continue; // scheduled for later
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

  // 2. Match alerts.
  if (cfg.alertsEnabled !== false) {
    let snap = null;
    try {
      const r = await fetchImpl(`${api}/live`, { headers: { accept: 'application/json' } });
      if (r.ok) snap = snapshot(await r.json());
    } catch {
      snap = null;
    }
    status.apiOk = snap !== null;
    if (snap) {
      status.liveMatches = Object.keys(snap).length;
      const { alerts, state: next, needFinalCheck } = diff(state, snap);
      const featured = new Set(list(cfg.featured).map(String));
      const details = new Map();
      const detail = async (id) => {
        if (!details.has(id)) {
          let d = null;
          try {
            const r = await fetchImpl(`${api}/match/${encodeURIComponent(id)}`);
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
          if (who) a.body = `${a.body.replace(/ · \d+(\+\d+)?'$/, '')} · ${who}`;
        }
      }
      status.alerts = alerts.length;
      // Alerts not sent last time (over the cap) go first; anything older than 10 min is dropped.
      const queue = [...list(state && state.queue), ...alerts.map((a) => ({ ...a, at: now }))].filter((a) => now - (a.at || 0) < 10 * 60 * 1000);
      const sendNow = queue.slice(0, maxSends);
      next.queue = queue.slice(maxSends);
      status.queued = next.queue.length;
      for (const a of sendNow) {
        const topics = topicsFor(a, featured);
        const payload = buildMessage({
          topics,
          title: a.title,
          body: a.body,
          data: { kind: a.kind, matchId: a.matchId },
          tag: `match_${a.matchId}`,
          ttlSeconds: a.kind === 'ft' ? 3600 : 600,
        });
        await doSend(payload, { kind: a.kind, matchId: a.matchId, title: a.title, body: a.body });
      }
      next.updatedAt = now;
      await db.put('notifier/state', next);
    } else {
      status.ok = false;
      status.error = 'Football API did not answer; will retry next minute';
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

async function runAll(env) {
  const cycles = Math.min(Math.max(int(env.CYCLES, 1), 1), 3);
  for (let i = 0; i < cycles; i++) {
    const started = Date.now();
    try {
      await runOnce(env);
    } catch (e) {
      console.error('notifier run failed', e);
      try {
        const sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT || '{}');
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
  // Health check only; nothing private is returned.
  async fetch() {
    return new Response(JSON.stringify({ service: 'scoremate-notifier', ok: true }), {
      headers: { 'content-type': 'application/json' },
    });
  },
};
