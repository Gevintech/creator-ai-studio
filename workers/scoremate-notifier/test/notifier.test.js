import assert from 'node:assert/strict';
import { test } from 'node:test';

import { adminTopic, diff, finalAlert, lastEventText, phase, snapshot, topicsFor } from '../src/diff.js';
import { buildMessage, condition } from '../src/fcm.js';
import { resetTokenCache, signJwt } from '../src/google.js';
import { runOnce } from '../src/index.js';

const match = (id, status, h = 0, a = 0, extra = {}) => ({
  id,
  status,
  scoretime: `${h} - ${a}`,
  localteam: 'Arsenal',
  visitorteam: 'Chelsea',
  gs_localteamid: '9259',
  gs_visitorteamid: '9260',
  localteamrc: '0',
  visitorteamrc: '0',
  ...extra,
});
const live = (...matches) => [{ country: 'England', leagues: [{ league: 'Premier League', key: 'EnglandPremierLeague', matches }] }];
const step = (prev, ...matches) => diff(prev, snapshot(live(...matches)));

test('phases', () => {
  assert.equal(phase('67'), 'live');
  assert.equal(phase('45+2'), 'live');
  assert.equal(phase('HT'), 'ht');
  assert.equal(phase('FT'), 'ft');
  assert.equal(phase('Pen.'), 'ft');
  assert.equal(phase('Postp.'), 'stopped');
  assert.equal(phase('15:00'), 'pre');
});

test('first run only remembers the matches', () => {
  const r = step(null, match('1', '30', 1, 0));
  assert.deepEqual(r.alerts, []);
  assert.ok(r.state.matches['1']);
});

test('goal, disallowed goal, red card, half-time and full-time', () => {
  let s = step(null, match('1', '10')).state;
  let r = step(s, match('1', '23', 1, 0));
  assert.equal(r.alerts.length, 1);
  assert.equal(r.alerts[0].kind, 'goal');
  assert.equal(r.alerts[0].title, "⚽ GOAL! Arsenal (23')");
  assert.equal(r.alerts[0].body, 'Arsenal 1 – 0 Chelsea');
  assert.deepEqual(r.alerts[0].card, { home: 'Arsenal', away: 'Chelsea', h: 1, a: 0, label: "23'" });
  assert.equal(r.alerts[0].scorerSide, 'localteam');

  r = step(r.state, match('1', '25', 0, 0));
  assert.equal(r.alerts[0].title, "❌ Goal disallowed (25')");

  r = step(r.state, match('1', '40', 0, 0, { visitorteamrc: '1' }));
  assert.equal(r.alerts[0].kind, 'red');
  assert.equal(r.alerts[0].title, "🟥 Red card! Chelsea (40')");

  r = step(r.state, match('1', 'HT', 0, 0, { visitorteamrc: '1' }));
  assert.deepEqual(r.alerts.map((a) => a.kind), ['ht']);
  r = step(r.state, match('1', 'HT', 0, 0, { visitorteamrc: '1' }));
  assert.deepEqual(r.alerts, [], 'no repeat while still half-time');

  r = step(r.state, match('1', 'FT', 0, 0, { visitorteamrc: '1' }));
  assert.deepEqual(r.alerts.map((a) => a.kind), ['ft']);
  assert.equal(r.alerts[0].title, '🏁 Full-time: Arsenal 0 – 0 Chelsea');
  assert.equal(r.alerts[0].body, 'It ends level');
  assert.equal(r.alerts[0].card.label, 'FT');
  r = step(r.state, match('1', 'FT', 0, 0, { visitorteamrc: '1' }));
  assert.deepEqual(r.alerts, [], 'full-time is sent once');
});

