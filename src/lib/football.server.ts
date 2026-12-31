// Football data for the ScoreLine app, from API-Football (v3.football.api-sports.io).
// The key lives only on the server (secret API_FOOTBALL_KEY). Every response is cached
// so that all phones share one upstream request instead of each calling the API.

const BASE = "https://v3.football.api-sports.io";

/** Leagues shown first, in this order, and listed on the Leagues tab. */
export const POPULAR_LEAGUES: { id: number; name: string; country: string }[] = [
  { id: 39, name: "Premier League", country: "England" },
  { id: 140, name: "La Liga", country: "Spain" },
  { id: 135, name: "Serie A", country: "Italy" },
  { id: 78, name: "Bundesliga", country: "Germany" },
  { id: 61, name: "Ligue 1", country: "France" },
  { id: 2, name: "UEFA Champions League", country: "World" },
  { id: 3, name: "UEFA Europa League", country: "World" },
  { id: 848, name: "UEFA Conference League", country: "World" },
  { id: 12, name: "CAF Champions League", country: "Africa" },
  { id: 6, name: "Africa Cup of Nations", country: "Africa" },
  { id: 1, name: "World Cup", country: "World" },
  { id: 94, name: "Primeira Liga", country: "Portugal" },
  { id: 88, name: "Eredivisie", country: "Netherlands" },
  { id: 307, name: "Saudi Pro League", country: "Saudi Arabia" },
  { id: 253, name: "Major League Soccer", country: "USA" },
];
const POPULAR_RANK = new Map(POPULAR_LEAGUES.map((l, i) => [l.id, i]));

// ---------------------------------------------------------------- caching

type Entry = { body: unknown; at: number };
const memory = new Map<string, Entry>();
const inflight = new Map<string, Promise<unknown>>();
const MEMORY_MAX = 500;

export class FootballError extends Error {
  constructor(
    public code: "not_configured" | "upstream" | "limit" | "plan",
    message: string,
  ) {
    super(message);
  }
}

// Cloudflare's edge cache, shared by every worker in a location. Absent elsewhere.
function edgeCache(): Cache | null {
  const c = (globalThis as { caches?: { default?: Cache } }).caches;
  return c?.default ?? null;
}

function cacheUrl(key: string) {
  return `https://football-cache.internal/${encodeURIComponent(key)}`;
}

async function readEdge(key: string): Promise<Entry | null> {
  const c = edgeCache();
  if (!c) return null;
  try {
    const r = await c.match(cacheUrl(key));
    return r ? ((await r.json()) as Entry) : null;
  } catch {
    return null;
  }
}

async function writeEdge(key: string, e: Entry) {
  const c = edgeCache();
  if (!c) return;
  try {
    await c.put(
      cacheUrl(key),
      new Response(JSON.stringify(e), {
        // Keep stale copies for a day so a quota or network failure still has something to show.
        headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=86400" },
      }),
    );
  } catch {
    /* edge cache is optional */
  }
}

function remember(key: string, e: Entry) {
  if (memory.size >= MEMORY_MAX) memory.delete(memory.keys().next().value as string);
  memory.set(key, e);
}

/**
 * Returns `path` from API-Football, at most `ttl` seconds old. Concurrent callers share
 * one request. On failure an older copy is returned if one exists.
 */
async function cached<T>(path: string, ttl: number | ((body: T) => number)): Promise<T> {
  const now = Date.now();
  const fresh = (e: Entry) => {
    const t = typeof ttl === "function" ? ttl(e.body as T) : ttl;
    return now - e.at < t * 1000;
  };
  let stale = memory.get(path) ?? null;
  if (stale && fresh(stale)) return stale.body as T;
  const edge = await readEdge(path);
  if (edge && (!stale || edge.at > stale.at)) {
    remember(path, edge);
    stale = edge;
    if (fresh(edge)) return edge.body as T;
  }
  const running = inflight.get(path);
  if (running) return running as Promise<T>;
  const job = (async () => {
    try {
      const body = await upstream<T>(path);
      const e = { body, at: Date.now() };
      remember(path, e);
      await writeEdge(path, e);
      return body;
    } catch (err) {
      if (stale) return stale.body as T;
      throw err;
    } finally {
      inflight.delete(path);
    }
  })();
  inflight.set(path, job);
  return job;
}

