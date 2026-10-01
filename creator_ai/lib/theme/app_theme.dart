import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Black + amber palette taken from the Creator Ai reference design.
class AppColors {
  static const background = Color(0xFF0A0806);
  static const surface = Color(0xFF16110D);
  static const surfaceHigh = Color(0xFF241A12);
  static const amber = Color(0xFFE08A2E);
  static const amberLight = Color(0xFFF5B25C);
  static const burnt = Color(0xFF8E3F0E);
  static const text = Color(0xFFF7EFE6);
  static const muted = Color(0xFFA3968A);
  static const stroke = Color(0x1FFFFFFF);
  static const glass = Color(0x14FFFFFF);

  static const amberGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF2A24A), Color(0xFFC8641C), Color(0xFF8E3F0E)],
  );

  static const navGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFB8561A), Color(0xFFE08A2E), Color(0xFFB8561A)],
  );

  static const backdropGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0A0806), Color(0xFF17100A), Color(0xFF2B1B0E)],
  );
}

class AppTheme {
  static ThemeData dark() {
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
    final textTheme = GoogleFonts.manropeTextTheme(base.textTheme).apply(
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.amber,
        onPrimary: Colors.white,
        secondary: AppColors.amberLight,
        surface: AppColors.surface,
        onSurface: AppColors.text,
      ),
      textTheme: textTheme,
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.amber,
        selectionColor: Color(0x55E08A2E),
        selectionHandleColor: AppColors.amber,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.amber : AppColors.surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      dividerColor: AppColors.stroke,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }
}