test('kick-off: new match in the first minutes, or pre -> live', () => {
  const s = step(null, match('1', '30')).state;
  let r = step(s, match('1', '31'), match('2', '1'));
  assert.deepEqual(r.alerts.map((a) => [a.kind, a.matchId]), [['start', '2']]);
  r = step(r.state, match('1', '32'), match('2', '2'), match('3', '40'));
  assert.deepEqual(r.alerts, [], 'a match first seen at 40 minutes gets no kick-off alert');
});

test('a match leaving the live list is confirmed finished after two misses', () => {
  let r = step(null, match('1', '89', 2, 1));
  r = step(r.state);
  assert.deepEqual(r.needFinalCheck, []);
  assert.ok(r.state.matches['1'], 'kept while unconfirmed');
  r = step(r.state);
  assert.deepEqual(r.needFinalCheck, ['1']);
  const fa = finalAlert(r.state.matches['1'], { status: 'FT', scoretime: '2 - 1' });
  assert.equal(fa.kind, 'ft');
  assert.equal(fa.title, '🏁 Full-time: Arsenal 2 – 1 Chelsea');
  assert.equal(fa.body, 'Arsenal wins');
  assert.equal(finalAlert(r.state.matches['1'], { status: '90' }), null);
  for (let i = 0; i < 10; i++) r = step(r.state);
  assert.equal(r.state.matches['1'], undefined, 'given up after 10 misses');
});

test('scorer names and topics', () => {
  const d = { events: [
    { type: 'goal', team: 'localteam', player: 'B. Saka', minute: '23' },
    { type: 'yellowcard', team: 'visitorteam', player: 'X', minute: '30' },
    { type: 'goal', team: 'visitorteam', player: 'C. Palmer', minute: '45', extra_min: '2' },
  ] };
  assert.equal(lastEventText(d, ['goal'], 'localteam'), "B. Saka 23'");
  assert.equal(lastEventText(d, ['goal'], 'visitorteam'), "C. Palmer 45+2'");
  assert.equal(lastEventText(null, ['goal']), '');
  const a = { kind: 'goal', matchId: '7', homeId: '1', awayId: '2' };
  assert.deepEqual(topicsFor(a, new Set()), ['team_1_goal', 'team_2_goal', 'match_7_goal']);
  assert.deepEqual(topicsFor(a, new Set(['7'])).at(-1), 'featured_goal');
  assert.equal(condition(topicsFor(a, new Set(['7']))), "'team_1_goal' in topics || 'team_2_goal' in topics || 'match_7_goal' in topics || 'featured_goal' in topics");
  assert.throws(() => condition(['bad topic!']));
  assert.equal(adminTopic('team', '9259'), 'team_9259');
  assert.equal(adminTopic('match', '../x'), 'match_x');
  assert.equal(adminTopic('team', ''), null);
  assert.equal(adminTopic('all'), 'all');
  const m = buildMessage({ topics: ['all'], title: 't', body: 'b', data: { matchId: 5 } });
  assert.equal(m.message.topic, 'all');
  assert.equal(m.message.data.matchId, '5');
  assert.equal(m.message.android.notification.channel_id, 'live_scores');
});

