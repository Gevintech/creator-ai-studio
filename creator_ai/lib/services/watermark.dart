import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Adds a small "Made with Creator Ai" badge to an image (free users only).
/// Returns PNG bytes, or the original bytes if the image can't be decoded.
Future<Uint8List> addWatermark(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(image, Offset.zero, Paint());

    final fontSize = (w * 0.032).clamp(12.0, 48.0);
    final tp = TextPainter(
      text: TextSpan(
        text: '✦ Made with Creator Ai',
        style: TextStyle(color: const Color(0xF2FFFFFF), fontSize: fontSize, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pad = fontSize * 0.6;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w - tp.width - pad * 3, h - tp.height - pad * 3, tp.width + pad * 2, tp.height + pad),
      Radius.circular(fontSize),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0x8C000000));
    tp.paint(canvas, Offset(rect.left + pad, rect.top + pad / 2));

    final out = await recorder.endRecording().toImage(image.width, image.height);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    return data == null ? bytes : data.buffer.asUint8List();
  } catch (_) {
    return bytes;
  }
}
