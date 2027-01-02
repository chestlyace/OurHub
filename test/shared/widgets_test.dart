import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/confirm.dart';
import 'package:ourhub/shared/widgets/glass_nav_bar.dart';
import 'package:ourhub/shared/widgets/confirmation_row.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/reveal.dart';

void main() {
  late List<Object?> felt;

  setUp(() {
    felt = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
  });

  Widget app(Widget child, {bool still = false}) => ProviderScope(
        overrides: [currentPartnerProvider.overrideWithValue(null)],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Scaffold(body: Center(child: child)),
          ),
        ),
      );

  double scale(WidgetTester tester, [Type within = Scaffold]) => tester
      .widget<ScaleTransition>(find
          .descendant(
              of: find.byType(within), matching: find.byType(ScaleTransition))
          .first)
      .scale
      .value;

  testWidgets('a button gives way under the finger, unless less motion is on',
      (tester) async {
    for (final still in [false, true]) {
      await tester.pumpWidget(app(
          NeuButton(onTap: () {}, label: 'Go', child: const Icon(Icons.add)),
          still: still));
      final finger =
          await tester.startGesture(tester.getCenter(find.byType(NeuButton)));
      // The first wait is for the finger to be more than the start of a scroll.
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 150));
      expect(scale(tester), still ? 1 : 0.97);
      await finger.up();
      await tester.pumpAndSettle();
      expect(scale(tester), 1);
    }
  });

  testWidgets('a quick tap acts at once and still shows', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app(ListView(children: [
      NeuButton(onTap: () => taps++, label: 'Go', child: const Icon(Icons.add)),
    ])));
    await tester.tap(find.byType(NeuButton));
    expect(taps, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(scale(tester, NeuButton), lessThan(1));
    await tester.pumpAndSettle();
    expect(scale(tester, NeuButton), 1);
  });

  testWidgets("Flutter's own buttons give way too", (tester) async {
    for (final button in [
      TextButton(onPressed: () {}, child: const Text('Go')),
      FilledButton(onPressed: () {}, child: const Text('Go')),
      FilledButton(
          style: dangerousStyle, onPressed: () {}, child: const Text('Go')),
      IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
    ]) {
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.current, home: Scaffold(body: Center(child: button))));
      await tester.pumpAndSettle();
      final finger =
          await tester.startGesture(tester.getCenter(find.byWidget(button)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 150));
      expect(scale(tester, button.runtimeType), closeTo(0.97, 0.001));
      await finger.up();
      await tester.pumpAndSettle();
      expect(scale(tester, button.runtimeType), 1);
    }
  });

  testWidgets('no page takes longer than 300 ms to open', (tester) async {
    for (final platform in TargetPlatform.values) {
      final builder = AppTheme.current.pageTransitionsTheme.builders[platform];
      if (platform == TargetPlatform.fuchsia) continue;
      for (final time in [
        builder!.transitionDuration,
        builder.reverseTransitionDuration,
      ]) {
        expect(time, lessThan(const Duration(milliseconds: 300)));
      }
    }
  });

  testWidgets('buttons, ticks and switches are named and big enough',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(Column(children: [
      NeuButton(onTap: () {}, label: 'Previous month', size: 40),
      NeuToggle(value: true, onChanged: (_) {}, label: 'Reminder'),
      ConfirmationRow(
          mineDone: true, partnerDone: false, onToggle: () {}, about: 'Rest'),
    ])));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    expect(
        tester.getSemantics(find.bySemanticsLabel('Reminder')),
        matchesSemantics(
          label: 'Reminder',
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
        ));
    expect(find.bySemanticsLabel('You, Rest'), findsOneWidget);
    expect(find.bySemanticsLabel('Partner, Rest: not yet'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('says so, and can be felt, when both are done', (tester) async {
    Future<void> show({required bool mine, required bool partner}) =>
        tester.pumpWidget(app(ConfirmationRow(
            mineDone: mine, partnerDone: partner, onToggle: () {})));
    await show(mine: true, partner: false);
    expect(find.text('Together'), findsNothing);
    await show(mine: true, partner: true);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Together'), findsOneWidget);
    expect(felt, [
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.mediumImpact',
    ]);
    await show(mine: false, partner: true);
    await tester.pumpAndSettle();
    expect(find.text('Together'), findsNothing);
  });

  testWidgets('ticks work with less motion', (tester) async {
    for (final done in [false, true]) {
      await tester.pumpWidget(app(
          ConfirmationRow(mineDone: done, partnerDone: true, onToggle: () {}),
          still: true));
      await tester.pumpAndSettle();
    }
    expect(find.text('Together'), findsOneWidget);
  });

  testWidgets('what was closed is not built', (tester) async {
    Widget reveal(bool open) =>
        app(Reveal(open: open, child: const Text('inside')));
    await tester.pumpWidget(reveal(false));
    expect(find.text('inside'), findsNothing);
    await tester.pumpWidget(reveal(true));
    await tester.pump(const Duration(milliseconds: 100));
    final halfway = tester.getSize(find.byType(Reveal)).height;
    await tester.pumpAndSettle();
    expect(halfway, inExclusiveRange(0, tester.getSize(find.byType(Reveal)).height));
    await tester.pumpWidget(reveal(false));
    await tester.pumpAndSettle();
    expect(find.text('inside'), findsNothing);
  });

  testWidgets('a row that is removed closes before it goes', (tester) async {
    Widget list(List<int> items) => app(CustomScrollView(slivers: [
          SliverItems<int>(
            items: items,
            idOf: (n) => n,
            itemBuilder: (_, n) => SizedBox(height: 50, child: Text('row $n')),
          ),
        ]));
    await tester.pumpWidget(list([1, 2, 3]));
    await tester.pumpWidget(list([1, 3, 4]));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('row 2'), findsOneWidget);
    expect(tester.getTopLeft(find.text('row 3')).dy,
        inExclusiveRange(50, 100));
    await tester.pumpAndSettle();
    expect(find.text('row 2'), findsNothing);
    expect(tester.getTopLeft(find.text('row 3')).dy, 50);
    expect(find.text('row 4'), findsOneWidget);
  });

  testWidgets('the tabs at the side are in the middle of the highlight',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: GlassNavBar(
            selected: HomeTab.journal,
            onTap: (_) {},
            axis: Axis.vertical,
          ),
          ),
        ),
      ),
    ));
    final middle = tester.getCenter(find.byType(GlassNavBar)).dx;
    for (final name in ['Today', 'Journal', 'Spiritual']) {
      expect(tester.getCenter(find.text(name)).dx, closeTo(middle, 1));
    }
  });
}
