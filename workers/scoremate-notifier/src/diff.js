// Turns two snapshots of the football API's /live list into match alerts.
// Pure functions: no network, easy to test.

const FINISHED = new Set(['FT', 'AET', 'PEN.', 'PEN', 'AFTER PEN.', 'AP', 'AWARDED', 'AWD']);
const STOPPED = new Set(['POSTP.', 'POSTP', 'CANC.', 'CANC', 'ABAN.', 'ABAN', 'SUSP.', 'SUSP', 'INT.', 'DELAYED', 'TBA', 'WO']);

const str = (v) => (v == null ? '' : String(v).trim());
const int = (v) => {
  const n = parseInt(str(v), 10);
  return Number.isFinite(n) ? n : 0;
};

/** Kind of the match status: 'live' (with minute), 'ht', 'ft', 'stopped' or 'pre'. */
export function phase(status) {
  const s = str(status).toUpperCase();
  if (/^\d{1,3}(\+\d+)?$/.test(s)) return 'live';
  if (s === 'HT') return 'ht';
  if (s === 'ET' || s === 'BT' || s === 'P' || s === 'PEN LIVE' || s === 'BREAK' || s === 'LIVE') return 'live';
  if (FINISHED.has(s)) return 'ft';
  if (STOPPED.has(s)) return 'stopped';
  return 'pre';
}

export const minuteOf = (status) => {
  const m = /^(\d{1,3})/.exec(str(status));
  return m ? int(m[1]) : 0;
};

/** Compact snapshot of each match in /live, keyed by id. */
export function snapshot(body) {
  const out = {};
  const countries = Array.isArray(body) ? body : [];
  for (const c of countries) {
    for (const l of (c && c.leagues) || []) {
      for (const m of (l && l.matches) || []) {
        const id = str(m && m.id);
        if (!id || !str(m.localteam) || !str(m.visitorteam)) continue;
        const score = /(\d+)\s*-\s*(\d+)/.exec(str(m.scoretime));
        out[id] = {
          id,
          home: str(m.localteam),
          away: str(m.visitorteam),
          homeId: str(m.gs_localteamid),
          awayId: str(m.gs_visitorteamid),
          league: [str(c.country || m.filegroup), str(l.league || m.leaguename)].filter(Boolean).join(' · '),
          status: str(m.status),
          h: score ? int(score[1]) : 0,
          a: score ? int(score[2]) : 0,
          hr: int(m.localteamrc),
          ar: int(m.visitorteamrc),
        };
      }
    }
  }
  return out;
}

const scoreLine = (m) => `${m.home} ${m.h}-${m.a} ${m.away}`;
const minute = (m) => (phase(m.status) === 'live' && /^\d/.test(m.status) ? ` · ${m.status}'` : '');

/** An alert: kind is one of goal, red, start, ht, ft (the app's alert topics). */
function alert(kind, m, title, body, extra = {}) {
  return { kind, matchId: m.id, homeId: m.homeId, awayId: m.awayId, title, body, ...extra };
}

/**
 * Compares the previous state with the new snapshot.
 * Returns { alerts, state, needFinalCheck } where needFinalCheck lists match ids that
 * left the live list and should be confirmed as finished with /match/{id}.
 *
 * state = { matches: {id: snap}, missing: {id: count} }
 */
