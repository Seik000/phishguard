import 'package:material_ui/material_ui.dart';

import '../models/case_file.dart';

/// One dark palette, one accent, three verdict colours. Keeping it here means
/// every screen speaks the same visual language.
class AppTheme {
  const AppTheme._();

  static const Color ink = Color(0xFF0B1220);
  static const Color panel = Color(0xFF151E2E);
  static const Color line = Color(0xFF25324A);
  static const Color accent = Color(0xFF2DD4BF);
  static const Color danger = Color(0xFFF05252);
  static const Color warn = Color(0xFFF5A524);
  static const Color safe = Color(0xFF34D399);
  static const Color muted = Color(0xFF94A3B8);

  static Color verdictColor(Verdict verdict) {
    switch (verdict) {
      case Verdict.malicious:
        return danger;
      case Verdict.suspicious:
        return warn;
      case Verdict.benign:
        return safe;
      case Verdict.unknown:
        return muted;
    }
  }

  static ThemeData dark() {
    const ColorScheme scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: ink,
      secondary: accent,
      surface: panel,
      onSurface: Color(0xFFE7EDF7),
      error: danger,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: ink,
      canvasColor: ink,
      dividerColor: line,
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: Color(0xFFE7EDF7),
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: const CardThemeData(
        color: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: accent, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: danger),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(52),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: panel,
        contentTextStyle: TextStyle(color: Color(0xFFE7EDF7)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
