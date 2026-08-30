import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/features/auth/presentation/pairing_actions_card.dart';

void main() {
  testWidgets('PairingActionsCard shows create and join actions', (tester) async {
    var createTapped = false;
    var joinTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PairingActionsCard(
            onCreatePartnerCode: () => createTapped = true,
            onEnterPairingCode: () => joinTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Pair your account'), findsOneWidget);
    expect(find.text('Create partner code'), findsOneWidget);
    expect(find.text('Enter pairing code'), findsOneWidget);

    await tester.tap(find.text('Create partner code'));
    await tester.tap(find.text('Enter pairing code'));

    expect(createTapped, isTrue);
    expect(joinTapped, isTrue);
  });
}
