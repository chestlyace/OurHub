import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class NeuColors {
  static const surface = Color(0xFF131313);
  static const surfaceDim = Color(0xFF131313);
  static const surfaceBright = Color(0xFF393939);
  static const surfaceContainerLowest = Color(0xFF0e0e0e);
  static const surfaceContainerLow = Color(0xFF1c1b1b);
  static const surfaceContainer = Color(0xFF201f1f);
  static const surfaceContainerHigh = Color(0xFF2a2a2a);
  static const surfaceContainerHighest = Color(0xFF353534);
  static const surfaceVariant = Color(0xFF353534);
  static const onSurface = Color(0xFFe5e2e1);
  static const onSurfaceVariant = Color(0xFFc1c6d7);
  static const onBackground = Color(0xFFe5e2e1);
  static const background = Color(0xFF131313);
  static const primary = Color(0xFFadc6ff);
  static const onPrimary = Color(0xFF002e69);
  static const primaryContainer = Color(0xFF4b8eff);
  static const onPrimaryContainer = Color(0xFF00285c);
  static const inversePrimary = Color(0xFF005bc1);
  static const secondary = Color(0xFFc2c1ff);
  static const onSecondary = Color(0xFF1800a7);
  static const secondaryContainer = Color(0xFF3630bf);
  static const onSecondaryContainer = Color(0xFFb1b1ff);
  static const tertiary = Color(0xFFffb595);
  static const onTertiary = Color(0xFF571e00);
  static const tertiaryContainer = Color(0xFFef6719);
  static const onTertiaryContainer = Color(0xFF4c1a00);
  static const error = Color(0xFFffb4ab);
  static const onError = Color(0xFF690005);
  static const errorContainer = Color(0xFF93000a);
  static const onErrorContainer = Color(0xFFffdad6);
  static const outline = Color(0xFF8b90a0);
  static const outlineVariant = Color(0xFF414755);
  static const inverseSurface = Color(0xFFe5e2e1);
  static const inverseOnSurface = Color(0xFF313030);
  static const shadowDark = Color(0xFF0a0a0a);
  static const shadowLight = Color(0xFF1c1c1c);
}

class NeuShadows {
  static List<BoxShadow> extruded({double spread = 4, double blur = 10}) => [
        BoxShadow(
          color: NeuColors.shadowDark,
          offset: Offset(spread, spread),
          blurRadius: blur,
        ),
        BoxShadow(
          color: NeuColors.shadowLight,
          offset: Offset(-spread, -spread),
          blurRadius: blur,
        ),
      ];

  static List<BoxShadow> extrudedSmall() => extruded(spread: 3, blur: 6);

  static List<BoxShadow> pressed() => [
        BoxShadow(
          color: NeuColors.shadowDark.withValues(alpha: 0.5),
          offset: const Offset(2, 2),
          blurRadius: 4,
        ),
      ];
}

BoxDecoration neuExtruded({
  double radius = 16,
  Color? color,
  double spread = 4,
  double blur = 10,
}) =>
    BoxDecoration(
      color: color ?? NeuColors.surface,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: NeuShadows.extruded(spread: spread, blur: blur),
    );

BoxDecoration neuExtrudedCircle({Color? color, double spread = 4, double blur = 10}) =>
    BoxDecoration(
      color: color ?? NeuColors.surface,
      shape: BoxShape.circle,
      boxShadow: NeuShadows.extruded(spread: spread, blur: blur),
    );

BoxDecoration neuInverted({double radius = 16, Color? color}) => BoxDecoration(
      color: color ?? NeuColors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: NeuColors.shadowLight.withValues(alpha: 0.15),
      ),
    );

BoxDecoration neuInvertedCircle({Color? color}) => BoxDecoration(
      color: color ?? NeuColors.surfaceContainerLowest,
      shape: BoxShape.circle,
      border: Border.all(
        color: NeuColors.shadowLight.withValues(alpha: 0.15),
      ),
    );

class AppTextStyles {
  static TextStyle get display => GoogleFonts.inter(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        height: 41 / 34,
        letterSpacing: -0.02 * 34,
      );

  static TextStyle get headlineLg => GoogleFonts.inter(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 34 / 28,
        letterSpacing: -0.01 * 28,
      );

  static TextStyle get headlineLgMobile => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 30 / 24,
      );

  static TextStyle get headlineMd => GoogleFonts.inter(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 28 / 22,
      );

  static TextStyle get headlineSm => GoogleFonts.inter(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 22 / 17,
      );

  static TextStyle get bodyLg => GoogleFonts.inter(
        fontSize: 17,
        fontWeight: FontWeight.w400,
        height: 24 / 17,
      );

  static TextStyle get bodyMd => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 20 / 15,
      );

  static TextStyle get labelCaps => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.05 * 12,
      );
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: NeuColors.background,
        colorScheme: const ColorScheme.dark(
          primary: NeuColors.primary,
          onPrimary: NeuColors.onPrimary,
          primaryContainer: NeuColors.primaryContainer,
          onPrimaryContainer: NeuColors.onPrimaryContainer,
          secondary: NeuColors.secondary,
          onSecondary: NeuColors.onSecondary,
          secondaryContainer: NeuColors.secondaryContainer,
          onSecondaryContainer: NeuColors.onSecondaryContainer,
          tertiary: NeuColors.tertiary,
          onTertiary: NeuColors.onTertiary,
          tertiaryContainer: NeuColors.tertiaryContainer,
          onTertiaryContainer: NeuColors.onTertiaryContainer,
          error: NeuColors.error,
          onError: NeuColors.onError,
          errorContainer: NeuColors.errorContainer,
          onErrorContainer: NeuColors.onErrorContainer,
          surface: NeuColors.surface,
          onSurface: NeuColors.onSurface,
          onSurfaceVariant: NeuColors.onSurfaceVariant,
          outline: NeuColors.outline,
          outlineVariant: NeuColors.outlineVariant,
          inverseSurface: NeuColors.inverseSurface,
          onInverseSurface: NeuColors.inverseOnSurface,
          inversePrimary: NeuColors.inversePrimary,
          surfaceContainerLowest: NeuColors.surfaceContainerLowest,
          surfaceContainerLow: NeuColors.surfaceContainerLow,
          surfaceContainer: NeuColors.surfaceContainer,
          surfaceContainerHigh: NeuColors.surfaceContainerHigh,
          surfaceContainerHighest: NeuColors.surfaceContainerHighest,
        ),
        textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme).copyWith(
          displayLarge: AppTextStyles.display.copyWith(color: NeuColors.onSurface),
          headlineLarge: AppTextStyles.headlineLg.copyWith(color: NeuColors.onSurface),
          headlineMedium: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
          headlineSmall: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
          bodyLarge: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
          bodyMedium: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
          labelSmall: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
          iconTheme: const IconThemeData(color: NeuColors.onSurface),
        ),
        iconTheme: const IconThemeData(color: NeuColors.onSurfaceVariant),
        dividerColor: NeuColors.surfaceVariant.withValues(alpha: 0.5),
      );
}