async function testAccount() {
  const keys = await crypto.subtle.generateKey(
    { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
    true,
    ['sign', 'verify'],
  );
  const der = Buffer.from(await crypto.subtle.exportKey('pkcs8', keys.privateKey)).toString('base64');
  const pem = `-----BEGIN PRIVATE KEY-----\n${der.match(/.{1,64}/g).join('\n')}\n-----END PRIVATE KEY-----\n`;
  return { sa: { client_email: 'notifier@test.iam.gserviceaccount.com', private_key: pem, private_key_id: 'k1', project_id: 'demo' }, keys };
}

test('service-account JWT is a valid RS256 signature', async () => {
  const { sa, keys } = await testAccount();
  const jwt = await signJwt(sa, 1000);
  const [h, c, s] = jwt.split('.');
  const claims = JSON.parse(Buffer.from(c, 'base64url').toString());
  assert.equal(claims.iss, sa.client_email);
  assert.equal(claims.exp, 4600);
  assert.match(claims.scope, /firebase\.messaging/);
  const ok = await crypto.subtle.verify('RSASSA-PKCS1-v1_5', keys.publicKey, Buffer.from(s, 'base64url'), new TextEncoder().encode(`${h}.${c}`));
  assert.ok(ok);
});

test('a full run: admin push, match alerts with scorer, status and log', async () => {
  resetTokenCache();
  const { sa } = await testAccount();
  const db = {
    config: { featured: ['1'] },
    'notifier/state': { matches: snapshot(live(match('1', '22', 0, 0))), missing: {} },
    'public/logos': { arsenal: 'https://r2.thesportsdb.com/images/media/team/badge/ars123.png' },
    'push/outbox': { p1: { status: 'pending', title: 'Derby tonight', body: 'Kick-off 8pm', target: 'all' }, p2: { status: 'pending', title: 'Later', target: 'all', sendAt: Date.now() + 3600e3 } },
  };
  const sent = [];
  const patches = [];
  const fetchImpl = async (url, init = {}) => {
    const u = new URL(url);
    const json = (v, status = 200) => new Response(JSON.stringify(v), { status });
    if (u.hostname === 'oauth2.googleapis.com') return json({ access_token: 'tok', expires_in: 3600 });
    if (u.hostname === 'fcm.googleapis.com') {
      assert.equal(init.headers.authorization, 'Bearer tok');
      sent.push(JSON.parse(init.body).message);
      return json({ name: `projects/demo/messages/${sent.length}` });
    }
    if (u.hostname === 'api.test') {
      if (u.pathname === '/live') return json(live(match('1', '23', 1, 0)));
      if (u.pathname === '/match/1') return json({ events: [{ type: 'goal', team: 'localteam', player: 'B. Saka', minute: '23' }] });
    }
    if (u.hostname === 'db.test') {
      assert.equal(init.headers.authorization, 'Bearer tok');
      const path = u.pathname.replace(/^\//, '').replace(/\.json$/, '');
      if (init.method === 'GET') return json(db[path] ?? null);
      if (init.method === 'PUT') {
        db[path] = JSON.parse(init.body);
        return json(db[path]);
      }
      if (init.method === 'PATCH') {
        patches.push([path, JSON.parse(init.body)]);
        return json({});
      }
    }
    throw new Error(`unexpected ${url}`);
  };
  const env = { FIREBASE_SERVICE_ACCOUNT: JSON.stringify(sa), RTDB_URL: 'https://db.test', API_URL: 'https://api.test', FIREBASE_PROJECT_ID: 'demo' };
  const status = await runOnce(env, fetchImpl, Date.UTC(2026, 11, 31, 12, 30));
  assert.equal(status.ok, true);
  assert.equal(status.sent, 2);
  assert.equal(status.outbox, 1, 'the scheduled push waits');
  assert.equal(sent[0].topic, 'all');
  assert.equal(sent[0].notification.title, 'Derby tonight');
  const goal = sent[1];
  assert.equal(goal.notification.title, "⚽ GOAL! Arsenal (23')");
  assert.equal(goal.notification.body, "Arsenal 1 – 0 Chelsea\nB. Saka 23' · Premier League");
  assert.equal(goal.notification.image, "https://scoremate-notifier.gevintechsolutions.workers.dev/card.png?h=ars123.png&a=&s=1-0&l=23%27");
  assert.match(goal.condition, /'featured_goal' in topics/);
  assert.equal(goal.data.matchId, '1');
  assert.deepEqual(patches[0], ['', { 'push/outbox/p1/status': 'sending' }], 'claimed before sending');
  assert.deepEqual(patches[1], ['', { 'push/outbox/p1/status': 'sent', 'push/outbox/p1/sentAt': Date.UTC(2026, 11, 31, 12, 30) }]);
  const final = patches.at(-1);
  assert.equal(final[0], 'notifier');
  assert.equal(final[1].status.sent, 2);
  assert.equal(Object.keys(final[1]).filter((k) => k.startsWith('log/20261231/')).length, 2);
  assert.equal(db['notifier/state'].matches['1'].h, 1);
});

test('alerts switched off by the admin: only admin pushes are sent', async () => {
  resetTokenCache();
  const { sa } = await testAccount();
  let apiCalls = 0;
  const fetchImpl = async (url, init = {}) => {
    const u = new URL(url);
    const json = (v) => new Response(JSON.stringify(v));
    if (u.hostname === 'oauth2.googleapis.com') return json({ access_token: 'tok', expires_in: 3600 });
    if (u.hostname === 'api.test') apiCalls++;
    if (u.hostname === 'db.test' && init.method === 'GET') return json(u.pathname === '/config.json' ? { alertsEnabled: false } : null);
    return json({});
  };
  const env = { FIREBASE_SERVICE_ACCOUNT: JSON.stringify(sa), RTDB_URL: 'https://db.test', API_URL: 'https://api.test' };
  const status = await runOnce(env, fetchImpl);
  assert.equal(apiCalls, 0);
  assert.equal(status.sent, 0);
});

test('service account secret: forgiving parse, plain errors', async () => {
  const { readServiceAccount } = await import('../src/index.js');
  assert.throws(() => readServiceAccount(''), /empty or missing/);
  assert.throws(() => readServiceAccount('{"type": "service_account"'), /whole JSON key file/);
  assert.throws(() => readServiceAccount('{"a":1}'), /no client_email/);
  const good = { client_email: 'x@y.iam.gserviceaccount.com', private_key: '-----BEGIN PRIVATE KEY-----\nAAA\n-----END PRIVATE KEY-----\n' };
  assert.equal(readServiceAccount(JSON.stringify(good)).client_email, good.client_email);
  // Wrapped as a quoted JSON string.
  assert.equal(readServiceAccount(JSON.stringify(JSON.stringify(good))).client_email, good.client_email);
  // Line breaks pasted as backslash-n characters.
  const flat = readServiceAccount(JSON.stringify({ ...good, private_key: good.private_key.replace(/\n/g, '\\n') }));
  assert.ok(flat.private_key.includes('\n') && !flat.private_key.includes('\\n'));
});

test('check page names the failing step without showing the key', async () => {
  const { check } = await import('../src/index.js');
  const { sa } = await testAccount();
  resetTokenCache();
  const refused = async () => new Response('{"error":"invalid_grant","error_description":"Invalid JWT Signature."}', { status: 400 });
  const env = { FIREBASE_SERVICE_ACCOUNT: JSON.stringify(sa), RTDB_URL: 'https://db.example', FIREBASE_PROJECT_ID: 'demo' };
  const r1 = await check(env, refused);
  assert.equal(r1.ok, false);
  assert.match(r1.google, /refused the key/);
  assert.ok(!JSON.stringify(r1).includes('PRIVATE KEY'));
  const wrong = await check({ ...env, FIREBASE_PROJECT_ID: 'other' }, refused);
  assert.match(wrong.key, /Wrong project/);
  resetTokenCache();
  const okFetch = async (url) =>
    String(url).includes('token')
      ? new Response(JSON.stringify({ access_token: 't', expires_in: 3600 }))
      : new Response(JSON.stringify({ lastRun: 1767182400000, error: '' }));
  const r2 = await check(env, okFetch);
  assert.equal(r2.ok, true);
  assert.match(r2.database, /OK/);
  resetTokenCache();
});

test('database helper calls fetch without binding it to itself (Workers "Illegal invocation")', async () => {
  const { Rtdb } = await import('../src/rtdb.js');
  // A fetch that, like the Workers global, fails when called with a foreign `this`.
  function strictFetch() {
    if (this !== undefined && this !== globalThis) throw new TypeError('Illegal invocation');
    return Promise.resolve(new Response('{"ok":true}'));
  }
  const db = new Rtdb('https://db.example', 't', strictFetch);
  assert.deepEqual(await db.get('notifier/status'), { ok: true });
});

test('football API goes through the service binding when there is one', async () => {
  const { apiFetch } = await import('../src/index.js');
  const seen = [];
  const env = { API_URL: 'https://api.example', API: { fetch: async (req) => (seen.push(req.url), new Response('[]')) } };
  await apiFetch(env, 'https://api.example/live', undefined, async () => assert.fail('public fetch used'));
  assert.deepEqual(seen, ['https://api.example/live']);
  let publicCalls = 0;
  await apiFetch({ API_URL: 'https://api.example' }, 'https://api.example/live', undefined, async () => (publicCalls++, new Response('[]')));
  assert.equal(publicCalls, 1);
});

test('send now: only a signed-in admin, sends the queued push at once', async () => {
  const { sendNow } = await import('../src/index.js');
  resetTokenCache();
  const { sa } = await testAccount();
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const idToken = `${b64({ alg: 'RS256' })}.${b64({ user_id: 'admin1' })}.sig`;
  const sent = [];
  const mk = (isAdmin) => async (url, init = {}) => {
    const u = new URL(url);
    const json = (v) => new Response(JSON.stringify(v));
    if (u.pathname === '/admins/admin1.json') {
      assert.equal(u.searchParams.get('auth'), idToken);
      return json(isAdmin ? true : null);
    }
    if (u.hostname === 'oauth2.googleapis.com') return json({ access_token: 'tok', expires_in: 3600 });
    if (u.hostname === 'fcm.googleapis.com') return (sent.push(JSON.parse(init.body).message), json({ name: 'x' }));
    if (u.hostname === 'db.test' && (init.method || 'GET') === 'GET' && u.pathname === '/push/outbox.json')
      return json({ p1: { title: 'Hello', target: 'all', status: 'pending', createdAt: 1 } });
    return json({});
  };
  const env = { FIREBASE_SERVICE_ACCOUNT: JSON.stringify(sa), RTDB_URL: 'https://db.test', FIREBASE_PROJECT_ID: 'demo' };
  assert.equal((await sendNow(env, 'garbage', mk(true))).status, 401);
  assert.equal((await sendNow(env, idToken, mk(false))).status, 403);
  assert.equal(sent.length, 0);
  const r = await sendNow(env, idToken, mk(true));
  assert.equal(r.ok, true);
  assert.equal(r.sent, 1);
  assert.equal(sent[0].topic, 'all');
  resetTokenCache();
});

test('big leagues: every match alert also goes to featured topics', async () => {
  const { topicsFor } = await import('../src/diff.js');
  const a = { kind: 'goal', matchId: '9', homeId: '1', awayId: '2', leagueKey: 'EnglandPremierLeague' };
  assert.ok(topicsFor(a, new Set(), new Set(['EnglandPremierLeague'])).includes('featured_goal'));
  assert.ok(!topicsFor(a, new Set(), new Set(['ItalySerieA'])).includes('featured_goal'));
  assert.ok(!topicsFor({ ...a, leagueKey: '' }, new Set(), new Set(['EnglandPremierLeague'])).includes('featured_goal'));
  const { snapshot } = await import('../src/diff.js');
  const s = snapshot([{ country: 'England', leagues: [{ league: 'Premier League', key: 'EnglandPremierLeague', matches: [{ id: '5', localteam: 'A', visitorteam: 'B', scoretime: '0 - 0', status: '10' }] }] }]);
  assert.equal(s['5'].key, 'EnglandPremierLeague');
});

test("morning digest lists today's big-league games that haven't started", async () => {
  const { digest } = await import('../src/diff.js');
  const feed = {
    games: [
      { league: 'English Premier League', home: 'Leeds United', away: 'Everton', state: 'pre' },
      { league: 'EFL Championship', home: 'Millwall', away: 'Wolves', state: 'pre' },
      { league: 'English Premier League', home: 'Arsenal', away: 'Chelsea', state: 'in' },
      { league: 'Egyptian Premier League', home: 'Al Ahly', away: 'Zamalek', state: 'pre' },
    ],
  };
  const d = digest(feed, ['EnglandPremierLeague', 'ItalySerieA']);
  assert.equal(d.count, 1);
  assert.equal(d.body, 'Leeds United v Everton');
  assert.equal(digest(feed, ['ItalySerieA']), null);
  const many = { games: Array.from({ length: 6 }, (_, i) => ({ league: 'Saudi Pro League', home: `H${i}`, away: `A${i}`, state: 'pre' })) };
  assert.match(digest(many, ['SaudiArabiaProLeague']).body, /\+2 more$/);
});

test('fixtures: rounds with exact UTC kick-off, crests by team name, stale pick', async () => {
  const { fetchLeague, pickStale, publicPayload, kickoff, teamKey } = await import('../src/fixtures.js');
  assert.equal(kickoff({ strTimestamp: '2027-01-03T14:00:00' }), Date.UTC(2027, 0, 3, 14, 0));
  assert.equal(kickoff({ dateEvent: '2027-01-03', strTime: '19:45:00' }), Date.UTC(2027, 0, 3, 19, 45));
  assert.equal(teamKey('Bodø/Glimt'), 'bodoglimt');
  const seen = [];
  const ev = (id, r, h, a, ts) => ({ idEvent: id, intRound: String(r), strSeason: '2026-2027', strHomeTeam: h, strAwayTeam: a, strTimestamp: ts, strHomeTeamBadge: `https://x/${h}.png`, strAwayTeamBadge: `https://x/${a}.png`, strStatus: 'NS' });
  const fetchImpl = async (url) => {
    const u = new URL(url);
    seen.push(u.pathname.split('/').pop() + u.search);
    const json = (v) => new Response(JSON.stringify(v));
    if (u.pathname.endsWith('lookupleague.php')) return json({ leagues: [{ strLeague: 'English Premier League', strBadge: 'https://x/epl.png', strCurrentSeason: '2026-2027' }] });
    if (u.pathname.endsWith('eventsnextleague.php')) return json({ events: [ev('1', 20, 'Leeds United', 'Everton', '2027-01-05T19:30:00')] });
    if (u.search.includes('r=20')) return json({ events: [ev('1', 20, 'Leeds United', 'Everton', '2027-01-05T19:30:00'), ev('2', 20, 'Arsenal', 'Brentford', '2027-01-05T19:45:00')] });
    if (u.search.includes('r=21')) return json({ events: [ev('3', 21, 'Chelsea', 'Sunderland', '2027-01-16T15:00:00')] });
    return json({});
  };
  const l = await fetchLeague(4328, fetchImpl);
  assert.equal(seen.length, 4);
  assert.equal(l.badge, 'https://x/epl.png');
  assert.deepEqual(l.events.map((e) => e.id), ['1', '2', '3']);
  assert.equal(l.events[0].t, Date.UTC(2027, 0, 5, 19, 30));
  assert.equal(l.logos.leedsunited, 'https://x/Leeds United.png');
  const now = Date.UTC(2027, 0, 4);
  assert.equal(pickStale(['EnglandPremierLeague', 'ItalySerieA', 'NotMapped'], { EnglandPremierLeague: { updatedAt: now - 60000 } }, now), 'ItalySerieA');
  assert.equal(pickStale(['EnglandPremierLeague'], { EnglandPremierLeague: { updatedAt: now - 60000 } }, now), null);
  const pub = publicPayload({ fixtures: { EnglandPremierLeague: { ...l, events: [...l.events, { id: 'old', t: now - 5 * 86400000 }] } }, logos: l.logos }, now);
  assert.deepEqual(pub.leagues.EnglandPremierLeague.events.map((e) => e.id), ['1', '2', '3']);
  assert.equal(pub.leagueBadges.EnglandPremierLeague, 'https://x/epl.png');
});

test('news push: newest unsent headline from the last day, bigger picture', async () => {
  const { pickNews } = await import('../src/index.js');
  const now = Date.UTC(2027, 0, 2, 12);
  const body = {
    items: [
      { title: 'Old', link: 'https://bbc.co.uk/a', ts: String((now - 30 * 3600 * 1000) / 1000) },
      { title: 'Newest', link: 'https://bbc.co.uk/b', description: 'Big story', image: 'https://ichef.bbci.co.uk/ace/standard/240/x.jpg', ts: String((now - 3600 * 1000) / 1000) },
      { title: 'Earlier', link: 'https://bbc.co.uk/c', ts: String((now - 7200 * 1000) / 1000) },
    ],
  };
  const p = pickNews(body, [], now);
  assert.equal(p.title, 'Newest');
  assert.equal(p.image, 'https://ichef.bbci.co.uk/ace/standard/976/x.jpg');
  assert.equal(pickNews(body, ['https://bbc.co.uk/b'], now).title, 'Earlier');
  assert.equal(pickNews(body, ['https://bbc.co.uk/b', 'https://bbc.co.uk/c'], now), null);
});

test('scoreboard picture: crest lookup by short names, a valid PNG, bad input refused', async () => {
  const { crestFor, cardUrl, cardResponse, decodePng } = await import('../src/card.js');
  const logos = {
    brightonandhovealbion: 'https://r2.thesportsdb.com/images/media/team/badge/bri111.png',
    manchesterunited: 'https://r2.thesportsdb.com/images/media/team/badge/mun222.png',
    manchestercity: 'https://r2.thesportsdb.com/images/media/team/badge/mci333.png',
  };
  assert.match(crestFor('Brighton', logos), /bri111/);
  assert.match(crestFor('Manchester Utd', logos), /mun222/);
  assert.match(crestFor('Man City', logos), /mci333/);
  assert.equal(crestFor('Manchester', logos), '', 'ambiguous prefix gives nothing');
  assert.equal(crestFor('Brighton U21', logos), '', 'youth sides get no senior crest');
  assert.equal(cardUrl('https://w', { home: 'X', away: 'Y', h: 0, a: 0 }, logos), '');
  assert.equal(cardUrl('https://w', { home: 'Brighton', away: 'Man Utd', h: 2, a: 1 }, logos, 'FT'), 'https://w/card.png?h=bri111.png&a=mun222.png&s=2-1&l=FT');

  // A 2x2 RGBA crest served for both sides.
  const { encodePng } = await import('../src/card.js');
  const tiny = await encodePng(2, 2, new Uint8Array([255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255]));
  const decoded = await decodePng(tiny);
  assert.deepEqual([decoded.w, decoded.h, ...decoded.data.slice(0, 4)], [2, 2, 255, 0, 0, 255]);
  let fetched = 0;
  const fetchImpl = async (u) => {
    assert.match(String(u), /^https:\/\/r2\.thesportsdb\.com\/images\/media\/team\/badge\/(bri111|mun222)\.png\/small$/);
    fetched++;
    return new Response(tiny);
  };
  const res = await cardResponse(new URL("https://w/card.png?h=bri111.png&a=mun222.png&s=2-1&l=67'"), fetchImpl);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'image/png');
  const png = await decodePng(await res.arrayBuffer());
  assert.equal(png.w, 576);
  assert.equal(fetched, 2);
  for (const bad of ['h=../x.png&s=1-0', 'h=a.png&s=100-0', 'h=abcd.png&s=1-0&l=<b>', 'h=https://evil.png&s=1-0']) {
    assert.equal((await cardResponse(new URL(`https://w/card.png?${bad}`), fetchImpl)).status, 400, bad);
  }
});
