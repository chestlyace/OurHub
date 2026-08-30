import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';

void main() {
  testWidgets('SettingsScreen shows pairing actions when unpaired', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coupleWithUserProvider.overrideWith((ref) async => null),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Pair your account'), findsOneWidget);
    expect(find.text('Create partner code'), findsOneWidget);
    expect(find.text('Enter pairing code'), findsOneWidget);
  });
}
