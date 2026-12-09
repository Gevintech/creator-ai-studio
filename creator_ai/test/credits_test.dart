import 'package:creator_ai/data/models.dart';
import 'package:creator_ai/screens/generate_image_screen.dart';
import 'package:creator_ai/screens/music_screen.dart';
import 'package:creator_ai/screens/voice_screen.dart';
import 'package:creator_ai/services/purchase_service.dart';
import 'package:creator_ai/state/app_state.dart';
import 'package:creator_ai/widgets/tool_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('app prices match the server price list', () {
    // Server: IMAGE_COST { fast: 2, low: 4, medium: 10, high: 25 }
    expect(imageCosts, {'Fast': 2, 'Standard': 4, 'HD': 10, 'Ultra': 25});
    expect(musicCost, 10);
    expect(voiceCost, 5);
    expect([talkingShortCost, talkingLongCost, talkingShortChars], [60, 120, 150]);
    expect(toolCosts, {'upscale': 3, 'removebg': 2});
    expect(Products.plans[Products.weekly]!.credits, 150);
    expect(Products.plans[Products.yearly]!.credits, 200);
  });

  test('every job kind maps to the right media type', () {
    expect(AppState.mediaFor('image'), MediaType.image);
    expect(AppState.mediaFor('upscale'), MediaType.image);
    expect(AppState.mediaFor('removebg'), MediaType.image);
    expect(AppState.mediaFor('video'), MediaType.video);
    expect(AppState.mediaFor('talking'), MediaType.video);
    expect(AppState.mediaFor('music'), MediaType.audio);
    expect(AppState.mediaFor('voice'), MediaType.audio);
  });

  test('audio creations survive a save/load round trip', () {
    final c = Creation(id: 'a', type: MediaType.audio, prompt: 'p', style: 'Song · Pop', asset: 'x', aspect: 'Happy', createdAt: DateTime(2026));
    expect(Creation.fromJson(c.toJson()).type, MediaType.audio);
  });
}
