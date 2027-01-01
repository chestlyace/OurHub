import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// How long things move, and how. Only position, size and opacity ever do:
/// animated shadows and blur are slow on phones.
abstract final class Motion {
  static const press = Duration(milliseconds: 120);
  static const tab = Duration(milliseconds: 120);
  static const fade = Duration(milliseconds: 150);
  static const tick = Duration(milliseconds: 180);
  static const open = Duration(milliseconds: 200);
  static const settle = Duration(milliseconds: 250);
  static const shake = Duration(milliseconds: 300);

  /// For the moment when both have done something. The only longer one.
  static const together = Duration(milliseconds: 450);

  static const curve = Curves.easeOutCubic;

  /// Whether the user asked the system for less motion. Colors and opacity may
  /// still change then, but nothing slides, shrinks or shakes.
  static bool isReduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [duration] for something that moves.
  static Duration of(BuildContext context, Duration duration) =>
      isReduced(context) ? Duration.zero : duration;
}

// The system decides whether these are felt at all.

void lightTap() => HapticFeedback.lightImpact();

Future<void> doubleTap() async {
  await HapticFeedback.lightImpact();
  await Future<void>.delayed(const Duration(milliseconds: 110));
  await HapticFeedback.mediumImpact();
}

void warningTap() => HapticFeedback.heavyImpact();
