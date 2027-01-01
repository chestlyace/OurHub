import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../core/services/push_reminders.dart';
import '../../journal/data/chat_background.dart';
import '../../today/data/today_providers.dart';
import 'widgets/settings_group.dart';

class NotificationsSection extends ConsumerWidget {
  const NotificationsSection({super.key});

  Future<void> _setPush(BuildContext context, WidgetRef ref, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final push = ref.read(pushRemindersProvider.notifier);
    try {
      await (on ? push.enable() : push.disable());
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not change notifications. Try again.')));
    }
  }

  Future<void> _setForPush(
      WidgetRef ref, Future<void> Function() change) async {
    final push = ref.read(pushRemindersProvider.notifier);
    final isOn = ref.read(pushRemindersProvider) == PushStatus.on;
    await change();
    // The server writes the notifications of browsers.
    if (isOn) await push.load();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final push = ref.watch(pushRemindersProvider);
    final settings = ref.watch(chatNotificationsProvider);
    final change = ref.read(chatNotificationsProvider.notifier);
    final partner = ref.watch(currentPartnerProvider)?.name;
    return SettingsGroup(title: 'Notifications', rows: [
      if (push != PushStatus.hidden)
        SwitchRow(
          title: 'Notifications on this device',
          about: switch (push) {
            PushStatus.unsupported =>
              "This browser can't show them. On iPhone, add Twofold to your Home Screen first.",
            PushStatus.blocked => 'Blocked. Allow them in your browser settings.',
            _ => 'New messages, and reminders for notes, events, prayer and reading',
          },
          value: push == PushStatus.on,
          onChanged: push == PushStatus.off || push == PushStatus.on
              ? (on) => _setPush(context, ref, on)
              : null,
        ),
      if (change.canStayConnected)
        SwitchRow(
          title: 'Stay connected',
          about: 'Messages arrive at once, also while Twofold is closed. '
              'Android shows a silent notification for it.',
          value: settings.stayConnected,
          onChanged: change.setStayConnected,
        ),
      if (settings.batterySaved)
        SettingsRow(
          title: 'Battery saving may delay messages',
          about: 'Turn it off for Twofold',
          onTap: change.askForExemption,
        ),
      if (settings.stayConnected || push == PushStatus.on)
        SwitchRow(
          title: 'Show message text',
          about: 'Otherwise notifications only say “New message”',
          value: settings.showText,
          onChanged: (on) => _setForPush(ref, () => change.setShowText(on)),
        ),
      SwitchRow(
        title: 'Notes',
        about: "When you're given a task or get a reply to your comment",
        value: settings.notes,
        onChanged: (on) => _setForPush(ref, () => change.setNotes(on)),
      ),
      SwitchRow(
        title: 'From ${partner ?? 'your partner'}',
        about: 'New prayers and events, and “thinking of you”',
        value: settings.news,
        onChanged: (on) => _setForPush(ref, () => change.setNews(on)),
      ),
      if (ref.watch(remindersAvailableProvider))
        SwitchRow(
          title: 'Question of the day',
          about: 'Each morning at 9',
          value: settings.prompts,
          onChanged: (on) {
            final question = ref.read(dailyQuestionProvider.notifier);
            _setForPush(ref, () async {
              await change.setPrompts(on);
              await question.syncReminder();
            });
          },
        ),
    ]);
  }
}