async function upstream<T>(path: string): Promise<T> {
  const key = process.env["API_FOOTBALL_KEY"];
  if (!key) throw new FootballError("not_configured", "Football data is not set up yet.");
  let r: Response;
  try {
    r = await fetch(BASE + path, {
      headers: { "x-apisports-key": key, Accept: "application/json" },
      signal: AbortSignal.timeout(12000),
    });
  } catch {
    throw new FootballError("upstream", "Could not reach the football data service.");
  }
  if (!r.ok) throw new FootballError("upstream", `Football data service error ${r.status}.`);
  const body = (await r.json()) as { errors?: unknown; response?: unknown };
  // API-Football reports problems as a non-empty `errors` object with status 200.
  const errors = body.errors;
  const errorText =
    errors && typeof errors === "object" && !Array.isArray(errors)
      ? Object.values(errors as Record<string, string>).join(" ")
      : Array.isArray(errors) && errors.length
        ? errors.join(" ")
        : "";
  if (errorText) {
    console.error("API-Football:", errorText);
    const lower = errorText.toLowerCase();
    if (lower.includes("limit")) throw new FootballError("limit", "Daily data limit reached.");
    if (lower.includes("plan") || lower.includes("season"))
      throw new FootballError("plan", "This data needs a higher API-Football plan.");
    throw new FootballError("upstream", "Football data service error.");
  }
  return body.response as T;
}

// ---------------------------------------------------------------- shapes

/* eslint-disable @typescript-eslint/no-explicit-any */
export type MatchState = "live" | "upcoming" | "finished" | "other";

const LIVE = new Set(["1H", "HT", "2H", "ET", "BT", "P", "SUSP", "INT", "LIVE"]);
const UPCOMING = new Set(["TBD", "NS"]);
const FINISHED = new Set(["FT", "AET", "PEN"]);

export function stateOf(short: string): MatchState {
  if (LIVE.has(short)) return "live";
  if (UPCOMING.has(short)) return "upcoming";
  if (FINISHED.has(short)) return "finished";
  return "other";
}

const team = (t: any) => ({ id: t?.id ?? 0, name: t?.name ?? "", logo: t?.logo ?? "" });

export function toMatch(f: any) {
  const short: string = f?.fixture?.status?.short ?? "NS";
  return {
    id: f?.fixture?.id ?? 0,
    kickoff: f?.fixture?.date ?? null,
    status: {
      short,
      long: f?.fixture?.status?.long ?? "",
      elapsed: f?.fixture?.status?.elapsed ?? null,
      extra: f?.fixture?.status?.extra ?? null,
    },
    state: stateOf(short),
    venue: f?.fixture?.venue?.name ?? null,
    referee: f?.fixture?.referee ?? null,
    league: {
      id: f?.league?.id ?? 0,
      name: f?.league?.name ?? "",
      country: f?.league?.country ?? "",
      logo: f?.league?.logo ?? "",
      flag: f?.league?.flag ?? null,
      round: f?.league?.round ?? "",
      season: f?.league?.season ?? null,
    },
    home: team(f?.teams?.home),
    away: team(f?.teams?.away),
    goals: { home: f?.goals?.home ?? null, away: f?.goals?.away ?? null },
    penalties: {
      home: f?.score?.penalty?.home ?? null,
      away: f?.score?.penalty?.away ?? null,
    },
  };
}
export type Match = ReturnType<typeof toMatch>;

export function toEvent(e: any) {
  return {
    minute: e?.time?.elapsed ?? 0,
    extra: e?.time?.extra ?? null,
    teamId: e?.team?.id ?? 0,
    player: e?.player?.name ?? "",
    assist: e?.assist?.name ?? null,
    type: String(e?.type ?? "").toLowerCase(), // goal | card | subst | var
    detail: e?.detail ?? "",
  };
}

// Statistics come as display strings ("58%") or numbers; keep both sides as numbers.
const STAT_NAMES: [string, string][] = [
  ["Ball Possession", "Possession"],
  ["expected_goals", "xG"],
  ["Total Shots", "Shots"],
  ["Shots on Goal", "On target"],
  ["Corner Kicks", "Corners"],
  ["Fouls", "Fouls"],
  ["Offsides", "Offsides"],
  ["Yellow Cards", "Yellow cards"],
  ["Red Cards", "Red cards"],
  ["Goalkeeper Saves", "Saves"],
  ["Passes %", "Pass accuracy"],
];

