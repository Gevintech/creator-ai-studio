// Upcoming fixtures (exact kick-off times) and club/league crests from TheSportsDB, gathered
// in the background one competition per run and kept in Firebase under /public. The app
// fetches them in one request from GET /fixtures instead of every phone looking them up.

/** App competition key -> TheSportsDB league id. Competitions not listed get no fixtures. */
export const TSDB_LEAGUES = {
  EnglandPremierLeague: 4328,
  EurocupsUEFAChampionsLeague: 4480,
  SpainPrimeraDivision: 4335,
  ItalySerieA: 4332,
  GermanyBundesliga: 4331,
  FranceLigue1: 4334,
  EurocupsUEFAEuropaLeague: 4481,
  EnglandChampionship: 4329,
  NetherlandsEredivisie: 4337,
  PortugalPrimeiraLiga: 4344,
  TurkeySuperLig: 4339,
  SaudiArabiaProLeague: 4668,
  BrazilSerieA: 4351,
  MexicoLigaMX: 4350,
  EgyptPremierLeague: 4829,
};

const str = (v) => (v == null ? '' : String(v).trim());
const https = (u) => (str(u).startsWith('https://') ? str(u) : '');

/** Same key the app uses to look a crest up by team name. */
export const teamKey = (name) =>
  str(name)
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/ø/g, 'o')
    .replace(/æ/g, 'ae')
    .replace(/ß/g, 'ss')
    .replace(/ł/g, 'l')
    .replace(/đ/g, 'd')
    .replace(/ı/g, 'i')
    .replace(/[^a-z0-9]/g, '');

/** Kick-off in UTC milliseconds. TheSportsDB timestamps are UTC without a zone. */
export function kickoff(e) {
  const ts = str(e.strTimestamp);
  if (ts) {
    const t = Date.parse(/[zZ]|[+-]\d\d:?\d\d$/.test(ts) ? ts : `${ts}Z`);
    if (!Number.isNaN(t)) return t;
  }
  const d = str(e.dateEvent);
  if (!/^\d{4}-\d\d-\d\d$/.test(d)) return 0;
  const time = /^\d\d:\d\d/.test(str(e.strTime)) ? str(e.strTime).slice(0, 5) : '00:00';
  const t = Date.parse(`${d}T${time}:00Z`);
  return Number.isNaN(t) ? 0 : t;
}

const score = (v) => (v == null || v === '' ? null : Number.isFinite(Number(v)) ? Number(v) : null);

export function compactEvent(e) {
  const t = kickoff(e);
  if (!e || !str(e.idEvent) || !str(e.strHomeTeam) || !str(e.strAwayTeam) || !t) return null;
  return {
    id: str(e.idEvent),
    t,
    home: str(e.strHomeTeam),
    away: str(e.strAwayTeam),
    hb: https(e.strHomeTeamBadge),
    ab: https(e.strAwayTeamBadge),
    round: str(e.intRound),
    venue: str(e.strVenue),
    status: str(e.strStatus), // NS, FT, PST ...
    hs: score(e.intHomeScore),
    as: score(e.intAwayScore),
  };
}

/**
 * Fetches one competition: its badge and season, and the current and next rounds
 * (4 requests). Throws when TheSportsDB doesn't answer, so the old copy stays.
 */
export async function fetchLeague(id, fetchImpl, apiKey = '123') {
  const base = `https://www.thesportsdb.com/api/v1/json/${/^[A-Za-z0-9]{1,64}$/.test(apiKey) ? apiKey : '123'}`;
  const get = async (path) => {
    const r = await fetchImpl(`${base}/${path}`, { headers: { accept: 'application/json' } });
    if (!r.ok) throw new Error(`TheSportsDB answered HTTP ${r.status}`);
    return r.json();
  };
  const league = ((await get(`lookupleague.php?id=${id}`)).leagues || [])[0] || {};
  const next = ((await get(`eventsnextleague.php?id=${id}`)).events || [])[0];
  const season = str((next && next.strSeason) || league.strCurrentSeason);
  const round = Number.parseInt(str(next && next.intRound), 10);
  const events = [];
  if (season && Number.isFinite(round) && round > 0) {
    for (const r of [round, round + 1]) {
      const list = (await get(`eventsround.php?id=${id}&r=${r}&s=${encodeURIComponent(season)}`)).events || [];
      for (const e of list) {
        const c = compactEvent(e);
        if (c) events.push(c);
      }
    }
  } else if (next) {
    const c = compactEvent(next);
    if (c) events.push(c);
  }
  events.sort((a, b) => a.t - b.t);
  const logos = {};
  for (const e of events) {
    if (e.hb) logos[teamKey(e.home)] = e.hb;
    if (e.ab) logos[teamKey(e.away)] = e.ab;
  }
  return {
    name: str(league.strLeague),
    badge: https(league.strBadge),
    season,
    round: Number.isFinite(round) ? round : 0,
    events,
    logos,
  };
}

/** The competition to refresh now: the first (in the admin's order) not refreshed for maxAgeMs. */
export function pickStale(keys, meta, now, maxAgeMs = 3 * 3600 * 1000) {
  let best = null;
  for (const k of keys) {
    if (!TSDB_LEAGUES[k]) continue;
    const at = (meta && meta[k] && meta[k].updatedAt) || 0;
    if (now - at < maxAgeMs) continue;
    if (best === null || at < best.at) best = { key: k, at };
  }
  return best && best.key;
}

/** What GET /fixtures returns: upcoming and recent games (past 2 days to 14 days ahead). */
export function publicPayload(pub, now) {
  const leagues = {};
  const from = now - 2 * 86400000;
  const to = now + 14 * 86400000;
  for (const [key, l] of Object.entries((pub && pub.fixtures) || {})) {
    if (!l) continue;
    leagues[key] = {
      name: str(l.name),
      badge: https(l.badge),
      season: str(l.season),
      events: (Array.isArray(l.events) ? l.events : []).filter((e) => e && e.t >= from && e.t <= to),
      updatedAt: l.updatedAt || 0,
    };
  }
  const leagueBadges = {};
  for (const [k, l] of Object.entries(leagues)) if (l.badge) leagueBadges[k] = l.badge;
  return { updatedAt: now, leagues, logos: (pub && pub.logos) || {}, leagueBadges };
}
