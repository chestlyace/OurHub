import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';

/// A screen from before the app is open: a title above a narrow column.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.children,
    this.text,
    this.onBack,
  });

  final String title;
  final String? text;
  final List<Widget> children;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      appBar: onBack == null
          ? null
          : AppBar(
              backgroundColor: NeuColors.background,
              leading: BackButton(onPressed: onBack),
            ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: AppTextStyles.headlineLg
                          .copyWith(color: NeuColors.onSurface),
                    ),
                  ),
                  if (text != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      text!,
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(height: 32),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
