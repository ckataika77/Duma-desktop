import 'package:flutter/material.dart';

/// Colour tokens from the Duma-web redesign (swivt.css `:root` and
/// globals.css): a warm-neutral ramp, ink actions, orange used sparingly.
class SwivtColors {
  SwivtColors._();

  static const ink = Color(0xFF1C1A17);
  static const text2 = Color(0xFF57524B);
  static const text3 = Color(0xFF77716A);

  /// Page canvas.
  static const surface = Color(0xFFF7F6F3);

  /// Hover fills, active tabs, soft chips.
  static const raised = Color(0xFFF0EEE9);
  static const card = Colors.white;
  static const sidebar = Color(0xFFFBFAF8);

  /// Hairlines: ink at 9% and 16%.
  static const line = Color(0x171C1A17);
  static const lineStrong = Color(0x291C1A17);

  /// Primary buttons are ink, not orange.
  static const action = ink;
  static const actionHover = Color(0xFF34302B);

  /// Brand orange: the current bar, the logo, small markers only.
  static const accent = Color(0xFFFF6B00);
  static const accentInk = Color(0xFFC2410C);
  static const accentSoft = Color(0xFFFFF1E6);

  static const positive = Color(0xFF16A34A);
  static const positiveText = Color(0xFF15803D);
  static const negative = Color(0xFFDC2626);

  // Status labels.
  static const goodText = Color(0xFF24805A);
  static const goodBg = Color(0xFFEAF5EE);
  static const waitingText = Color(0xFFA77937);
  static const waitingBg = Color(0xFFFFF4E2);

  /// Sentences on [waitingBg], which need more contrast than a label.
  static const noticeText = Color(0xFF7A5418);

  // Chart bars.
  static const bar = Color(0xFFD9D5CE);
  static const barHover = Color(0xFFC4BFB6);
}

/// Corner radii from the web redesign: cards 12, controls 8, ticket stubs 4,
/// dialogs 16.
class SwivtRadius {
  SwivtRadius._();

  static const card = 12.0;
  static const control = 8.0;
  static const ticket = 4.0;
  static const dialog = 16.0;
}

/// The bundled fonts are variable fonts, so the weight is applied both as a
/// [FontWeight] and as a `wght` axis variation.
TextStyle _font(
  String family,
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = SwivtColors.ink,
  double? height,
  double? spacing,
  List<FontFeature>? features,
}) {
  return TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
    color: color,
    height: height,
    letterSpacing: spacing,
    fontFeatures: features,
  );
}

/// UI text (Instrument Sans). The redesign uses only 400 and 500 weights.
TextStyle sans(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = SwivtColors.ink,
  double? height,
  double? spacing,
  bool tabular = false,
}) =>
    _font('InstrumentSans', size,
        weight: weight,
        color: color,
        height: height,
        spacing: spacing,
        features: tabular ? const [FontFeature.tabularFigures()] : null);

/// Order refs, times, codes and axis labels (Geist Mono, tabular).
TextStyle mono(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = SwivtColors.ink,
  double? height,
}) =>
    _font('GeistMono', size,
        weight: weight,
        color: color,
        height: height,
        features: const [FontFeature.tabularFigures()]);

ThemeData buildSwivtTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'InstrumentSans',
    colorScheme: ColorScheme.fromSeed(
      seedColor: SwivtColors.accent,
      primary: SwivtColors.ink,
      onPrimary: Colors.white,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: SwivtColors.surface,
    splashFactory: NoSplash.splashFactory,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: SwivtColors.ink,
      selectionColor: Color(0x331C1A17),
    ),
  );
  const control =
      RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(SwivtRadius.card)));
  return base.copyWith(
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: control,
    ),
    timePickerTheme: const TimePickerThemeData(
      backgroundColor: Colors.white,
      shape: control,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: SwivtColors.ink,
        borderRadius: BorderRadius.circular(6),
      ),
      textStyle: sans(12, color: Colors.white),
    ),
  );
}
