/// On-device creative assistant used until a live AI model is connected.
/// Replies always include a "Prompt:" line that can be sent to a studio.
class CreativeAssistant {
  static String reply(String input) {
    final text = input.toLowerCase();
    final subject = _subject(input);

    if (text.contains('video') || text.contains('clip') || text.contains('animate') || text.contains('reel')) {
      return 'Here is a cinematic video concept for "$subject":\n\n'
          '1. Opening - slow push-in from darkness, warm rim light reveals the subject.\n'
          '2. Middle - camera orbits as particles and fabric drift in slow motion.\n'
          '3. Ending - pull back into a wide shot with an amber glow.\n\n'
          'Prompt: $subject, cinematic slow orbit camera, volumetric amber light, drifting particles, 35mm film grain, 4K';
    }

    if (text.contains('image') || text.contains('photo') || text.contains('picture') ||
        text.contains('poster') || text.contains('logo') || text.contains('portrait')) {
      return 'Great idea. For a striking still image of "$subject" try:\n\n'
          '- Lighting: dramatic rim light on a deep black background\n'
          '- Palette: amber, ivory and burnt orange\n'
          '- Lens: 85mm, shallow depth of field\n\n'
          'Prompt: $subject, editorial photography, dramatic rim light, amber and ivory palette, ultra detailed, 85mm';
    }

    if (text.contains('idea') || text.contains('inspire') || text.contains('suggest')) {
      return 'Three ideas to get you started:\n\n'
          '- A flower made of living fire blooming in slow motion\n'
          '- An astronaut walking toward a giant amber eclipse\n'
          '- Silk ribbons turning into golden sand\n\n'
          'Prompt: a luminous flower made of living fire blooming in slow motion, pitch black background, cinematic macro';
    }

    if (text.startsWith('hi') || text.startsWith('hello') || text.startsWith('hey')) {
      return 'Hi! I am your Creator Ai assistant. Tell me what you want to make - '
          'a video, an image, or just an idea - and I will write the perfect prompt.\n\n'
          'Prompt: a cinematic amber sunrise over a futuristic city, volumetric light, ultra detailed';
    }

    return 'Here is a polished prompt based on your idea. Tap "Make video" or "Make image" to use it.\n\n'
        'Prompt: $subject, cinematic composition, dramatic lighting, rich amber tones, highly detailed';
  }

  static String _subject(String input) {
    var s = input.trim();
    const fillers = [
      'make me ', 'make a ', 'create a ', 'create ', 'generate a ', 'generate ', 'i want ', 'can you ',
      'please ', 'write a prompt for ', 'a video of ', 'an image of ', 'a picture of ', 'video of ', 'image of ',
    ];
    var changed = true;
    while (changed) {
      changed = false;
      for (final f in fillers) {
        if (s.toLowerCase().startsWith(f)) {
          s = s.substring(f.length);
          changed = true;
        }
      }
    }
    s = s.replaceAll(RegExp(r'[?.!]+$'), '');
    if (s.length > 120) s = s.substring(0, 120);
    return s.isEmpty ? 'a cinematic scene' : s;
  }
}
