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
          key: str(l.key || m.leagueKey),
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

const scoreLine = (m) => `${m.home} ${m.h} – ${m.a} ${m.away}`;
const minuteLabel = (m) => (phase(m.status) === 'live' && /^\d/.test(m.status) ? `${m.status}'` : '');
const inMinute = (m) => (minuteLabel(m) ? ` (${minuteLabel(m)})` : '');
const leagueName = (m) => str(m.league).split(' · ').pop() || '';

/** "Brighton wins" / "Brighton leads" / "All square" under half-time and full-time titles. */
function result(m, verb) {
  if (m.h === m.a) return verb === 'wins' ? 'It ends level' : 'All square at the break';
  return `${m.h > m.a ? m.home : m.away} ${verb}`;
}

/** An alert: kind is one of goal, red, start, ht, ft (the app's alert topics). */
function alert(kind, m, title, body, extra = {}) {
  return {
    kind,
    matchId: m.id,
    homeId: m.homeId,
    awayId: m.awayId,
    leagueKey: m.key || '',
    title,
    body,
    league: leagueName(m),
    card: { home: m.home, away: m.away, h: m.h, a: m.a, label: kind === 'ht' ? 'HT' : kind === 'ft' ? 'FT' : minuteLabel(m) },
    ...extra,
  };
}

/** The text under the title: score line, then scorer or player and the competition. */
export function alertBody(a) {
  const second = [a.who, a.league].filter(Boolean).join(' · ');
  return [a.body, second].filter(Boolean).join('\n');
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
        alerts.push(alert('start', m, `▶️ Kick-off: ${m.home} v ${m.away}`, 'The match has started'));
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
        alert('goal', m, `⚽ GOAL${team ? `! ${team}` : 'S!'}${inMinute(m)}`, scoreLine(m), {
          scorerSide: team === m.home ? 'localteam' : team === m.away ? 'visitorteam' : '',
        }),
      );
    } else if (homeGoals < 0 || awayGoals < 0) {
      alerts.push(alert('goal', m, `❌ Goal disallowed${inMinute(m)}`, scoreLine(m)));
    }

    // Red cards.
    for (const [now, before, team, side] of [
      [m.hr, o.hr, m.home, 'localteam'],
      [m.ar, o.ar, m.away, 'visitorteam'],
    ]) {
      if (now > before) alerts.push(alert('red', m, `🟥 Red card! ${team}${inMinute(m)}`, scoreLine(m), { cardSide: side }));
    }

    // Kick-off for games we saw before they started.
    if (op === 'pre' && p === 'live') {
      alerts.push(alert('start', m, `▶️ Kick-off: ${m.home} v ${m.away}`, 'The match has started'));
    }
    // Half-time and full-time.
    if (p === 'ht' && op !== 'ht') alerts.push(alert('ht', m, `⏸ Half-time: ${m.home} ${m.h} – ${m.a} ${m.away}`, result(m, 'leads')));
    if (p === 'ft') alerts.push(alert('ft', m, `🏁 Full-time${m.status.toUpperCase() !== 'FT' ? ` (${m.status})` : ''}: ${m.home} ${m.h} – ${m.a} ${m.away}`, result(m, 'wins')));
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
  return alert('ft', m, `🏁 Full-time${s.toUpperCase() !== 'FT' ? ` (${s})` : ''}: ${m.home} ${m.h} – ${m.a} ${m.away}`, result(m, 'wins'));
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
export function topicsFor(a, featured, bigLeagues) {
  const t = [];
  if (a.homeId) t.push(`team_${a.homeId}_${a.kind}`);
  if (a.awayId) t.push(`team_${a.awayId}_${a.kind}`);
  t.push(`match_${a.matchId}_${a.kind}`);
  // Featured matches and every match of a big league go to all phones with featured alerts on.
  if ((featured && featured.has(a.matchId)) || (bigLeagues && a.leagueKey && bigLeagues.has(a.leagueKey))) t.push(`featured_${a.kind}`);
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

/** Competitions whose alerts go to everyone unless the admin picks others (same as the app). */
export const DEFAULT_BIG_LEAGUES = [
  'EnglandPremierLeague',
  'EurocupsUEFAChampionsLeague',
  'SpainPrimeraDivision',
  'ItalySerieA',
  'GermanyBundesliga',
  'FranceLigue1',
  'EurocupsUEFAEuropaLeague',
];

/** How the backup feed (ESPN names) spells each league key. */
const LEAGUE_NAMES = {
  EnglandPremierLeague: ['English Premier League', 'Premier League'],
  EurocupsUEFAChampionsLeague: ['UEFA Champions League', 'Champions League'],
  SpainPrimeraDivision: ['Spanish LALIGA', 'Spanish La Liga', 'LALIGA', 'La Liga', 'LaLiga'],
  ItalySerieA: ['Italian Serie A'],
  GermanyBundesliga: ['German Bundesliga'],
  FranceLigue1: ['French Ligue 1'],
  EurocupsUEFAEuropaLeague: ['UEFA Europa League', 'Europa League'],
  EnglandChampionship: ['EFL Championship', 'English League Championship'],
  NetherlandsEredivisie: ['Dutch Eredivisie'],
  PortugalPrimeiraLiga: ['Portuguese Primeira Liga', 'Portuguese Liga'],
  TurkeySuperLig: ['Turkish Super Lig'],
  SaudiArabiaProLeague: ['Saudi Pro League'],
  BrazilSerieA: ['Brazilian Serie A'],
  MexicoLigaMX: ['Mexican Liga BBVA MX', 'Liga MX'],
};

const norm = (s) => str(s).toLowerCase().replace(/[^a-z0-9]/g, '');

/**
 * The morning "today's big matches" notification from the backup feed's games that
 * haven't started (the feeds give no kick-off time). Returns null when there are none.
 * leagues: [{key, name}] from the admin's competitions list.
 */
export function digest(feed, bigKeys, leagues = []) {
  const names = new Map();
  for (const key of bigKeys) {
    for (const n of LEAGUE_NAMES[key] || []) names.set(norm(n), key);
    const l = leagues.find((x) => x && x.key === key);
    if (l && l.name) names.set(norm(l.name), key);
  }
  const games = ((feed && feed.games) || []).filter((g) => g && g.state === 'pre' && names.has(norm(g.league)) && str(g.home) && str(g.away));
  if (!games.length) return null;
  const shown = games.slice(0, 4).map((g) => `${str(g.home)} v ${str(g.away)}`);
  const more = games.length - shown.length;
  return {
    title: games.length === 1 ? "📅 Today's big match" : `📅 Today's big matches (${games.length})`,
    body: shown.join(' · ') + (more > 0 ? ` · +${more} more` : ''),
    count: games.length,
  };
}
