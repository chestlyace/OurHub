import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/live_notifier.dart';
import '../../../core/services/push_reminders.dart';
import '../../../core/services/reminder_service.dart';
import '../../../routing/app_lock.dart';
import '../../journal/data/chat_providers.dart';
import '../../notes/data/notes_providers.dart';
import '../data/auth_repository.dart';
import '../data/couple_repository.dart';
import '../../../shared/widgets/confirm.dart';

/// Asks, and then signs this device out.
Future<void> logOut(BuildContext context, WidgetRef ref) async {
  // A store that doesn't open must not keep anyone signed in.
  final unsent =
      await ref.read(chatStoreProvider).unsentCount().catchError((_) => 0);
  if (!context.mounted) return;
  final notes = await ref
          .read(notesSyncProvider)
          ?.store
          .unsentCount()
          .catchError((_) => 0) ??
      0;
  if (!context.mounted) return;
  final agreed = await confirm(
    context,
    title: 'Log out?',
    text: [
      'You need your email and password to sign in again.',
      if (unsent == 1) 'One message has not been sent yet and will be lost.',
      if (unsent > 1)
        '$unsent messages have not been sent yet and will be lost.',
      if (notes > 0)
        'Your latest changes to the notes have not been sent yet and will be lost.',
    ].join(' '),
    action: 'Log out',
  );
  if (agreed && context.mounted) await signOut(ref);
}

/// Removes what this device kept of a couple that the user is no longer in.
Future<void> forgetCouple(WidgetRef ref) async {
  ref.read(appLockProvider).signedOut();
  ref.read(reminderServiceProvider).cancelAll();
  final store = ref.read(chatStoreProvider);
  await ref.read(coupleRepositoryProvider).forgetDevice();
  await forgetSaved();
  await store.clear().catchError((Object e) => debugPrint('$e'));
}

/// Ends the session here and removes what this device kept of it.
Future<void> signOut(WidgetRef ref) async {
  // The screen is gone before this is done.
  final store = ref.read(chatStoreProvider);
  final couples = ref.read(coupleRepositoryProvider);
  final auth = ref.read(authStateProvider.notifier);
  final repo = ref.read(authRepositoryProvider);
  if (ref.read(pushRemindersProvider) == PushStatus.on) {
    try {
      await ref
          .read(pushRemindersProvider.notifier)
          .disable()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // The browser has unsubscribed already; the server notices by itself.
    }
  }
  await repo.logout();
  await couples.forgetDevice();
  await auth.refresh();
  await store.clear().catchError((Object e) => debugPrint('$e'));
}
