import 'package:material_ui/material_ui.dart';

/// Colours that mean something. They never change with the theme, so "red"
/// always means the same thing. All pass WCAG AA with white text.
class SignalColors {
  SignalColors._();
  static const Color ok = Color(0xFF0A7D32);
  static const Color sos = Color(0xFFD40A2C);
  static const Color fall = Color(0xFFB84300);
  static const Color warning = Color(0xFFFFB547);
  static const Color onWarning = Color(0xFF2A1500);
}

/// StepSecure's look: dark maroon from the original app, and the cream, plum
/// and crimson of the project's presentation for light mode.
///
/// The typeface is Atkinson Hyperlegible Next, drawn by the Braille Institute
/// for people with low vision.
class AppTheme {
  AppTheme._();

  static final ThemeData dark = _build(const ColorScheme.dark(
    primary: Color(0xFFFFB3AC),
    onPrimary: Color(0xFF3A0A10),
    secondary: Color(0xFFE7BDB7),
    onSecondary: Color(0xFF3A0A10),
    surface: Color(0xFF1B0F0F),
    onSurface: Color(0xFFF7EBE7),
    onSurfaceVariant: Color(0xFFC9B3AE),
    surfaceContainer: Color(0xFF2A1B1A),
    surfaceContainerHigh: Color(0xFF372524),
    outline: Color(0xFF8A706C),
    outlineVariant: Color(0xFF4A3533),
    error: Color(0xFFFF9C93),
    onError: Color(0xFF3A0A10),
  ));

  static final ThemeData light = _build(const ColorScheme.light(
    primary: Color(0xFFA3112D),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFF5B1A2E),
    onSecondary: Color(0xFFFFFFFF),
    surface: Color(0xFFF7F2EA),
    onSurface: Color(0xFF2A1217),
    onSurfaceVariant: Color(0xFF6E5458),
    surfaceContainer: Color(0xFFFFFDF9),
    surfaceContainerHigh: Color(0xFFEFE6DA),
    outline: Color(0xFF8C7276),
    outlineVariant: Color(0xFFDDD0C5),
    error: Color(0xFFA3112D),
    onError: Color(0xFFFFFFFF),
  ));

  static ThemeData _build(ColorScheme cs) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      fontFamily: 'Atkinson',
      scaffoldBackgroundColor: cs.surface,
    );
    TextStyle style(double size, FontWeight weight, [double height = 1.4]) =>
        TextStyle(
          fontFamily: 'Atkinson',
          fontSize: size,
          fontWeight: weight,
          height: height,
          color: cs.onSurface,
        );
    final radius = BorderRadius.circular(14);
    const buttonSize = Size(64, 52);
    final buttonText = style(17, FontWeight.w700, 1.2);

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        headlineMedium: style(30, FontWeight.w800, 1.15),
        headlineSmall: style(24, FontWeight.w800, 1.2),
        titleLarge: style(20, FontWeight.w700, 1.25),
        titleMedium: style(17, FontWeight.w700, 1.3),
        titleSmall: style(15, FontWeight.w700, 1.3),
        bodyLarge: style(17, FontWeight.w400),
        bodyMedium: style(16, FontWeight.w400),
        bodySmall: style(14, FontWeight.w400)
            .copyWith(color: cs.onSurfaceVariant),
        labelLarge: buttonText,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: style(22, FontWeight.w800, 1.2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: buttonText,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          textStyle: buttonText,
          foregroundColor: cs.primary,
          side: BorderSide(color: cs.outline),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: style(16, FontWeight.w700, 1.2),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainer,
        border: OutlineInputBorder(borderRadius: radius),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: cs.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        helperMaxLines: 3,
        errorMaxLines: 3,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: cs.onSurfaceVariant,
        titleTextStyle: style(17, FontWeight.w600, 1.3),
        subtitleTextStyle: style(15, FontWeight.w400)
            .copyWith(color: cs.onSurfaceVariant),
      ),
      dividerTheme: DividerThemeData(color: cs.outlineVariant, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.onSurface,
        contentTextStyle:
            style(16, FontWeight.w500).copyWith(color: cs.surface),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surfaceContainer,
        indicatorColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStatePropertyAll(style(14, FontWeight.w600, 1.2)),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? cs.primary
                  : cs.onSurfaceVariant,
            )),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cs.surfaceContainer,
        indicatorColor: cs.surfaceContainerHigh,
        selectedIconTheme: IconThemeData(color: cs.primary),
        unselectedIconTheme: IconThemeData(color: cs.onSurfaceVariant),
        selectedLabelTextStyle: style(14, FontWeight.w700),
        unselectedLabelTextStyle: style(14, FontWeight.w500)
            .copyWith(color: cs.onSurfaceVariant),
      ),
      chipTheme: ChipThemeData(
        labelStyle: style(15, FontWeight.w600, 1.2),
        side: BorderSide(color: cs.outline),
        selectedColor: cs.surfaceContainerHigh,
        checkmarkColor: cs.primary,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainer,
        titleTextStyle: style(21, FontWeight.w800, 1.25),
        contentTextStyle: style(16, FontWeight.w400),
      ),
    );
  }
}
