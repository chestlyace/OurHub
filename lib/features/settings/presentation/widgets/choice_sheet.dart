import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import 'settings_group.dart';

/// Lets the user pick one of [choices]. Null when they pick nothing.
Future<T?> chooseOne<T extends Object>(
  BuildContext context, {
  required String title,
  required String about,
  required Map<T, String> choices,
  required T? selected,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: NeuColors.surfaceContainerLow,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppTextStyles.headlineMd
                      .copyWith(color: NeuColors.onSurface),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                about,
                style: AppTextStyles.bodyMd
                    .copyWith(color: NeuColors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              for (final MapEntry(key: value, value: name) in choices.entries)
                ChoiceRow(
                  title: name,
                  selected: value == selected,
                  onTap: () => Navigator.pop(context, value),
                ),
            ],
          ),
        ),
      ),
    );
