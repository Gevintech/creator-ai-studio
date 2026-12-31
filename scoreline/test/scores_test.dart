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

  void minGapHolds() {
    for (var i = 1; i < feed.times.length; i++) {
      expect(feed.times[i].difference(feed.times[i - 1]).inMilliseconds, greaterThanOrEqualTo(15000),
          reason: 'requests ${i - 1} and $i were closer than 15 s');
    }
  }

  test('fetches on start, then every 20 s; in-play scores and clocks update', () {
    fakeAsync((f) {
      setUpFeed();
      feed.games = [game('1', 'in', h: 1, a: 0, clock: "67'")];
      c.start();
      f.flushMicrotasks();
      expect(feed.times.length, 1);
      expect(feed.uris.first.toString(), 'https://live-scores.gevintechsolutions.workers.dev/live?league=all');
      expect(c.byId('1')!.homeScore, 1);
      expect(c.byId('1')!.label, "67'");

      feed.games = [game('1', 'in', h: 2, a: 0, clock: "68'")];
      f.elapse(const Duration(seconds: 20));
      expect(feed.times.length, 2);
      expect(c.byId('1')!.homeScore, 2);
      expect(c.byId('1')!.label, "68'");
      expect(c.delayed, isFalse);
      c.stop();
    });
  });

  test('pre games show no score; finished games show FT and freeze', () {
    fakeAsync((f) {
      setUpFeed();
      feed.games = [game('p', 'pre', status: 'Sat 3:00 PM'), game('f', 'post', h: 2, a: 1, status: 'FT')];
      c.start();
      f.flushMicrotasks();
      expect(c.byId('p')!.hasScore, isFalse);
      expect(c.byId('p')!.label, 'Sat 3:00 PM');
      expect(c.byId('f')!.label, 'FT');
      // A glitchy later copy must not un-finish the game.
      feed.games = [game('p', 'pre', status: 'Sat 3:00 PM'), game('f', 'in', h: 3, a: 1, clock: "90'")];
      f.elapse(const Duration(seconds: 20));
      expect(c.byId('f')!.state, GameState.post);
      expect(c.byId('f')!.homeScore, 2);
      c.stop();
    });
  });

  test('rows update in place by id; games that leave the feed are removed', () {
    fakeAsync((f) {
      setUpFeed();
      feed.games = [game('a', 'in', clock: "1'"), game('b', 'in', clock: "2'"), game('c', 'pre')];
      c.start();
      f.flushMicrotasks();
      expect(c.games.map((g) => g.id), ['a', 'b', 'c']);
      feed.games = [game('a', 'in', clock: "2'"), game('c', 'in', clock: "1'")];
      f.elapse(const Duration(seconds: 20));
      expect(c.games.map((g) => g.id), ['a', 'c']);
      expect(c.byId('b'), isNull);
      c.stop();
    });
  });

  test('a dropped connection keeps the old scores and marks them delayed', () {
    fakeAsync((f) {
      setUpFeed();
      feed.games = [game('1', 'in', h: 1, clock: "10'")];
      c.start();
      f.flushMicrotasks();
      feed.throwError = true;
      f.elapse(const Duration(seconds: 20));
      expect(c.byId('1')!.homeScore, 1);
      expect(c.delayed, isTrue);
      expect(c.lastFailed, isTrue);
      // The timer keeps running and recovers.
      feed.throwError = false;
      feed.games = [game('1', 'in', h: 2, clock: "11'")];
      f.elapse(const Duration(seconds: 20));
      expect(c.byId('1')!.homeScore, 2);
      expect(c.delayed, isFalse);
      c.stop();
    });
  });

  test('503 and 429 leave scores untouched', () {
    fakeAsync((f) {
      setUpFeed();
      feed.games = [game('1', 'in', h: 1, clock: "10'")];
      c.start();
      f.flushMicrotasks();
      for (final code in [503, 429]) {
        feed.status = code;
        f.elapse(const Duration(seconds: 20));
        expect(c.games.length, 1);
        expect(c.byId('1')!.homeScore, 1);
        expect(c.delayed, isTrue);
      }
      c.stop();
    });
  });

  test('stale data is shown but marked delayed', () {
    fakeAsync((f) {
      setUpFeed();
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

  test('empty games is normal, not an error', () {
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

  test('never two requests closer than 15 s, even with manual refreshes and league switches', () {
    fakeAsync((f) {
      setUpFeed();
      c.start();
      f.flushMicrotasks();
      c.refresh(); // pull-to-refresh right away
      c.setLeague('eng.1'); // and a league switch
      f.elapse(const Duration(seconds: 1));
      c.refresh();
      f.elapse(const Duration(seconds: 120));
      expect(feed.times.length, greaterThan(4));
      minGapHolds();
      expect(feed.uris.last.queryParameters['league'], 'eng.1');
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
      minGapHolds();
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
      f.elapse(const Duration(seconds: 9)); // under the 12 s timeout, a tick would be due soon
      expect(c.inFlight, isTrue);
      feed.hold!.complete();
      feed.hold = null;
      f.flushMicrotasks();
      expect(c.inFlight, isFalse);
      f.elapse(const Duration(seconds: 11));
      expect(feed.times.length, 3);
      minGapHolds();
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
      minGapHolds();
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
      minGapHolds();
      c.stop();
    });
  });
}
