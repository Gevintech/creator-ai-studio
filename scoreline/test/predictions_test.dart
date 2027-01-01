import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/models.dart';
import 'package:scoreline/predictions.dart';

import 'widget_test.dart' show pump, settle, sampleFeed;

void main() {
  test('points: exact 3, right result 1, doubled x2', () {
    expect(Prediction.score(2, 1, 2, 1), 3);
    expect(Prediction.score(1, 0, 3, 1), 1);
    expect(Prediction.score(1, 1, 0, 0), 1);
    expect(Prediction.score(0, 2, 1, 0), 0);
    const p = Prediction(id: '1', home: 'A', away: 'B', h: 2, a: 0, doubled: true, finalH: 2, finalA: 0);
    expect(p.points, 6);
    expect(Prediction.fromJson(p.toJson())!.points, 6);
    expect(rankFor(0), 'Rookie');
    expect(rankFor(65), 'Pundit');
    expect(nextRankAt(65), 150);
  });

  testWidgets('predict an upcoming match from its page, settle at full-time', (t) async {
    final s = await pump(t, sampleFeed());
    expect(find.textContaining('Predict'), findsWidgets); // banner on the Matches list
    final g = s.scores.games.firstWhere((g) => g.state == GameState.pre);
    await t.tap(find.text(g.home).first);
    await settle(t);
    await t.ensureVisible(find.text('Lock in my prediction'));
    await t.tap(find.byIcon(Icons.add_rounded).first);
    await t.pump();
    await t.tap(find.text('Lock in my prediction'));
    await settle(t);
    final p = s.predictionFor(g.id)!;
    expect((p.h, p.a), (2, 1));
    expect(find.text('Watch a video: double points'), findsOneWidget);

    s.settleFrom(Game(
        id: g.id, source: g.source, league: g.league, leagueKey: '', country: '', home: g.home, away: g.away,
        homeId: '', awayId: '', homeScore: 2, awayScore: 1, state: GameState.post, clock: '', status: 'FT'));
    expect(s.predictionPoints, 3);
    expect(s.exactHits, 1);
  });

  testWidgets('alerts prompt shows first, then at most daily', (t) async {
    final s = await pump(t, sampleFeed());
    s.pushAllowed = false;
    expect(s.shouldPromptPush, isTrue);
    s.markPushPrompted();
    expect(s.shouldPromptPush, isFalse);
  });

  testWidgets('GO PRO at the top opens Premium', (t) async {
    await pump(t, sampleFeed());
    await t.tap(find.text('GO PRO'));
    await settle(t);
    expect(find.textContaining('Premium'), findsWidgets);
  });
}
