import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/services/push_browser.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';

class _Notifier extends PushRemindersNotifier {
  _Notifier(super.browser, super.dio, PushStatus initial) {
    state = initial;
  }

  @override
  Future<void> enable() async => throw Exception('server down');
}

void main() {
  Future<void> pump(WidgetTester tester, PushStatus status) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        pushRemindersProvider.overrideWith(
            (ref) => _Notifier(ref.watch(pushBrowserProvider), Dio(), status)),
        coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
              couple: Couple(
                id: 1,
                inviteCode: 'ABC123',
                accentColor: '#adc6ff',
                pinHash: 'hash',
                createdAt: DateTime.utc(2026),
              ),
              user: OurUser(id: 7, name: 'Alicia', role: 'owner'),
            )),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();
  }

  final row = find.ancestor(
      of: find.text('Notifications on this device'), matching: find.byType(Row));
  final toggle = find.descendant(of: row, matching: find.byType(NeuToggle));

  testWidgets('no push row in the phone app', (tester) async {
    await pump(tester, PushStatus.hidden);
    expect(find.text('Notifications on this device'), findsNothing);
  });

  testWidgets('blocked and unsupported browsers get a reason, not a switch',
      (tester) async {
    await pump(tester, PushStatus.unsupported);
    expect(find.textContaining('Home Screen'), findsOneWidget);
    expect(toggle, findsNothing);
  });

  testWidgets('a failed change is explained', (tester) async {
    await pump(tester, PushStatus.off);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(find.textContaining('Could not change notifications'), findsOneWidget);
  });
}