export function toStats(stats: any[], homeId: number) {
  if (!Array.isArray(stats) || stats.length < 2) return [];
  const home = stats.find((s) => s?.team?.id === homeId) ?? stats[0];
  const away = stats.find((s) => s !== home) ?? stats[1];
  const val = (side: any, type: string) => {
    const raw = (side?.statistics ?? []).find((s: any) => s?.type === type)?.value;
    if (raw === null || raw === undefined) return null;
    const n = parseFloat(String(raw).replace("%", ""));
    return Number.isFinite(n) ? n : null;
  };
  const out: { name: string; home: number; away: number; percent: boolean }[] = [];
  for (const [type, name] of STAT_NAMES) {
    const h = val(home, type);
    const a = val(away, type);
    if (h === null && a === null) continue;
    out.push({
      name,
      home: h ?? 0,
      away: a ?? 0,
      percent: type.includes("%") || type === "Ball Possession",
    });
  }
  return out;
}

export function toLineups(lineups: any[], homeId: number) {
  if (!Array.isArray(lineups)) return [];
  const sorted = [...lineups].sort((a, b) =>
    a?.team?.id === homeId ? -1 : b?.team?.id === homeId ? 1 : 0,
  );
  const player = (p: any) => ({
    name: p?.player?.name ?? "",
    number: p?.player?.number ?? null,
    pos: p?.player?.pos ?? null,
    grid: p?.player?.grid ?? null, // "row:col", row 1 = goalkeeper
  });
  return sorted.map((l) => ({
    teamId: l?.team?.id ?? 0,
    formation: l?.formation ?? "",
    coach: l?.coach?.name ?? null,
    color: l?.team?.colors?.player?.primary ?? null,
    numberColor: l?.team?.colors?.player?.number ?? null,
    startXI: (l?.startXI ?? []).map(player),
    substitutes: (l?.substitutes ?? []).map(player),
  }));
}

export function toStandings(resp: any[]) {
  const league = resp?.[0]?.league;
  if (!league) return { league: null, groups: [] };
  const groups = (league.standings ?? []).map((rows: any[]) => ({
    name: rows?.[0]?.group ?? league.name,
    rows: rows.map((r: any) => ({
      rank: r?.rank ?? 0,
      team: team(r?.team),
      played: r?.all?.played ?? 0,
      win: r?.all?.win ?? 0,
      draw: r?.all?.draw ?? 0,
      lose: r?.all?.lose ?? 0,
      goalsDiff: r?.goalsDiff ?? 0,
      points: r?.points ?? 0,
      form: r?.form ?? "",
      description: r?.description ?? null,
    })),
  }));
  return {
    league: {
      id: league.id,
      name: league.name,
      country: league.country,
      logo: league.logo,
      season: league.season,
    },
    groups,
  };
}
/* eslint-enable @typescript-eslint/no-explicit-any */

// ---------------------------------------------------------------- queries

const ymd = (d: Date) => d.toISOString().slice(0, 10);

function anyLive(list: unknown[]) {
  return (list as { fixture?: { status?: { short?: string } } }[]).some((f) =>
    LIVE.has(f?.fixture?.status?.short ?? ""),
  );
}

/** Fixtures of one UTC day. Today refreshes fast while games are live. */
async function fixturesOnUtcDay(day: string) {
  const today = ymd(new Date());
  const yesterday = ymd(new Date(Date.now() - 86400000));
  const ttl = (body: unknown[]) => {
    if (day === today || day === yesterday) return anyLive(body) ? liveTtl() : 300;
    return day < today ? 3600 : 900;
  };
  return cached<unknown[]>(`/fixtures?date=${day}&timezone=UTC`, ttl);
}

/** Seconds between refreshes of live data (LIVE_REFRESH_SECONDS, default 30, at least 15). */
export function liveTtl() {
  const n = Number(process.env["LIVE_REFRESH_SECONDS"] ?? 30);
  return Number.isFinite(n) ? Math.max(15, n) : 30;
}

/**
 * Matches on the phone's local `date`, where the phone is `offsetMinutes` ahead of UTC.
 * Built from the cached UTC days that overlap that local day, so every time zone shares them.
 */
