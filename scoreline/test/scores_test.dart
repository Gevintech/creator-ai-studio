import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/models.dart';
import 'package:scoreline/services/scores.dart';

import 'helpers.dart';

void main() {
  late FakeFeed feed;
  late ScoresController c;

  void setUpFeed({int poll = 20}) {
    feed = FakeFeed();
    c = ScoresController(client: feed.client, pollSeconds: poll);
  }

  void minGapHolds(List<DateTime> times) {
    for (var i = 1; i < times.length; i++) {
      expect(times[i].difference(times[i - 1]).inMilliseconds, greaterThanOrEqualTo(15000),
          reason: 'requests ${i - 1} and $i were closer than 15 s');
    }
  }

  group('main API', () {
    test('fetches on start, then every 20 s; scores, minute and red cards update', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('1', '67', h: 1, a: 0)];
        c.start();
        f.flushMicrotasks();
        expect(feed.times.length, 1);
        expect(feed.uris.first.toString(), 'https://apifootball.gevintechsolutions.workers.dev/live');
        final g = c.byId('1')!;
        expect(g.isPrimary, isTrue);
        expect(g.homeScore, 1);
        expect(g.label, "67'");
        expect(g.league, 'England · Premier League');
        expect(g.homeId, '100');

        feed.primary = [pm('1', '68', h: 2, a: 0, homeRed: 1)];
        f.elapse(const Duration(seconds: 20));
        expect(feed.times.length, 2);
        expect(c.byId('1')!.homeScore, 2);
        expect(c.byId('1')!.label, "68'");
        expect(c.byId('1')!.homeRed, 1);
        expect(c.delayed, isFalse);
        expect(c.usingBackup, isFalse);
        c.stop();
      });
    });

    test('statuses: minute, HT, FT, AET, postponed, not started', () {
      Game p(String status) => Game.fromPrimary(pm('x', status, h: 1, a: 1))!;
      expect(p('45+2').label, "45+2'");
      expect(p('45+2').isLive, isTrue);
      expect(p('HT').label, 'HT');
      expect(p('HT').isLive, isTrue);
      expect(p('FT').state, GameState.post);
      expect(p('AET').label, 'AET');
      expect(p('Postp.').label, 'Postp');
      expect(p('Postp.').hasScore, isFalse);
      final pre = Game.fromPrimary(pm('x', '15:00', time: '15:00'))!;
      expect(pre.state, GameState.pre);
      expect(pre.hasScore, isFalse);
      expect(pre.label, hhmm(DateTime.utc(2026, 12, 31, 15).toLocal()));
    });

    test('a game that leaves the live list is kept as finished for 3 hours', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('1', '89', h: 2, a: 1), pm('2', '30')];
        c.start();
        f.flushMicrotasks();
        feed.primary = [pm('2', '31')];
        f.elapse(const Duration(seconds: 20));
        expect(c.byId('1')!.state, GameState.post);
        expect(c.byId('1')!.label, 'FT');
        expect(c.byId('1')!.homeScore, 2);
        f.elapse(const Duration(hours: 3, minutes: 1));
        expect(c.byId('1'), isNull);
        expect(c.byId('2'), isNotNull);
        c.stop();
      });
    });

    test('a finished game is frozen at its final score', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('f', 'FT', h: 2, a: 1)];
        c.start();
        f.flushMicrotasks();
        feed.primary = [pm('f', '90', h: 3, a: 1)]; // glitchy later copy
        f.elapse(const Duration(seconds: 20));
        expect(c.byId('f')!.state, GameState.post);
        expect(c.byId('f')!.homeScore, 2);
        c.stop();
      });
    });
  });

  group('backup feed', () {
    test("adds today's upcoming and finished games, never duplicating the main API", () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('1', '67', h: 1, home: 'Manchester City', away: 'Arsenal')];
        feed.games = [
          game('b1', 'in', h: 1, clock: "67'", home: 'Man City', away: 'Arsenal FC'), // same fixture, live
          game('b2', 'post', h: 0, a: 2, status: 'FT', home: 'Real Madrid', away: 'Sevilla'),
          game('b3', 'pre', status: 'Sat 3:00 PM', home: 'Lagos Falcons', away: 'Accra Royals'),
          game('b4', 'post', h: 1, a: 1, status: 'FT', home: 'Man City', away: 'Arsenal'), // finished copy
        ];
        c.start();
        f.flushMicrotasks();
        expect(c.games.map((g) => g.id), ['1', 'b2', 'b3']);
        expect(c.byId('b2')!.isPrimary, isFalse);
        c.stop();
      });
    });

    test('is asked at most once a minute while the main API works', () {
      fakeAsync((f) {
        setUpFeed();
        c.start();
        f.elapse(const Duration(seconds: 121));
        expect(feed.times.length, 7); // 0, 20 ... 120
        expect(feed.backupTimes.length, 3); // 0, 60, 120
        c.stop();
      });
    });

    test('takes over when the main API fails, and hands back when it recovers', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('1', '10', h: 1)];
        feed.games = [game('b1', 'in', h: 0, a: 3, clock: "50'", home: 'Porto Azul', away: 'Lisboa Verde')];
        c.start();
        f.flushMicrotasks();
        expect(c.byId('b1'), isNull); // live games come from the main API

        feed.primaryStatus = 503;
        f.elapse(const Duration(seconds: 20));
        expect(c.usingBackup, isTrue);
        expect(c.byId('b1')!.awayScore, 3);
        expect(c.delayed, isFalse);
        expect(feed.backupTimes.length, 2, reason: 'backup polled every tick while it is the source');

        feed.primaryStatus = 200;
        feed.primary = [pm('1', '12', h: 2)];
        f.elapse(const Duration(seconds: 20));
        expect(c.usingBackup, isFalse);
        expect(c.byId('1')!.homeScore, 2);
        c.stop();
      });
    });

    test('a stale backup copy is shown but marked delayed', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primaryDown = true;
        feed.games = [game('1', 'in', h: 1, clock: "10'")];
        feed.stale = true;
        c.start();
        f.flushMicrotasks();
        expect(c.byId('1')!.homeScore, 1);
        expect(c.delayed, isTrue);
        expect(c.lastFailed, isFalse);
        c.stop();
      });
    });

    test('can be switched off by the admin', () {
      fakeAsync((f) {
        setUpFeed();
        c.configure(backupEnabled: false);
        feed.primary = [pm('1', '10')];
        feed.games = [game('b', 'pre')];
        c.start();
        f.elapse(const Duration(seconds: 61));
        expect(feed.backupTimes, isEmpty);
        expect(c.byId('b'), isNull);
        c.stop();
      });
    });

    test('same-fixture matching tolerates name differences', () {
      Game b(String h, String a) => Game.fromJson(game('x', 'pre', home: h, away: a))!;
      Game p(String h, String a) => Game.fromPrimary(pm('y', '10', home: h, away: a))!;
      expect(sameFixture(p('Manchester United', 'Tottenham Hotspur'), b('Man United', 'Tottenham')), isTrue);
      expect(sameFixture(p('Atlético Madrid', 'Real Betis'), b('Atletico Madrid', 'Betis')), isTrue);
      expect(sameFixture(p('Manchester United', 'Chelsea'), b('Manchester City', 'Chelsea')), isFalse);
      expect(sameFixture(p('Arsenal', 'Chelsea'), b('Chelsea', 'Arsenal')), isFalse);
    });
  });

  group('failures', () {
    test('when both sources fail the old scores stay and are marked delayed', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('1', '10', h: 1)];
        c.start();
        f.flushMicrotasks();
        feed.down = true;
        f.elapse(const Duration(seconds: 20));
        expect(c.byId('1')!.homeScore, 1);
        expect(c.delayed, isTrue);
        expect(c.lastFailed, isTrue);
        // The timer keeps running and recovers.
        feed.down = false;
        feed.primary = [pm('1', '11', h: 2)];
        f.elapse(const Duration(seconds: 20));
        expect(c.byId('1')!.homeScore, 2);
        expect(c.delayed, isFalse);
        c.stop();
      });
    });

    test('503 and 429 from both leave scores untouched', () {
      fakeAsync((f) {
        setUpFeed();
        feed.primary = [pm('1', '10', h: 1)];
        c.start();
        f.flushMicrotasks();
        for (final code in [503, 429]) {
          feed.primaryStatus = code;
          feed.status = code;
          f.elapse(const Duration(seconds: 20));
          expect(c.games.length, 1);
          expect(c.byId('1')!.homeScore, 1);
          expect(c.delayed, isTrue);
        }
        c.stop();
      });
    });

    test('no games is normal, not an error', () {
      fakeAsync((f) {
        setUpFeed();
        c.start();
        f.flushMicrotasks();
        expect(c.games, isEmpty);
        expect(c.loading, isFalse);
        expect(c.lastFailed, isFalse);
        c.stop();
      });
    });
  });

  group('timing', () {
    test('never two requests closer than 15 s, even with manual refreshes', () {
      fakeAsync((f) {
        setUpFeed();
        c.start();
        f.flushMicrotasks();
        c.refresh(); // pull-to-refresh right away
        f.elapse(const Duration(seconds: 1));
        c.refresh();
        c.configure(pollSeconds: 25); // admin change restarts the timer
        f.elapse(const Duration(seconds: 120));
        expect(feed.times.length, greaterThan(4));
        minGapHolds(feed.times);
        minGapHolds(feed.backupTimes);
        c.stop();
      });
    });

    test('poll interval below 15 s is raised to 15 s', () {
      fakeAsync((f) {
        setUpFeed(poll: 5);
        expect(c.interval, const Duration(seconds: 15));
        c.start();
        f.elapse(const Duration(seconds: 61));
        expect(feed.times.length, 5); // 0, 15, 30, 45, 60
        minGapHolds(feed.times);
        c.stop();
      });
    });

    test('a tick is skipped while a request is still in flight', () {
      fakeAsync((f) {
        setUpFeed();
        c.start();
        f.flushMicrotasks();
        feed.hold = Completer();
        f.elapse(const Duration(seconds: 20)); // request 2 starts and hangs
        expect(feed.times.length, 2);
        f.elapse(const Duration(seconds: 9));
        expect(c.inFlight, isTrue);
        feed.hold!.complete();
        feed.hold = null;
        f.flushMicrotasks();
        expect(c.inFlight, isFalse);
        f.elapse(const Duration(seconds: 11));
        expect(feed.times.length, 3);
        minGapHolds(feed.times);
        c.stop();
      });
    });

    test('stops in the background; refetches and restarts on return', () {
      fakeAsync((f) {
        setUpFeed();
        c.start();
        f.flushMicrotasks();
        c.stop(); // app went to background
        f.elapse(const Duration(minutes: 5));
        expect(feed.times.length, 1);
        c.start(); // back to the front
        f.flushMicrotasks();
        expect(feed.times.length, 2);
        f.elapse(const Duration(seconds: 20));
        expect(feed.times.length, 3);
        minGapHolds(feed.times);
        c.stop();
      });
    });

    test('returning within 15 s waits for the gap instead of firing early', () {
      fakeAsync((f) {
        setUpFeed();
        c.start();
        f.flushMicrotasks();
        c.stop();
        f.elapse(const Duration(seconds: 5));
        c.start();
        f.flushMicrotasks();
        expect(feed.times.length, 1);
        f.elapse(const Duration(seconds: 10));
        expect(feed.times.length, 2);
        minGapHolds(feed.times);
        c.stop();
      });
    });
  });
}
