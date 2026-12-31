import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// "Floodlight": dark night-match look with a neon lime accent.
class C {
  static const bg = Color(0xFF0A0E13);
  static const card = Color(0xFF121820);
  static const card2 = Color(0xFF151B23);
  static const line = Color(0xFF1C2530);
  static const border = Color(0xFF243040);
  static const lime = Color(0xFFC6FF3D);
  static const text = Color(0xFFE9EEF3);
  static const muted = Color(0xFF7D8A99);
  static const muted2 = Color(0xFF9AA6B4);
  static const dim = Color(0xFF5D6876);
  static const live = Color(0xFFFF3B30);
  static const amber = Color(0xFFFFB020);
  static const bar = Color(0xFF3A4655);
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.lime,
      onPrimary: C.bg,
      secondary: C.lime,
      surface: C.card,
      onSurface: C.text,
      error: C.live,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: C.text, displayColor: C.text),
    dividerColor: C.line,
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.card2,
      contentTextStyle: TextStyle(color: C.text),
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.bg : C.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.lime : C.line),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.lime),
  );
}