export async function matchesOn(date: string, offsetMinutes: number) {
  const start = Date.parse(`${date}T00:00:00Z`) - offsetMinutes * 60000;
  const end = start + 86400000;
  const days = new Set([ymd(new Date(start)), ymd(new Date(end - 1))]);
  const lists = await Promise.all([...days].map((d) => fixturesOnUtcDay(d)));
  const matches = lists
    .flat()
    .map(toMatch)
    .filter((m) => {
      const t = m.kickoff ? Date.parse(m.kickoff) : NaN;
      return t >= start && t < end;
    });
  return groupByLeague(matches);
}

export function groupByLeague(matches: Match[]) {
  const groups = new Map<number, { league: Match["league"]; matches: Match[] }>();
  for (const m of matches) {
    const g = groups.get(m.league.id) ?? { league: m.league, matches: [] };
    g.matches.push(m);
    groups.set(m.league.id, g);
  }
  const rank = (id: number) => POPULAR_RANK.get(id) ?? 1000;
  const list = [...groups.values()];
  for (const g of list)
    g.matches.sort((a, b) => (a.kickoff ?? "").localeCompare(b.kickoff ?? "") || a.id - b.id);
  list.sort(
    (a, b) =>
      rank(a.league.id) - rank(b.league.id) ||
      a.league.country.localeCompare(b.league.country) ||
      a.league.name.localeCompare(b.league.name),
  );
  return list;
}

export async function matchDetail(id: number) {
  const ttl = (body: unknown[]) => {
    const short =
      (body as { fixture?: { status?: { short?: string } } }[])?.[0]?.fixture?.status?.short ??
      "NS";
    const s = stateOf(short);
    return s === "live" ? liveTtl() : s === "finished" ? 3600 : 300;
  };
  const resp = await cached<unknown[]>(`/fixtures?id=${id}`, ttl);
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const f = resp?.[0] as any;
  if (!f) return null;
  const match = toMatch(f);
  let h2h: Match[] = [];
  if (match.home.id && match.away.id) {
    try {
      const list = await cached<unknown[]>(
        `/fixtures/headtohead?h2h=${match.home.id}-${match.away.id}&last=5`,
        43200,
      );
      h2h = (list ?? []).map(toMatch).filter((m) => m.id !== match.id);
    } catch {
      h2h = [];
    }
  }
  return {
    match,
    events: (f.events ?? []).map(toEvent),
    stats: toStats(f.statistics ?? [], match.home.id),
    lineups: toLineups(f.lineups ?? [], match.home.id),
    h2h,
  };
}

export async function standings(league: number, season: number) {
  const resp = await cached<unknown[]>(`/standings?league=${league}&season=${season}`, 1800);
  return toStandings(resp ?? []);
}

async function currentSeason(league: number): Promise<number | null> {
  const resp = await cached<unknown[]>(`/leagues?id=${league}&current=true`, 86400);
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const seasons = ((resp?.[0] as any)?.seasons ?? []) as { year: number; current: boolean }[];
  return seasons.find((s) => s.current)?.year ?? seasons.at(-1)?.year ?? null;
}

export async function leagueOverview(league: number) {
  const season = await currentSeason(league);
  if (!season) return null;
  const [table, next, last] = await Promise.all([
    standings(league, season).catch(() => ({ league: null, groups: [] })),
    cached<unknown[]>(`/fixtures?league=${league}&season=${season}&next=10`, 900).catch(() => []),
    cached<unknown[]>(`/fixtures?league=${league}&season=${season}&last=10`, 900).catch(() => []),
  ]);
  return {
    season,
    standings: table,
    upcoming: (next ?? []).map(toMatch),
    results: (last ?? []).map(toMatch).reverse(),
  };
}

/** JSON reply the phone and the edge may cache for `maxAge` seconds. */
export function footballJson(body: unknown, maxAge = 15) {
  return new Response(JSON.stringify(body), {
    headers: {
      "Content-Type": "application/json",
      "Cache-Control": `public, max-age=${maxAge}, s-maxage=${maxAge}`,
    },
  });
}

export function footballError(err: unknown) {
  if (err instanceof FootballError) {
    const status = err.code === "not_configured" ? 503 : err.code === "limit" ? 429 : 502;
    return new Response(JSON.stringify({ error: err.code, message: err.message }), {
      status,
      headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
    });
  }
  console.error("football route failed", err);
  return new Response(JSON.stringify({ error: "server", message: "Something went wrong." }), {
    status: 500,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
