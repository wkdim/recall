import 'dart:math' as math;

import 'package:flutter/material.dart';

const _ink = Color(0xFF17181C);
const _yellow = Color(0xFFFFD43B);

/// Semantic colors this app needs beyond what [ColorScheme] provides -
/// deck tile colors, the home card, the four rating colors, the study
/// calendar, and the "all caught up" success state. Centralizing these here
/// (instead of hardcoding hex values per-screen) is what makes dark mode
/// possible without a second, hand-maintained copy of every color.
class AppColors extends ThemeExtension<AppColors> {
  /// One flat color per deck. All of them carry [tileForeground] text.
  final List<Color> deckColors;
  final Color tileForeground;
  final Color tileForegroundMuted;

  /// The "what's due" card at the top of the home screen.
  final Color heroBackground;
  final Color heroForeground;
  final Color heroForegroundMuted;
  final Color heroTrack;

  /// The one bright color: the main action on the home card, and answers.
  final Color accent;
  final Color onAccent;
  final Color onAccentMuted;

  /// Rating text and icons; the button behind them is a light wash of the
  /// same color.
  final Color ratingAgain;
  final Color ratingHard;
  final Color ratingGood;
  final Color ratingEasy;

  final Color successBackground;
  final Color successForeground;

  /// Study calendar cells, from no reviews to many.
  final List<Color> calendar;

  const AppColors({
    required this.deckColors,
    required this.tileForeground,
    required this.tileForegroundMuted,
    required this.heroBackground,
    required this.heroForeground,
    required this.heroForegroundMuted,
    required this.heroTrack,
    required this.accent,
    required this.onAccent,
    required this.onAccentMuted,
    required this.ratingAgain,
    required this.ratingHard,
    required this.ratingGood,
    required this.ratingEasy,
    required this.successBackground,
    required this.successForeground,
    required this.calendar,
  });

  static const light = AppColors(
    deckColors: [
      Color(0xFFFFB59E),
      Color(0xFFA5E3C4),
      Color(0xFFD2C4FF),
      Color(0xFFFFC2DA),
      Color(0xFFD3E88C),
      Color(0xFFFFCF8F),
    ],
    tileForeground: _ink,
    tileForegroundMuted: Color(0xFF45464C),
    heroBackground: _ink,
    heroForeground: Colors.white,
    heroForegroundMuted: Color(0xFFB9BBC4),
    heroTrack: Color(0xFF3A3C44),
    accent: _yellow,
    onAccent: _ink,
    onAccentMuted: Color(0xFF574A17),
    ratingAgain: Color(0xFFB3261E),
    ratingHard: Color(0xFF8A4B00),
    ratingGood: Color(0xFF1B6B3A),
    ratingEasy: Color(0xFF5B3FC4),
    successBackground: Color(0xFFD5F3E1),
    successForeground: Color(0xFF1B6B3A),
    calendar: [
      Color(0xFFE6E7EB),
      Color(0xFFFFE78F),
      Color(0xFFF5BF1B),
      Color(0xFFB37A00),
    ],
  );

  static const dark = AppColors(
    deckColors: [
      Color(0xFFF09C82),
      Color(0xFF86CFAB),
      Color(0xFFBBA9F5),
      Color(0xFFEFA3C2),
      Color(0xFFBCD46E),
      Color(0xFFF0B96F),
    ],
    tileForeground: Color(0xFF111215),
    tileForegroundMuted: Color(0xFF33343A),
    heroBackground: Color(0xFF26282F),
    heroForeground: Colors.white,
    heroForegroundMuted: Color(0xFFB9BBC4),
    heroTrack: Color(0xFF434651),
    accent: _yellow,
    onAccent: _ink,
    onAccentMuted: Color(0xFF574A17),
    ratingAgain: Color(0xFFFF9C92),
    ratingHard: Color(0xFFFFBE70),
    ratingGood: Color(0xFF7FD9A2),
    ratingEasy: Color(0xFFC3B2FF),
    successBackground: Color(0xFF1D3A2A),
    successForeground: Color(0xFF7FD9A2),
    calendar: [
      Color(0xFF2A2C33),
      Color(0xFF6B5410),
      Color(0xFFB88A0E),
      Color(0xFFFFD43B),
    ],
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    return this; // Discrete palettes - no need to interpolate between them.
  }
}

