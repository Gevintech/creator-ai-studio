import 'package:flutter/material.dart';

import '../data/models.dart';
import '../services/photo.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/audio_tile.dart';
import '../widgets/common.dart';
import '../widgets/media_card.dart';
import 'generate_image_screen.dart' show StudioHeader;
import 'paywall_screen.dart';

/// Credits (keep in sync with the server's VOICE_COST / TALKING_COST).
const voiceCost = 5;
const talkingShortCost = 60;
const talkingLongCost = 120;
const talkingShortChars = 150;

/// Server voice id -> friendly name.
const voices = {
  'Friendly_Person': 'Friendly',
  'Wise_Woman': 'Warm woman',
  'Calm_Woman': 'Calm woman',
  'Lively_Girl': 'Lively girl',
  'Deep_Voice_Man': 'Deep man',
  'Casual_Guy': 'Casual guy',
};

/// Voice-over (text to speech), and talking photos (a photo that says your text).
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key, this.photo});
  final PickedPhoto? photo;

  static Future<void> open(BuildContext context, {PickedPhoto? photo}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => VoiceScreen(photo: photo)));

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final _text = TextEditingController();
  String _voice = 'Friendly_Person';
  PickedPhoto? _photo;
  bool _generating = false;
  String? _newestId;

  @override
  void initState() {
    super.initState();
    _photo = widget.photo;
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _talking => _photo != null;
  int get _maxChars => _talking ? 300 : 500;
  int get _cost => !_talking ? voiceCost : (_text.text.trim().length <= talkingShortChars ? talkingShortCost : talkingLongCost);

  Future<void> _pickPhoto() async {
    try {
      final p = await PhotoService.pick();
      if (p != null && mounted) setState(() => _photo = p);
    } on PhotoError catch (e) {
      if (mounted) showToast(context, e.message);
    } catch (_) {
      if (mounted) showToast(context, 'Could not open your photos.');
    }
  }

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    final text = _text.text.trim();
    if (text.length < 2) {
      showToast(context, 'Type what the voice should say');
      return;
    }
    if (text.length > _maxChars) {
      showToast(context, 'Please keep it under $_maxChars characters');
      return;
    }
    if (state.credits < _cost) {
      PaywallScreen.open(context, reason: 'This needs $_cost credits. You have ${state.credits}.');
      return;
    }
    setState(() => _generating = true);
    final err = await state.create(
      kind: _talking ? 'talking' : 'voice',
      prompt: text,
      options: {'voice': _voice},
      style: _talking ? 'Talking photo · ${voices[_voice]}' : 'Voice-over · ${voices[_voice]}',
      aspect: _talking ? 'Photo' : 'Audio',
      photo: _photo,
    );
    if (!mounted) return;
    setState(() {
      _generating = false;
      if (err == null && state.lastResults.isNotEmpty) _newestId = state.lastResults.first.id;
    });
    if (err == 'insufficient_credits') {
      PaywallScreen.open(context, reason: 'You need more credits for this.');
    } else if (err != null) {
      showToast(context, err);
    } else if (_talking && state.lastResults.isNotEmpty) {
      openDetail(context, state.lastResults.first.toRef());
    } else {
      showToast(context, 'Voice-over ready · ${state.credits} credits left');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final results = state.creations.where((c) => c.style.startsWith(RegExp('Voice-over|Talking photo'))).toList();
    final len = _text.text.trim().length;
    return Scaffold(
      body: AppBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
            children: [
              StudioHeader(title: 'Voice & talking photo', icon: Icons.record_voice_over_rounded, credits: state.credits, onBack: () => Navigator.of(context).pop()),
              const SizedBox(height: 14),
              GlassPanel(
                radius: 20,
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  if (_photo != null)
                    ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(_photo!.bytes, width: 56, height: 56, fit: BoxFit.cover))
                  else
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: AppColors.glass, border: Border.all(color: AppColors.stroke)),
                      child: const Icon(Icons.face_rounded, color: AppColors.amberLight),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_talking ? 'Talking photo' : 'Voice-over only', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        _talking ? 'The face in your photo will say your text.' : 'Add a face photo to make it talk.',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ]),
                  ),
                  if (_photo != null)
                    CircleIconButton(icon: Icons.close_rounded, size: 34, tooltip: 'Remove photo', onTap: () => setState(() => _photo = null))
                  else
                    CircleIconButton(icon: Icons.add_photo_alternate_outlined, size: 40, tooltip: 'Add a face photo', onTap: _pickPhoto),
                ]),
              ),
              const SizedBox(height: 14),
              const Text('Voice', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final v in voices.entries) PillChip(label: v.value, selected: v.key == _voice, onTap: () => setState(() => _voice = v.key)),
              ]),
              const SizedBox(height: 14),
              GlassPanel(
                radius: 20,
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  TextField(
                    controller: _text,
                    minLines: 3,
                    maxLines: 7,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Type what to say… any language works.',
                      hintStyle: TextStyle(color: AppColors.muted),
                    ),
                  ),
                  Text('$len / $_maxChars', style: TextStyle(color: len > _maxChars ? AppColors.error : AppColors.muted, fontSize: 11)),
                ]),
              ),
              if (_talking) ...[
                const SizedBox(height: 8),
                Text(
                  'Up to $talkingShortChars characters: $talkingShortCost credits · up to 300: $talkingLongCost credits',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              AmberButton(
                label: _generating
                    ? (_talking ? 'Animating… (2–5 min)' : 'Recording…')
                    : '${_talking ? 'Make it talk' : 'Create voice-over'} · $_cost credits',
                icon: _talking ? Icons.face_retouching_natural_rounded : Icons.graphic_eq_rounded,
                onTap: _generating ? null : _create,
              ),
              const SizedBox(height: 22),
              if (results.isNotEmpty) ...[
                const Text('Your voice creations', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                for (final r in results) ...[
                  if (r.type == MediaType.audio)
                    AudioCreationTile(key: ValueKey(r.id), creation: r, autoplay: r.id == _newestId)
                  else
                    GestureDetector(
                      onTap: () => openDetail(context, r.toRef()),
                      child: GlassPanel(
                        radius: 20,
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          const Icon(Icons.play_circle_fill_rounded, color: AppColors.amberLight, size: 30),
                          const SizedBox(width: 10),
                          Expanded(child: Text(r.prompt, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                        ]),
                      ),
                    ),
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
