import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/services/push_browser.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/settings/presentation/settings_category.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';
import 'package:ourhub/features/settings/presentation/widgets/settings_group.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';

import '../../../support/account_app.dart';

class _Notifier extends PushRemindersNotifier {
  _Notifier(super.browser, super.dio, PushStatus initial) {
    state = initial;
  }

  int loads = 0;

  @override
  Future<void> load() async => loads++;

  @override
  Future<void> enable() async => throw Exception('server down');
}

class _Reminders extends LocalReminderService {
  _Reminders() : super(supported: false);

  final questions = <bool>[];

  @override
  Future<void> syncQuestion(
          {required bool wanted, required bool answered}) async =>
      questions.add(wanted);
}

void main() {
  late AccountServer server;
  late _Notifier push;
  late _Reminders reminders;

  setUpAll(loadInter);
  setUp(() {
    server = AccountServer();
    reminders = _Reminders();
  });

  Future<void> pump(WidgetTester tester, PushStatus status) => pumpScreen(
        tester,
        const SettingsScreen(category: SettingsCategory.notifications),
        server: server,
        overrides: <Override>[
          reminderServiceProvider.overrideWithValue(reminders),
          pushRemindersProvider.overrideWith((ref) => push = _Notifier(
              ref.watch(pushBrowserProvider),
              ref.watch(apiClientProvider),
              status)),
        ],
      );

  Finder row(String title) => find.widgetWithText(SwitchRow, title);

  /// Far from the switch itself.
  Future<void> tapRow(WidgetTester tester, String title) async {
    await tester.ensureVisible(row(title));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(row(title)) + const Offset(4, 20));
    await settle(tester);
  }

  const device = 'Notifications on this device';

  testWidgets('no push row in the phone app', (tester) async {
    await pump(tester, PushStatus.hidden);
    expect(row(device), findsNothing);
  });

  testWidgets('blocked and unsupported browsers get a reason, not a switch',
      (tester) async {
    await pump(tester, PushStatus.unsupported);
    expect(find.textContaining('Home Screen'), findsOneWidget);
    expect(find.descendant(of: row(device), matching: find.byType(NeuToggle)),
        findsNothing);
  });

  testWidgets('a failed change is explained', (tester) async {
    await pump(tester, PushStatus.off);
    await tapRow(tester, device);
    expect(
        find.textContaining('Could not change notifications'), findsOneWidget);
  });

  testWidgets('a whole row is the switch, and says so', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, PushStatus.on);
    Matcher switchThat({required bool isOn}) => matchesSemantics(
          label: 'From Bob',
          hint: 'New prayers and events, and “thinking of you”',
          hasToggledState: true,
          isToggled: isOn,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        );
    await tester.ensureVisible(row('From Bob'));
    await tester.pumpAndSettle();
    final node = find.bySemanticsLabel('From Bob');
    expect(tester.getSemantics(node), switchThat(isOn: true));
    await tapRow(tester, 'From Bob');
    expect(tester.getSemantics(node), switchThat(isOn: false));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notify_news'), isFalse);
    // The server writes what this browser shows.
    expect(push.loads, 1);
    semantics.dispose();
  });

  testWidgets('the question of the day can be turned off', (tester) async {
    await pump(tester, PushStatus.on);
    await tapRow(tester, 'Question of the day');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notify_prompts'), isFalse);
    expect(reminders.questions, [false]);
    expect(push.loads, 1);
  });

  testWidgets('nothing promises a question where none can come',
      (tester) async {
    await pump(tester, PushStatus.off);
    expect(row('Question of the day'), findsNothing);
  });
}