extension AppColorsX on BuildContext {
  AppColors get appColors => Theme.of(this).extension<AppColors>()!;
}

/// Side padding that keeps content a readable width on tablets, and [min]
/// on phones.
double pageMargin(BuildContext context, {double min = 20, double maxWidth = 720}) {
  return math.max(min, (MediaQuery.sizeOf(context).width - maxWidth) / 2);
}

/// Whether there is room to put things side by side, as on a tablet, rather
/// than stretch the phone layout.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 640;

ThemeData buildLightTheme() => _buildTheme(Brightness.light, AppColors.light);
ThemeData buildDarkTheme() => _buildTheme(Brightness.dark, AppColors.dark);

ColorScheme _scheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: _yellow,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.neutral,
  );
  return brightness == Brightness.light
      ? base.copyWith(
          primary: _ink,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFFFE98F),
          onPrimaryContainer: _ink,
          secondaryContainer: const Color(0xFFFFE98F),
          onSecondaryContainer: _ink,
          surface: const Color(0xFFF5F5F7),
          onSurface: _ink,
          onSurfaceVariant: const Color(0xFF5C5E66),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainerHighest: const Color(0xFFE6E7EB),
          outline: const Color(0xFF85878F),
          outlineVariant: const Color(0xFFDCDDE2),
          surfaceTint: Colors.transparent,
        )
      : base.copyWith(
          primary: _yellow,
          onPrimary: _ink,
          primaryContainer: const Color(0xFF4A3D10),
          onPrimaryContainer: const Color(0xFFFFE98F),
          secondaryContainer: const Color(0xFF4A3D10),
          onSecondaryContainer: const Color(0xFFFFE98F),
          surface: const Color(0xFF131418),
          onSurface: const Color(0xFFF2F2F4),
          onSurfaceVariant: const Color(0xFFAEB0B9),
          surfaceContainerLowest: const Color(0xFF1E2025),
          surfaceContainerLow: const Color(0xFF1E2025),
          surfaceContainer: const Color(0xFF1E2025),
          surfaceContainerHigh: const Color(0xFF26282F),
          surfaceContainerHighest: const Color(0xFF34363F),
          outline: const Color(0xFF8B8D97),
          outlineVariant: const Color(0xFF34363F),
          surfaceTint: Colors.transparent,
        );
}

ThemeData _buildTheme(Brightness brightness, AppColors appColors) {
  final colorScheme = _scheme(brightness);
  const buttonShape = StadiumBorder();
  const buttonText = TextStyle(fontFamily: 'Onest', fontSize: 16, fontWeight: FontWeight.w700);

  // Filled boxes with the label inside, and an outline only when focused.
  InputBorder fieldBorder([BorderSide side = BorderSide.none]) => UnderlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        borderSide: side,
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Onest',
    colorScheme: colorScheme,
    scaffoldBackgroundColor: colorScheme.surface,
    extensions: [appColors],
    appBarTheme: AppBarTheme(
      backgroundColor: colorScheme.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: colorScheme.onSurface,
      titleTextStyle: TextStyle(
        fontFamily: 'Onest',
        color: colorScheme.onSurface,
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colorScheme.surfaceContainer,
      elevation: 0,
      indicatorColor: appColors.accent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? appColors.onAccent
              : colorScheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'Onest',
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? colorScheme.onSurface
              : colorScheme.onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colorScheme.surfaceContainer,
      indicatorColor: appColors.accent,
      selectedIconTheme: IconThemeData(color: appColors.onAccent),
      unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        fontFamily: 'Onest',
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: colorScheme.onSurface,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: 'Onest',
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: colorScheme.onSurfaceVariant,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colorScheme.surfaceContainer,
      border: fieldBorder(),
      enabledBorder: fieldBorder(),
      focusedBorder: fieldBorder(BorderSide(color: colorScheme.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: buttonShape,
        textStyle: buttonText,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: buttonText.copyWith(fontSize: 14)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      shape: buttonShape,
      extendedTextStyle: buttonText,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colorScheme.surfaceContainer,
      side: BorderSide.none,
      shape: buttonShape,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      labelStyle: TextStyle(
        fontFamily: 'Onest',
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: colorScheme.onSurface,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: colorScheme.surfaceContainerHigh),
    dialogTheme: DialogThemeData(backgroundColor: colorScheme.surfaceContainerHigh),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
