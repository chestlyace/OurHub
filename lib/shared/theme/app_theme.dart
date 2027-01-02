import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../widgets/press_scale.dart';
import 'motion.dart';

const _font = 'Inter';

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

  /// Lighter than the background, so the edge of a card can be seen.
  static const card = Color(0xFF222222);
  static const cardEdge = Color(0x12FFFFFF);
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
  static const display = TextStyle(
        fontFamily: _font,
        fontSize: 34,
        fontWeight: FontWeight.w700,
        height: 41 / 34,
        letterSpacing: -0.02 * 34,
      );

  static const headlineLg = TextStyle(
        fontFamily: _font,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 34 / 28,
        letterSpacing: -0.01 * 28,
      );

  static const headlineLgMobile = TextStyle(
        fontFamily: _font,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 30 / 24,
      );

  static const headlineMd = TextStyle(
        fontFamily: _font,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 28 / 22,
      );

  static const headlineSm = TextStyle(
        fontFamily: _font,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 22 / 17,
      );

  static const bodyLg = TextStyle(
        fontFamily: _font,
        fontSize: 17,
        fontWeight: FontWeight.w400,
        height: 24 / 17,
      );

  static const bodyMd = TextStyle(
        fontFamily: _font,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 20 / 15,
      );

  static const labelCaps = TextStyle(
        fontFamily: _font,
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
        fontFamily: _font,
        textTheme: ThemeData.dark().textTheme.apply(fontFamily: _font).copyWith(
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
        // Dialogs look like the main button and the quiet ones beside it.
        filledButtonTheme: FilledButtonThemeData(
          style: filledStyle(NeuColors.primary, NeuColors.onPrimary).copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
            textStyle: WidgetStatePropertyAll(
                AppTextStyles.bodyMd.copyWith(fontWeight: FontWeight.w600)),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: NeuColors.primary,
            minimumSize: const Size(48, 48),
            textStyle: AppTextStyles.bodyMd,
            foregroundBuilder: PressScale.builder,
          ),
        ),
        iconButtonTheme: const IconButtonThemeData(
          style: ButtonStyle(foregroundBuilder: PressScale.builder),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: _AndroidPages(),
            TargetPlatform.iOS: _ApplePages(),
            TargetPlatform.macOS: _ApplePages(),
            TargetPlatform.linux: _DesktopPages(),
            TargetPlatform.windows: _DesktopPages(),
          },
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: NeuColors.surfaceContainerHigh,
          titleTextStyle:
              AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
          contentTextStyle: AppTextStyles.bodyMd
              .copyWith(color: NeuColors.onSurfaceVariant),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: NeuColors.surfaceContainerHighest,
          contentTextStyle:
              AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
          actionTextColor: NeuColors.primary,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          // Otherwise a sheet is as wide as the browser window.
          constraints: BoxConstraints(maxWidth: 640),
        ),
        dividerColor: NeuColors.surfaceVariant.withValues(alpha: 0.5),
      );
}

/// A [FilledButton] that gives way as a whole. It paints its own color, because
/// the button's own background stays as it is.
ButtonStyle filledStyle(Color background, Color foreground) =>
    FilledButton.styleFrom(
      backgroundColor: Colors.transparent,
      disabledBackgroundColor: Colors.transparent,
      foregroundColor: foreground,
      backgroundBuilder: (context, states, child) => PressScale(
        pressed: states.contains(WidgetState.pressed),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: states.contains(WidgetState.disabled)
                ? NeuColors.surfaceContainerHighest
                : background,
            shape: StadiumBorder(
              side: states.contains(WidgetState.focused)
                  ? const BorderSide(color: NeuColors.onSurface, width: 2)
                  : BorderSide.none,
            ),
          ),
          child: child,
        ),
      ),
    );

// Flutter's own ways to open a page, which take up to half a second.

class _AndroidPages extends PredictiveBackPageTransitionsBuilder {
  const _AndroidPages();

  @override
  Duration get transitionDuration => Motion.settle;
}

class _ApplePages extends CupertinoPageTransitionsBuilder {
  const _ApplePages();

  @override
  Duration get transitionDuration => Motion.settle;
}

class _DesktopPages extends ZoomPageTransitionsBuilder {
  const _DesktopPages();

  @override
  Duration get transitionDuration => Motion.settle;
}
