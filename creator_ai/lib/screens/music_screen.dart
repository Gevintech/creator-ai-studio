import 'package:flutter/material.dart';

import '../data/models.dart';
import '../services/api.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/audio_tile.dart';
import '../widgets/common.dart';
import 'generate_image_screen.dart' show StudioHeader;
import 'paywall_screen.dart';

/// Credits per track (keep in sync with the server's MUSIC_COST).
const musicCost = 10;

const _genres = [
  'Pop',
  'Lo-fi',
  'Hip-hop',
  'Rock',
  'EDM',
  'Cinematic',
  'Bollywood',
  'Acoustic',
  'Jazz',
  'R&B',
  'Kids'
];
const _moods = ['Happy', 'Chill', 'Romantic', 'Sad', 'Epic', 'Energetic'];

/// Music studio: songs with AI vocals and lyrics, or instrumentals.
class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const MusicScreen()));

  @override
  State<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends State<MusicScreen> {
  final _idea = TextEditingController();
  final _lyrics = TextEditingController();
  bool _song = true;
  String _genre = 'Pop';
  String _mood = 'Happy';
  bool _writing = false;
  bool _generating = false;
  String? _newestId;

  @override
  void dispose() {
    _idea.dispose();
    _lyrics.dispose();
    super.dispose();
  }

  String get _stylePrompt {
    final idea = _idea.text.trim();
    final base =
        '$_genre, $_mood mood${_song ? ', catchy vocals' : ', instrumental'}';
    final full =
        idea.isEmpty ? '$base, a song about everyday joy' : '$base, $idea';
    return full.length > 300 ? full.substring(0, 300) : full;
  }

  Future<void> _writeLyrics() async {
    FocusScope.of(context).unfocus();
    setState(() => _writing = true);
    try {
      final idea = _idea.text.trim().isEmpty
          ? 'a happy $_genre song'
          : _idea.text.trim();
      final lyrics = await AppScope.read(context)
          .writeLyrics('$_genre, $_mood song about: $idea');
      if (mounted) _lyrics.text = lyrics;
    } on ApiError catch (e) {
      if (mounted) showToast(context, e.message);
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    if (state.credits < musicCost) {
      PaywallScreen.open(context,
          reason:
              'A track needs $musicCost credits. You have ${state.credits}.');
      return;
    }
    if (_song && _lyrics.text.trim().length < 10) {
      // Lyrics are needed for vocals: write them automatically.
      await _writeLyrics();
      if (!mounted || _lyrics.text.trim().length < 10) return;
    }
    setState(() => _generating = true);
    final err = await state.create(
      kind: 'music',
      prompt: _stylePrompt,
      options: {
        'mode': _song ? 'song' : 'instrumental',
        if (_song) 'lyrics': _lyrics.text.trim()
      },
      style: _song ? 'Song · $_genre' : 'Instrumental · $_genre',
      aspect: _mood,
    );
    if (!mounted) return;
    setState(() {
      _generating = false;
      if (err == null && state.lastResults.isNotEmpty)
        _newestId = state.lastResults.first.id;
    });
    if (err == 'insufficient_credits') {
      PaywallScreen.open(context, reason: 'You need more credits for music.');
    } else if (err != null) {
      showToast(context, err);
    } else {
      showToast(context, 'Your track is ready · ${state.credits} credits left');
    }
  }

  Widget _chips(List<String> items, String value, ValueChanged<String> onTap) =>
      SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => PillChip(
              label: items[i],
              selected: items[i] == value,
              onTap: () => onTap(items[i])),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final tracks = state.creations
        .where((c) =>
            c.type == MediaType.audio &&
            c.style.startsWith(RegExp('Song|Instrumental')))
        .toList();
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
            children: [
              StudioHeader(
                  title: 'Create music',
                  icon: Icons.music_note_rounded,
                  credits: state.credits,
                  onBack: () => Navigator.of(context).pop()),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                    child: PillChip(
                        label: '🎤 Song',
                        selected: _song,
                        onTap: () => setState(() => _song = true))),
                const SizedBox(width: 8),
                Expanded(
                    child: PillChip(
                        label: '🎹 Instrumental',
                        selected: !_song,
                        onTap: () => setState(() => _song = false))),
              ]),
              const SizedBox(height: 16),
              const Text('Genre',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _chips(_genres, _genre, (v) => setState(() => _genre = v)),
              const SizedBox(height: 12),
              const Text('Mood', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _chips(_moods, _mood, (v) => setState(() => _mood = v)),
              const SizedBox(height: 14),
              GlassPanel(
                radius: 20,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: TextField(
                  controller: _idea,
                  maxLength: 200,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    counterText: '',
                    hintText:
                        'What is it about? e.g. a birthday song for my sister Riya',
                    hintStyle: TextStyle(color: AppColors.muted),
                  ),
                ),
              ),
              if (_song) ...[
                const SizedBox(height: 12),
                Row(children: [
                  const Expanded(
                      child: Text('Lyrics',
                          style: TextStyle(fontWeight: FontWeight.w800))),
                  Flexible(
                    child: TextButton.icon(
                      onPressed: _writing || _generating ? null : _writeLyrics,
                      icon: _writing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppColors.amber))
                          : const Icon(Icons.auto_fix_high_rounded,
                              size: 18, color: AppColors.amberLight),
                      label: Text(_writing ? 'Writing…' : 'AI write · free',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.amberLight)),
                    ),
                  ),
                ]),
                GlassPanel(
                  radius: 20,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: TextField(
                    controller: _lyrics,
                    maxLength: 3000,
                    minLines: 4,
                    maxLines: 9,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      counterText: '',
                      hintText:
                          '[Verse]\nYour words here...\n[Chorus]\n...\n\nLeave empty and AI writes them for you.',
                      hintStyle: TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              AmberButton(
                label: _generating
                    ? 'Composing… (about 1 min)'
                    : 'Create ${_song ? 'song' : 'track'} · $musicCost credits',
                icon: Icons.music_note_rounded,
                onTap: _generating || _writing ? null : _create,
              ),
              const SizedBox(height: 22),
              if (tracks.isNotEmpty) ...[
                const Text('Your music',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                for (final t in tracks) ...[
                  AudioCreationTile(
                      key: ValueKey(t.id),
                      creation: t,
                      autoplay: t.id == _newestId),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
