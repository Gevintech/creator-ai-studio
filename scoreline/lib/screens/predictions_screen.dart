import 'package:flutter/material.dart';

import '../models.dart';
import '../predictions.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'match_screen.dart';

void openPredictions(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PredictionsScreen()));

/// Whether a rewarded video is offered (else doubling is free, e.g. for Premium).
bool _videoOffered(AppState s) => !s.premium && s.settings.adsEnabled && s.settings.rewardedEnabled;

/// "Predict the score" on a match's Summary tab: pick before kick-off, see points after.
class PredictCard extends StatefulWidget {
  const PredictCard({super.key, required this.game});
  final Game game;
  @override
  State<PredictCard> createState() => _PredictCardState();
}

class _PredictCardState extends State<PredictCard> {
  int? _h, _a;
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final g = widget.game;
    final p = s.predictionFor(g.id);
    if (g.state == GameState.post && p != null && !p.settled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => s.settleFrom(g));
    }
    if (p == null && !s.canPredict(g)) return const SizedBox.shrink();

    if (p != null && p.settled) {
      final pts = p.points;
      return SectionCard(
        title: 'Your prediction',
        child: Row(children: [
          _bigScore('${p.h} - ${p.a}'),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              p.exact ? 'Exact score! Brilliant.' : (pts > 0 ? 'Right result.' : 'Not this time.'),
              style: TextStyle(fontWeight: FontWeight.w700, color: C.muted2),
            ),
          ),
          _pointsPill(pts, p.doubled),
        ]),
      );
    }

    final locked = !s.canPredict(g);
    final editing = p == null || _editing;
    final h = _h ?? p?.h ?? 1, a = _a ?? p?.a ?? 1;
    Widget side(String name, int v, void Function(int) set) => Expanded(
          child: Column(children: [
            TeamBadge(name: name, size: 34),
            const SizedBox(height: 6),
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _step(Icons.remove_rounded, v > 0 ? () => set(v - 1) : null),
              SizedBox(width: 38, child: Text('$v', textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900))),
              _step(Icons.add_rounded, v < 15 ? () => set(v + 1) : null),
            ]),
          ]),
        );

    return SectionCard(
      title: 'Predict the score',
      trailing: Text('${s.predictionPoints} pts', style: TextStyle(fontWeight: FontWeight.w800, color: C.accent, fontSize: 13)),
      child: Column(children: [
        if (editing && !locked) ...[
          Row(children: [
            side(g.home, h, (v) => setState(() => _h = v)),
            side(g.away, a, (v) => setState(() => _a = v)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                s.predict(g, h, a);
                setState(() => _editing = false);
              },
              style: FilledButton.styleFrom(backgroundColor: C.lime, foregroundColor: C.onLime, shape: const StadiumBorder()),
              child: Text(p == null ? 'Lock in my prediction' : 'Save', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 8),
          Text('Exact score 3 pts · right result 1 pt', style: TextStyle(fontSize: 12, color: C.muted)),
        ] else if (p != null) ...[
          Row(children: [
            _bigScore('${p.h} - ${p.a}'),
            const SizedBox(width: 14),
            Expanded(
              child: Text(locked ? 'Locked. Points arrive at full-time.' : 'Saved. You can change it until kick-off.',
                  style: TextStyle(color: C.muted2, fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            if (!locked) TextButton(onPressed: () => setState(() => _editing = true), child: const Text('Edit')),
          ]),
          if (!p.doubled) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _videoOffered(s) ? Ads.watchForReward(() => s.doublePrediction(g.id)) : s.doublePrediction(g.id),
                icon: Icon(_videoOffered(s) ? Icons.smart_display_rounded : Icons.bolt_rounded, color: C.accent),
                label: Text(_videoOffered(s) ? 'Watch a video: double points' : 'Double points', style: TextStyle(color: C.text, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(side: BorderSide(color: C.border), shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(vertical: 12)),
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Row(children: [Icon(Icons.bolt_rounded, color: C.accent, size: 18), const SizedBox(width: 6), Text('Double points active', style: TextStyle(color: C.accent, fontWeight: FontWeight.w700))]),
          ],
        ],
      ]),
    );
  }

  Widget _step(IconData icon, VoidCallback? onTap) => Material(
        color: C.card2,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(7), child: Icon(icon, size: 18, color: onTap == null ? C.muted : C.text)),
        ),
      );
}

Widget _bigScore(String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
      child: Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
    );

Widget _pointsPill(int pts, bool doubled) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: pts > 0 ? C.lime : C.card2, borderRadius: BorderRadius.circular(20)),
      child: Text('+$pts${doubled ? ' ×2' : ''}', style: TextStyle(fontWeight: FontWeight.w900, color: pts > 0 ? C.onLime : C.muted2)),
    );

