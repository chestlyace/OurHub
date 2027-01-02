import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../widgets/press_scale.dart';
import 'motion.dart';

const _font = 'Inter';

/// The colors of the theme in use. Widgets read them while they are built, so
/// none may be kept in a constant. See `App` for how they change.
class NeuColors {
  static bool isLight = false;

  /// For text on colors that are the same in both themes.
  static const darkInk = Color(0xFF131313);
  static const lightInk = Color(0xFFe5e2e1);

  static Color get surface =>
      isLight ? const Color(0xFFECEDF1) : const Color(0xFF131313);
  static Color get surfaceDim =>
      isLight ? const Color(0xFFD5D8DF) : const Color(0xFF131313);
  static Color get surfaceBright =>
      isLight ? const Color(0xFFF8F9FB) : const Color(0xFF393939);
  static Color get surfaceContainerLowest =>
      isLight ? const Color(0xFFE2E4E9) : const Color(0xFF0e0e0e);
  static Color get surfaceContainerLow =>
      isLight ? const Color(0xFFF2F3F6) : const Color(0xFF1c1b1b);
  static Color get surfaceContainer =>
      isLight ? const Color(0xFFE6E7EC) : const Color(0xFF201f1f);
  static Color get surfaceContainerHigh =>
      isLight ? const Color(0xFFDFE1E7) : const Color(0xFF2a2a2a);
  static Color get surfaceContainerHighest =>
      isLight ? const Color(0xFFD5D8DF) : const Color(0xFF353534);
  static Color get surfaceVariant =>
      isLight ? const Color(0xFFD5D8DF) : const Color(0xFF353534);
  static Color get onSurface =>
      isLight ? const Color(0xFF1B1C20) : const Color(0xFFe5e2e1);
  static Color get onSurfaceVariant =>
      isLight ? const Color(0xFF44474F) : const Color(0xFFc1c6d7);
  static Color get onBackground =>
      isLight ? const Color(0xFF1B1C20) : const Color(0xFFe5e2e1);
  static Color get background =>
      isLight ? const Color(0xFFECEDF1) : const Color(0xFF131313);
  static Color get primary =>
      isLight ? const Color(0xFF1F57B8) : const Color(0xFFadc6ff);
  static Color get onPrimary =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF002e69);
  static Color get primaryContainer =>
      isLight ? const Color(0xFF4B8EFF) : const Color(0xFF4b8eff);
  static Color get onPrimaryContainer =>
      isLight ? const Color(0xFF00285C) : const Color(0xFF00285c);
  static Color get inversePrimary =>
      isLight ? const Color(0xFFADC6FF) : const Color(0xFF005bc1);
  static Color get secondary =>
      isLight ? const Color(0xFF4F4DB8) : const Color(0xFFc2c1ff);
  static Color get onSecondary =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF1800a7);
  static Color get secondaryContainer =>
      isLight ? const Color(0xFFDAD9FF) : const Color(0xFF3630bf);
  static Color get onSecondaryContainer =>
      isLight ? const Color(0xFF1C1A70) : const Color(0xFFb1b1ff);
  static Color get tertiary =>
      isLight ? const Color(0xFF9A3B06) : const Color(0xFFffb595);
  static Color get onTertiary =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF571e00);
  static Color get tertiaryContainer =>
      isLight ? const Color(0xFFEF6719) : const Color(0xFFef6719);
  static Color get onTertiaryContainer =>
      isLight ? const Color(0xFF4C1A00) : const Color(0xFF4c1a00);
  static Color get error =>
      isLight ? const Color(0xFFB3161A) : const Color(0xFFffb4ab);
  static Color get onError =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF690005);
  static Color get errorContainer =>
      isLight ? const Color(0xFFFFDAD6) : const Color(0xFF93000a);
  static Color get onErrorContainer =>
      isLight ? const Color(0xFF7A0008) : const Color(0xFFffdad6);
  static Color get outline =>
      isLight ? const Color(0xFF5C606B) : const Color(0xFF8b90a0);
  static Color get outlineVariant =>
      isLight ? const Color(0xFFC3C6D0) : const Color(0xFF414755);
  static Color get inverseSurface =>
      isLight ? const Color(0xFF303034) : const Color(0xFFe5e2e1);
  static Color get inverseOnSurface =>
      isLight ? const Color(0xFFF0F0F4) : const Color(0xFF313030);
  static Color get shadowDark =>
      isLight ? const Color(0xFFC5C8D0) : const Color(0xFF0a0a0a);
  static Color get shadowLight =>
      isLight ? const Color(0xFFFFFFFF) : const Color(0xFF1c1c1c);

  /// Lighter than the background, so the edge of a card can be seen.
  static Color get card =>
      isLight ? const Color(0xFFF8F9FB) : const Color(0xFF222222);
  static Color get cardEdge =>
      isLight ? const Color(0x12000000) : const Color(0x12FFFFFF);
}

/// What can be read on [background], whatever the theme.
Color inkOn(Color background) => background.computeLuminance() > 0.35
    ? NeuColors.darkInk
    : NeuColors.lightInk;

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

/// The phone's own bars in the color [behind] them, with icons that can be seen
/// on it. In a browser it is the color of the address bar.
SystemUiOverlayStyle systemBars(Color behind) {
  final light = behind.computeLuminance() > 0.5;
  final icons = light ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: behind,
    statusBarIconBrightness: icons,
    statusBarBrightness: light ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: behind,
    systemNavigationBarIconBrightness: icons,
  );
}

class AppTheme {
  AppTheme._();

  static ThemeData get current => ThemeData(
        useMaterial3: true,
        brightness: NeuColors.isLight ? Brightness.light : Brightness.dark,
        scaffoldBackgroundColor: NeuColors.background,
        colorScheme: (NeuColors.isLight
                ? const ColorScheme.light()
                : const ColorScheme.dark())
            .copyWith(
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
        textTheme: (NeuColors.isLight ? ThemeData.light() : ThemeData.dark())
            .textTheme.apply(fontFamily: _font).copyWith(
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
          iconTheme: IconThemeData(color: NeuColors.onSurface),
        ),
        iconTheme: IconThemeData(color: NeuColors.onSurfaceVariant),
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
                  ? BorderSide(color: NeuColors.onSurface, width: 2)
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
