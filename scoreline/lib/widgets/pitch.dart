import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

Color? _hex(String? h) {
  if (h == null) return null;
  final v = int.tryParse(h.replaceAll('#', ''), radix: 16);
  if (v == null || h.replaceAll('#', '').length != 6) return null;
  return Color(0xFF000000 | v);
}

/// Both starting elevens on one pitch (home at the bottom), then substitutes.
class LineupsView extends StatelessWidget {
  const LineupsView({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final m = detail.match;
    final home = detail.lineups.firstWhere((l) => l.teamId == m.home.id, orElse: () => detail.lineups[0]);
    final away = detail.lineups.firstWhere((l) => l != home, orElse: () => detail.lineups[1]);
    final hasGrid = home.startXI.every((p) => p.grid != null) && away.startXI.every((p) => p.grid != null);
    return Column(children: [
      if (hasGrid)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: AspectRatio(
            aspectRatio: 0.68,
            child: LayoutBuilder(builder: (_, box) {
              final w = box.maxWidth, h = box.maxHeight;
              return Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF173A1F), Color(0xFF12301A), Color(0xFF173A1F)],
                  ),
                ),
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(child: CustomPaint(painter: _PitchLines())),
                  ..._players(away, false, w, h, _hex(away.color) ?? const Color(0xFF1E88E5), _hex(away.numberColor)),
                  ..._players(home, true, w, h, _hex(home.color) ?? C.lime, _hex(home.numberColor)),
                ]),
              );
            }),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Row(children: [
          Expanded(child: Text(home.formation, style: const TextStyle(fontWeight: FontWeight.w700, color: C.muted2))),
          const Text('Formation', style: TextStyle(color: C.muted, fontSize: 12)),
          Expanded(
              child: Text(away.formation, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, color: C.muted2))),
        ]),
      ),
      if (!hasGrid) _listSection('Starting XI', home.startXI, away.startXI),
      _listSection('Substitutes', home.substitutes, away.substitutes),
      if (home.coach != null || away.coach != null)
        _listSection('Coach', [Player(name: home.coach ?? '-')], [Player(name: away.coach ?? '-')]),
    ]);
  }

  List<Widget> _players(Lineup l, bool home, double w, double h, Color shirt, Color? numberColor) {
    final rows = <int, List<(int, Player)>>{};
    for (final p in l.startXI) {
      final parts = (p.grid ?? '1:1').split(':');
      final r = int.tryParse(parts[0]) ?? 1;
      final c = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1;
      rows.putIfAbsent(r, () => []).add((c, p));
    }
    final maxRow = rows.keys.fold<int>(1, (a, b) => b > a ? b : a);
    final textOn = numberColor ?? (shirt.computeLuminance() > 0.5 ? Colors.black : Colors.white);
    final out = <Widget>[];
    for (final entry in rows.entries) {
      final list = entry.value..sort((a, b) => a.$1.compareTo(b.$1));
      final t = maxRow == 1 ? 0.0 : (entry.key - 1) / (maxRow - 1);
      final y = home ? 0.93 - t * 0.38 : 0.07 + t * 0.38;
      for (var i = 0; i < list.length; i++) {
        var x = 0.08 + (i + 0.5) / list.length * 0.84;
        if (!home) x = 1 - x;
        final p = list[i].$2;
        out.add(Positioned(
          left: x * w - 36,
          top: y * h - 15,
          width: 72,
          child: Column(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: shirt, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
              child: Text('${p.number ?? ''}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: textOn)),
            ),
            const SizedBox(height: 2),
            Text(
              p.shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, shadows: [Shadow(blurRadius: 3)]),
            ),
          ]),
        ));
      }
    }
    return out;
  }

  Widget _listSection(String title, List<Player> home, List<Player> away) {
    if (home.isEmpty && away.isEmpty) return const SizedBox.shrink();
    Widget col(List<Player> list, bool right) => Column(
          crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            for (final p in list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  p.number == null ? p.name : (right ? '${p.name}  ${p.number}' : '${p.number}  ${p.name}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
          ],
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontWeight: FontWeight.w700, fontSize: 12)),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: col(home, false)),
          const SizedBox(width: 12),
          Expanded(child: col(away, true)),
        ]),
      ]),
    );
  }
}

class _PitchLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(16)).deflate(8);
    canvas.drawRRect(r, p);
    canvas.drawLine(Offset(8, s.height / 2), Offset(s.width - 8, s.height / 2), p);
    canvas.drawCircle(Offset(s.width / 2, s.height / 2), s.width * 0.14, p);
    final bw = s.width * 0.5, bh = s.height * 0.1;
    canvas.drawRect(Rect.fromLTWH((s.width - bw) / 2, 8, bw, bh), p);
    canvas.drawRect(Rect.fromLTWH((s.width - bw) / 2, s.height - 8 - bh, bw, bh), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
