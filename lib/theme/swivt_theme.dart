import 'package:flutter/material.dart';

/// Colour tokens from the Duma-web redesign (swivt.css `:root` and
/// globals.css): a warm-neutral ramp, ink actions, orange used sparingly.
class SwivtColors {
  SwivtColors._();

  static const ink = Color(0xFF1C1A17);
  static const text2 = Color(0xFF45403A);
  static const text3 = Color(0xFF524D46);

  /// Page canvas.
  static const surface = Color(0xFFF7F6F3);

  /// Hover fills, active tabs, soft chips.
  static const raised = Color(0xFFF0EEE9);
  static const card = Colors.white;

  /// The sidebar and the edge around the page, which is a pane of [surface].
  static const frame = Colors.white;

  /// Rows and figures pointed at.
  static const hover = Color(0xFFFFF7F0);

  /// Card edges, and the edges of buttons and fields, which must be easy to see.
  static const line = Color(0x241C1A17);
  static const lineStrong = Color(0x8C1C1A17);

  /// Primary buttons are ink, not orange.
  static const action = ink;
  static const actionHover = Color(0xFF34302B);

  /// Brand orange: the current bar, the logo, small markers only.
  static const accent = Color(0xFFFF6B00);
  static const accentInk = Color(0xFF8A2F06);
  static const accentSoft = Color(0xFFFFE6D3);

  /// Chart bars that carry figures.
  static const chart = Color(0xFFC2410C);

  static const positive = Color(0xFF0B5132);
  static const positiveText = Color(0xFF0B5132);
  static const negative = Color(0xFF9B1C13);

  // Status labels: at least 7:1, for older eyes.
  static const goodText = Color(0xFF0B5132);
  static const goodBg = Color(0xFFD5F0E0);
  static const waitingText = Color(0xFF633A00);
  static const waitingBg = Color(0xFFFFE9C2);

  /// Sentences on [waitingBg], which need more contrast than a label.
  static const noticeText = Color(0xFF633A00);

  // Chart bars.
  static const bar = Color(0xFFD9D5CE);
  static const barHover = Color(0xFFC4BFB6);
}

/// Corner radii, from the Material 3 scale: cards 20, controls 16, ticket
/// stubs and the inner corners of joined things 4, dialogs and the page 28.
class SwivtRadius {
  SwivtRadius._();

  static const card = 20.0;
  static const control = 16.0;
  static const ticket = 4.0;
  static const dialog = 28.0;
  static const pane = 28.0;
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
      textStyle: sans(16, color: Colors.white),
    ),
  );
}
