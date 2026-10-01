import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Amber audio waveform. Animates while [active] is true.
class Waveform extends StatefulWidget {
  const Waveform({super.key, required this.active, this.height = 56});

  final bool active;
  final double height;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant Waveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _WavePainter(phase: _controller.value, active: widget.active),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.phase, required this.active});

  final double phase;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    const barWidth = 2.6;
    const gap = 2.2;
    final count = (size.width / (barWidth + gap)).floor();
    final mid = size.height / 2;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = barWidth;

    for (var i = 0; i < count; i++) {
      final t = i / count;
      final envelope = math.sin(t * math.pi) * 0.75 + 0.25;
      final wobble = active ? math.sin((t * 18) + phase * math.pi * 2) * 0.35 + 0.65 : 0.55;
      final noise = (math.sin(i * 12.9898) * 43758.5453).abs() % 1;
      final h = (size.height * 0.85) * envelope * wobble * (0.35 + noise * 0.65);
      final x = i * (barWidth + gap) + barWidth / 2;
      paint.color = Color.lerp(AppColors.burnt, AppColors.amberLight, envelope)!
          .withValues(alpha: active ? 1 : 0.7);
      canvas.drawLine(Offset(x, mid - h / 2), Offset(x, mid + h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.phase != phase || old.active != active;
}