/// Points, rank and streak at the top of the Matches list.
class PredictionsBanner extends StatelessWidget {
  const PredictionsBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final open = s.scores.games.where(s.canPredict).where((g) => s.predictionFor(g.id) == null).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openPredictions(context),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: C.line)),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.sports_score_rounded, color: C.onLime, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(open > 0 ? 'Predict $open match${open == 1 ? '' : 'es'} today' : 'Score predictions',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                  const SizedBox(height: 2),
                  Text('${s.predictionPoints} pts · ${rankFor(s.predictionPoints)}',
                      style: TextStyle(fontSize: 12.5, color: C.muted2, fontWeight: FontWeight.w600)),
                ]),
              ),
              if (s.streak > 1) _StreakChip(days: s.streak),
              Icon(Icons.chevron_right_rounded, color: C.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.days});
  final int days;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFFF8A1F).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.local_fire_department_rounded, size: 15, color: Color(0xFFFF8A1F)),
          const SizedBox(width: 3),
          Text('$days', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFF8A1F), fontSize: 12.5)),
        ]),
      );
}

/// All predictions: points, rank, streak, matches to predict and past results.
class PredictionsScreen extends StatelessWidget {
  const PredictionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pts = s.predictionPoints;
    final next = nextRankAt(pts);
    final all = s.predictions;
    final pending = all.where((p) => !p.settled).toList();
    final done = all.where((p) => p.settled).toList();
    final toPredict = s.scores.games.where(s.canPredict).where((g) => s.predictionFor(g.id) == null).take(12).toList();

    Widget stat(String v, String label) => Expanded(
          child: Column(children: [
            Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            Text(label, style: TextStyle(fontSize: 11.5, color: C.muted, fontWeight: FontWeight.w600)),
          ]),
        );
    Widget row(Prediction p) => ListTile(
          dense: true,
          leading: TeamBadge(name: p.home, size: 26),
          title: Text('${p.home} v ${p.away}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            p.settled ? 'You: ${p.h}-${p.a} · Final: ${p.finalH}-${p.finalA}' : 'You: ${p.h}-${p.a}${p.kickoff == null ? '' : ' · ${dayLabel(p.kickoff!)}, ${hhmm(p.kickoff!)}'}',
            style: TextStyle(color: C.muted, fontSize: 12),
          ),
          trailing: p.settled ? _pointsPill(p.points, p.doubled) : Icon(p.doubled ? Icons.bolt_rounded : Icons.schedule_rounded, color: p.doubled ? C.accent : C.muted),
          onTap: () => openGameById(context, p.id),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Predictions'), backgroundColor: C.bg, surfaceTintColor: Colors.transparent),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(colors: [C.heroA, C.heroB], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Column(children: [
            Text(rankFor(pts).toUpperCase(), style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.w900, color: C.accent, fontSize: 12)),
            const SizedBox(height: 4),
            Text('$pts', style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w900, height: 1.1)),
            Text('points', style: TextStyle(color: C.muted2, fontWeight: FontWeight.w600)),
            if (next != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: pts / next, minHeight: 6, color: C.lime, backgroundColor: C.bar),
              ),
              const SizedBox(height: 6),
              Text('${next - pts} pts to ${rankFor(next)}', style: TextStyle(fontSize: 12, color: C.muted2)),
            ],
            const SizedBox(height: 14),
            Row(children: [
              stat('${s.streak}', 'day streak'),
              stat('${s.bestStreak}', 'best streak'),
              stat('${s.exactHits}', 'exact scores'),
            ]),
          ]),
        ),
        if (toPredict.isNotEmpty)
          SectionCard(
            title: 'Predict now',
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Column(children: [
              for (final g in toPredict)
                ListTile(
                  dense: true,
                  leading: TeamBadge(name: g.home, size: 26),
                  title: Text('${g.home} v ${g.away}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(g.kickoff == null ? g.league : '${dayLabel(g.kickoff!)}, ${hhmm(g.kickoff!)}', style: TextStyle(color: C.muted, fontSize: 12)),
                  trailing: Icon(Icons.chevron_right_rounded, color: C.accent),
                  onTap: () => openGame(context, g),
                ),
            ]),
          ),
        if (pending.isNotEmpty)
          SectionCard(title: 'Waiting for full-time', padding: const EdgeInsets.fromLTRB(4, 10, 4, 6), child: Column(children: [for (final p in pending) row(p)])),
        const BannerSlot(),
        if (done.isNotEmpty)
          SectionCard(title: 'Results', padding: const EdgeInsets.fromLTRB(4, 10, 4, 6), child: Column(children: [for (final p in done.take(50)) row(p)])),
        if (all.isEmpty && toPredict.isEmpty)
          const MessageView(
            icon: Icons.sports_score_rounded,
            title: 'No predictions yet',
            body: 'Open any upcoming match and predict the score. Exact score 3 points, right result 1 point.',
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
          child: Text('Just for fun: points have no cash value and are kept on this phone.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.muted)),
        ),
      ]),
    );
  }
}
