import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/features/journal/domain/journal_entry.dart';
import 'package:ourhub/features/journal/presentation/widgets/journal_entry_card.dart';

void main() {
  // Run with TZ=America/New_York too: in Lagos the old GMT+1 bug is invisible.
  testWidgets("shows the time in the device's own time zone", (tester) async {
    final now = DateTime.now();
    final written = DateTime(now.year, now.month, now.day, 0, 5);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: JournalEntryCard(
            currentUserId: 1,
            entry: JournalEntry(
              id: 1,
              coupleId: 1,
              authorId: 1,
              text: 'Hello',
              createdAt: written.toUtc(),
            ),
          ),
        ),
      ),
    ));
    expect(find.text('00:05'), findsOneWidget);
  });
}