export function diff(prev, next) {
  const alerts = [];
  const prevMatches = (prev && prev.matches) || {};
  const missing = { ...((prev && prev.missing) || {}) };
  const needFinalCheck = [];
  const first = !prev || !prev.matches; // first run: remember, don't alert

  for (const [id, m] of Object.entries(next)) {
    delete missing[id];
    const o = prevMatches[id];
    if (first) continue;
    const p = phase(m.status);
    if (!o) {
      // New in the live list: a kick-off if it is in the first minutes.
      if (p === 'live' && minuteOf(m.status) <= 5) {
        alerts.push(alert('start', m, `▶️ Kick-off: ${m.home} v ${m.away}`, m.league || 'The match has started'));
      }
      continue;
    }
    const op = phase(o.status);
    if (op === 'ft') continue; // already finished, nothing more to say

    // Goals (one alert per goal) and disallowed goals (score went down).
    const homeGoals = m.h - o.h;
    const awayGoals = m.a - o.a;
    if (homeGoals > 0 || awayGoals > 0) {
      const team = homeGoals > 0 && awayGoals <= 0 ? m.home : awayGoals > 0 && homeGoals <= 0 ? m.away : '';
      alerts.push(
        alert('goal', m, `⚽ GOAL${team ? ` – ${team}` : 'S'}!`, `${scoreLine(m)}${minute(m)}`, {
          scorerSide: team === m.home ? 'localteam' : team === m.away ? 'visitorteam' : '',
        }),
      );
    } else if (homeGoals < 0 || awayGoals < 0) {
      alerts.push(alert('goal', m, '❌ Goal disallowed', `${scoreLine(m)}${minute(m)}`));
    }

    // Red cards.
    for (const [now, before, team, side] of [
      [m.hr, o.hr, m.home, 'localteam'],
      [m.ar, o.ar, m.away, 'visitorteam'],
    ]) {
      if (now > before) alerts.push(alert('red', m, `🟥 Red card – ${team}`, `${scoreLine(m)}${minute(m)}`, { cardSide: side }));
    }

    // Kick-off for games we saw before they started.
    if (op === 'pre' && p === 'live') {
      alerts.push(alert('start', m, `▶️ Kick-off: ${m.home} v ${m.away}`, m.league || 'The match has started'));
    }
    // Half-time and full-time.
    if (p === 'ht' && op !== 'ht') alerts.push(alert('ht', m, '⏸ Half-time', scoreLine(m)));
    if (p === 'ft') alerts.push(alert('ft', m, `🏁 Full-time${m.status.toUpperCase() !== 'FT' ? ` (${m.status})` : ''}`, scoreLine(m)));
  }

  // Matches that left the live list: confirm they finished after two misses.
  const matches = { ...next };
  for (const [id, o] of Object.entries(prevMatches)) {
    if (next[id]) continue;
    const count = (missing[id] || 0) + 1;
    const op = phase(o.status);
    if (op === 'ft' || op === 'stopped' || count > 10) {
      delete missing[id];
      continue;
    }
    missing[id] = count;
    matches[id] = o; // keep it until we know how it ended
    if (count === 2 && op !== 'pre') needFinalCheck.push(id);
  }
  return { alerts, state: { matches, missing }, needFinalCheck };
}

/** Full-time alert for a match confirmed finished by /match/{id}. */
export function finalAlert(o, detail) {
  const s = str(detail && detail.status);
  if (phase(s) !== 'ft') return null;
  const score = /(\d+)\s*-\s*(\d+)/.exec(str(detail.scoretime));
  const m = { ...o, status: s, h: score ? int(score[1]) : o.h, a: score ? int(score[2]) : o.a };
  return alert('ft', m, `🏁 Full-time${s.toUpperCase() !== 'FT' ? ` (${s})` : ''}`, scoreLine(m));
}

/** "Saka 67'" for the latest goal or red card from /match/{id} events. */
export function lastEventText(detail, types, side) {
  const events = Array.isArray(detail && detail.events) ? detail.events : [];
  const e = [...events].reverse().find((x) => types.includes(str(x.type).toLowerCase()) && (!side || str(x.team) === side));
  if (!e || !str(e.player)) return '';
  const extra = str(e.extra_min) && str(e.extra_min) !== '0' ? `+${str(e.extra_min)}` : '';
  return `${str(e.player)} ${str(e.minute)}${extra}'`;
}

/** Topics for an alert (at most 5, as FCM conditions allow). */
export function topicsFor(a, featured) {
  const t = [];
  if (a.homeId) t.push(`team_${a.homeId}_${a.kind}`);
  if (a.awayId) t.push(`team_${a.awayId}_${a.kind}`);
  t.push(`match_${a.matchId}_${a.kind}`);
  if (featured && featured.has(a.matchId)) t.push(`featured_${a.kind}`);
  return t;
}

/** Topic for an admin push target. */
export function adminTopic(target, id) {
  const clean = str(id).replace(/[^a-zA-Z0-9]/g, ''); // team and match ids are numeric
  switch (target) {
    case 'news':
      return 'news';
    case 'team':
      return clean ? `team_${clean}` : null;
    case 'match':
      return clean ? `match_${clean}` : null;
    case 'all':
    default:
      return 'all';
  }
}
