import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Thème : règle 60-30-10.
///  60 % fond neutre, 30 % cartes (nuance du fond), 10 % accent unique.
/// Typographie : titre 28, corps 17, légende 13. Cibles tactiles ≥ 44 px.
class AppTheme {
  static const accentLight = Color(0xFF2F5BEA);
  static const accentDark = Color(0xFF7B96FF);
  static const success = Color(0xFF1F9D55);
  static const danger = Color(0xFFD64545);

  static ThemeData light() => _build(
        brightness: Brightness.light,
        bg: const Color(0xFFF5F6F8),
        card: Colors.white,
        cardAlt: const Color(0xFFECEEF2),
        accent: accentLight,
        text: const Color(0xFF14171C),
        muted: const Color(0xFF5B6270),
        line: const Color(0xFFDDE1E7),
      );

  static ThemeData dark() => _build(
        brightness: Brightness.dark,
        bg: const Color(0xFF0E1116),
        card: const Color(0xFF171B22),
        cardAlt: const Color(0xFF20252E),
        accent: accentDark,
        text: const Color(0xFFF1F3F6),
        muted: const Color(0xFFA3AAB7),
        line: const Color(0xFF2A303A),
      );

  static ThemeData oled() => _build(
        brightness: Brightness.dark,
        bg: Colors.black,
        card: const Color(0xFF0C0E12),
        cardAlt: const Color(0xFF15181E),
        accent: accentDark,
        text: const Color(0xFFF1F3F6),
        muted: const Color(0xFFA3AAB7),
        line: const Color(0xFF22262E),
      );

  static ThemeData _build({
    required Brightness brightness,
    required Color bg,
    required Color card,
    required Color cardAlt,
    required Color accent,
    required Color text,
    required Color muted,
    required Color line,
  }) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: dark ? const Color(0xFF0B1230) : Colors.white,
      primaryContainer: accent.withValues(alpha: dark ? 0.22 : 0.12),
      onPrimaryContainer: dark ? const Color(0xFFDCE3FF) : const Color(0xFF14306F),
      secondary: muted,
      onSecondary: bg,
      surface: card,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: bg,
      surfaceContainerLow: bg,
      surfaceContainer: card,
      surfaceContainerHigh: cardAlt,
      surfaceContainerHighest: cardAlt,
      outline: line,
      outlineVariant: line,
      error: danger,
      onError: Colors.white,
    );
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final tt = base.textTheme.apply(bodyColor: text, displayColor: text);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      dividerColor: line,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      textTheme: tt.copyWith(
        headlineSmall: tt.headlineSmall?.copyWith(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.4),
        titleLarge: tt.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        titleMedium: tt.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
        bodyLarge: tt.bodyLarge?.copyWith(fontSize: 17, height: 1.35),
        bodyMedium: tt.bodyMedium?.copyWith(fontSize: 15, height: 1.35),
        labelSmall: tt.labelSmall?.copyWith(fontSize: 13, color: muted, letterSpacing: 0.1),
        bodySmall: tt.bodySmall?.copyWith(fontSize: 13, color: muted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: text, letterSpacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: line.withValues(alpha: dark ? 0.6 : 0.8)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: accent, width: 1.6)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: danger)),
        labelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: muted.withValues(alpha: 0.8)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(44, 44),
          selectedBackgroundColor: accent.withValues(alpha: dark ? 0.25 : 0.14),
          selectedForegroundColor: dark ? Colors.white : const Color(0xFF14306F),
          side: BorderSide(color: line),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: card,
        side: BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: TextStyle(color: text, fontSize: 14),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: accent.withValues(alpha: dark ? 0.25 : 0.14),
        surfaceTintColor: Colors.transparent,
        height: 64,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: card,
        indicatorColor: accent.withValues(alpha: dark ? 0.25 : 0.14),
      ),
      listTileTheme: ListTileThemeData(iconColor: muted, minVerticalPadding: 10),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        thumbColor: accent,
        inactiveTrackColor: line,
        trackHeight: 3,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      }),
    );
  }
}
