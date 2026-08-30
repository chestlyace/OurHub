import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';

void main() {
  testWidgets('SettingsScreen shows real profile and couple info', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coupleWithUserProvider.overrideWith((ref) async {
            return CoupleWithUser(
              couple: Couple(
                id: 1,
                inviteCode: 'ABC123',
                accentColor: '#adc6ff',
                pinHash: 'hash',
                createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
              ),
              user: OurUser(
                id: 7,
                name: 'Alicia',
                role: 'owner',
                favoriteColor: '#ff8a80',
              ),
              partner: OurUser(
                id: 8,
                name: 'Bob',
                role: 'partner',
                favoriteColor: '#80d8ff',
              ),
            );
          }),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('Alicia'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('partner'), findsOneWidget);
    expect(find.text('Couple'), findsOneWidget);
    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('Copy invite code'), findsOneWidget);
    expect(find.text('Edit'), findsWidgets);
  });
}
