import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/couples/presentation/pin_lock_screen.dart';

void main() {
  testWidgets('PinLockScreen waits for couple data before validating', (tester) async {
    final completer = Completer<CoupleWithUser?>();

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          coupleWithUserProvider.overrideWith((ref) => completer.future),
        ],
        child: const MaterialApp(home: PinLockScreen()),
      ),
    );

    await tester.pump();

    expect(find.text('Couple not found'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(
      CoupleWithUser(
        couple: Couple(
          id: 1,
          inviteCode: 'ABC123',
          accentColor: '#adc6ff',
          pinHash: '03ac674216f3e15c761ee1a5e255f067953623c8b388b4459d7a9f1c7d1c1b6f',
          createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
        ),
        user: OurUser(id: 1, name: 'Alice', role: 'owner'),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Couple not found'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });
}
