import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

enum ThemeChoice { system, dark, light }

class _Palette {
  const _Palette({
    required this.bg,
    required this.card,
    required this.card2,
    required this.line,
    required this.border,
    required this.lime,
    required this.onLime,
    required this.accentText,
    required this.text,
    required this.muted,
    required this.muted2,
    required this.dim,
    required this.amber,
    required this.bar,
    required this.selected,
    required this.heroA,
    required this.heroB,
    required this.liveCard,
    required this.adBg,
    required this.navIdle,
    required this.shadow,
  });
  final Color bg, card, card2, line, border, lime, onLime, accentText, text, muted, muted2, dim, amber, bar;
  final Color selected, heroA, heroB, liveCard, adBg, navIdle, shadow;
}

const _dark = _Palette(
  bg: Color(0xFF0A0E13),
  card: Color(0xFF121820),
  card2: Color(0xFF151B23),
  line: Color(0xFF1C2530),
  border: Color(0xFF243040),
  lime: Color(0xFFC6FF3D),
  onLime: Color(0xFF0A0E13),
  accentText: Color(0xFFC6FF3D),
  text: Color(0xFFE9EEF3),
  muted: Color(0xFF7D8A99),
  muted2: Color(0xFF9AA6B4),
  dim: Color(0xFF5D6876),
  amber: Color(0xFFFFB020),
  bar: Color(0xFF3A4655),
  selected: Color(0xFF1C2530),
  heroA: Color(0xFF1F3D17),
  heroB: Color(0xFF0F1A12),
  liveCard: Color(0xFF16202A),
  adBg: Color(0xFF0F141A),
  navIdle: Color(0xFFAAB5C2),
  shadow: Color(0xAA000000),
);

/// "Floodlight Day": white surfaces, the same lime as a fill, a deeper green for text.
const _light = _Palette(
  bg: Color(0xFFF3F5F7),
  card: Color(0xFFFFFFFF),
  card2: Color(0xFFEDF0F3),
  line: Color(0xFFE2E6EB),
  border: Color(0xFFD3DAE1),
  lime: Color(0xFFB4F02A),
  onLime: Color(0xFF0A0E13),
  accentText: Color(0xFF3A7D00),
  text: Color(0xFF0F151C),
  muted: Color(0xFF66727F),
  muted2: Color(0xFF4A5663),
  dim: Color(0xFFA0AAB4),
  amber: Color(0xFFB86E00),
  bar: Color(0xFFC9D1D9),
  selected: Color(0xFFEAF7D3),
  heroA: Color(0xFFDDF5B5),
  heroB: Color(0xFFF1F9E4),
  liveCard: Color(0xFFF4FBE8),
  adBg: Color(0xFFF7F9FA),
  navIdle: Color(0xFF47535F),
  shadow: Color(0x22000000),
);

/// App colours. "Floodlight" dark by default, or the white theme.
/// Read during build; the app tree is rebuilt when the theme changes.
class C {
  static bool light = false;
  static _Palette get _p => light ? _light : _dark;
  static Color get bg => _p.bg;
  static Color get card => _p.card;
  static Color get card2 => _p.card2;
  static Color get line => _p.line;
  static Color get border => _p.border;

  /// Accent fill (buttons, selected chips, live pills).
  static Color get lime => _p.lime;

  /// Text and icons drawn on top of [lime].
  static Color get onLime => _p.onLime;

  /// Accent used for text and small icons on normal surfaces.
  static Color get accent => _p.accentText;
  static Color get text => _p.text;
  static Color get muted => _p.muted;
  static Color get muted2 => _p.muted2;
  static Color get dim => _p.dim;
  static const live = Color(0xFFFF3B30);
  static Color get amber => _p.amber;
  static Color get bar => _p.bar;
  static Color get selected => _p.selected;
  static Color get heroA => _p.heroA;
  static Color get heroB => _p.heroB;
  static Color get liveCard => _p.liveCard;
  static Color get adBg => _p.adBg;
  static Color get navIdle => _p.navIdle;
  static Color get shadow => _p.shadow;
}

ThemeData buildTheme() {
  final light = C.light;
  final base = ThemeData(
    brightness: light ? Brightness.light : Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: (light ? const ColorScheme.light() : const ColorScheme.dark()).copyWith(
      primary: light ? C.accent : C.lime,
      onPrimary: light ? Colors.white : C.onLime,
      secondary: C.lime,
      surface: C.card,
      onSurface: C.text,
      error: C.live,
    ),
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      systemOverlayStyle: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
    ),
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: C.text, displayColor: C.text),
    dividerColor: C.line,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: light ? C.text : C.card2,
      contentTextStyle: TextStyle(color: light ? C.bg : C.text),
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.onLime : C.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : C.line),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: C.accent),
  );
}
