import 'package:creator_ai/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assistant replies include a usable prompt', () {
    const reply = 'Nice idea!\nPrompt: a fire flower blooming, cinematic';
    final message = ChatMessage(fromUser: false, text: reply, time: DateTime.now());
    expect(message.suggestedPrompt, isNotNull);
    expect(message.suggestedPrompt, contains('fire flower'));
  });

  test('creations survive a save/load round trip', () {
    final c = Creation(
      id: 'x',
      type: MediaType.video,
      prompt: 'p',
      style: 's',
      asset: 'a',
      aspect: '16:9',
      createdAt: DateTime(2026),
    );
    final back = Creation.fromJson(c.toJson());
    expect(back.type, MediaType.video);
    expect(back.aspect, '16:9');
  });
}
