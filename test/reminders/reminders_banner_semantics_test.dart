// QC F1: when the permission banner appears above the reminders list, the
// reminder card's semantics node must move with the painted card.
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/reminders/models/reminder.dart';
import 'package:eddy/features/reminders/providers/reminder_permission_provider.dart';
import 'package:eddy/features/reminders/providers/reminders_provider.dart';
import 'package:eddy/features/reminders/screens/reminders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reminder_permission_test.dart' show FakePlatform, MemoryPrefs;

/// Global rect of a semantics node in logical pixels (its rect through every
/// parent transform; the root transform scales to physical pixels).
Rect globalSemanticsRect(SemanticsNode node, double dpr) {
  var rect = node.rect;
  SemanticsNode? n = node;
  while (n != null) {
    if (n.transform != null) {
      rect = MatrixUtils.transformRect(n.transform!, rect);
    }
    n = n.parent;
  }
  return Rect.fromLTRB(
      rect.left / dpr, rect.top / dpr, rect.right / dpr, rect.bottom / dpr);
}

/// In-memory reminders (no Hive, no notifications plugin).
class FakeRemindersNotifier extends StateNotifier<List<Reminder>>
    implements RemindersNotifier {
  FakeRemindersNotifier(super.state);

  @override
  Future<void> add(Reminder reminder) async => state = [...state, reminder];

  @override
  Future<void> update(Reminder reminder) async => state = [
        for (final r in state) r.id == reminder.id ? reminder : r,
      ];

  @override
  Future<void> toggle(String id) async {
    final reminder = state.firstWhere((r) => r.id == id);
    await update(reminder.copyWith(enabled: !reminder.enabled));
  }

  @override
  Future<void> remove(String id) async =>
      state = state.where((r) => r.id != id).toList();

  @override
  void commitBackup(String id) {}

  @override
  Future<void> restore(Reminder r) => add(r);

  @override
  Future<void> rescheduleAll() async {}
}

void main() {
  testWidgets('denied permission leaves the last switch independently tappable',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        reminderPermissionPlatformProvider
            .overrideWithValue(FakePlatform(notifications: false)),
        reminderPrefsProvider.overrideWithValue(MemoryPrefs()),
        reminderAnalyticsProvider.overrideWithValue((_, __) {}),
        remindersProvider.overrideWith((ref) => FakeRemindersNotifier(const [
              Reminder(
                  id: 'r',
                  title: 'FQC',
                  hour: 10,
                  minute: 25,
                  weekdays: [2, 4, 6, 7]),
            ])),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: const [ColorTokens.light]),
        home: Builder(
            builder: (context) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: const TextScaler.linear(2),
                      disableAnimations: true),
                  child: const Padding(
                    padding: EdgeInsets.only(top: 44, bottom: 112),
                    child: RemindersScreen(),
                  ),
                )),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Turn on'), 150);
    final toggle = find.byType(Switch);
    final fab = find.byType(FloatingActionButton);
    await tester.scrollUntilVisible(toggle, 150);
    await tester.pumpAndSettle();
    final rect = tester.getRect(toggle);
    expect(rect.shortestSide, greaterThanOrEqualTo(48));
    expect(rect.bottom, lessThan(tester.getRect(fab).top));
    await tester.tapAt(rect.bottomCenter - const Offset(0, 4));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.text('Turn on', skipOffstage: false), findsNothing);
    expect(find.text('New reminder'), findsNothing);
  });

  testWidgets(
      'card semantics follow the card when the banner appears after the '
      'edit sheet closes (QC F1)', (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final platform = FakePlatform(exact: false);
    final prefs = MemoryPrefs()
      ..dismissed = DateTime.now().add(const Duration(days: 7));
    final container = ProviderContainer(overrides: [
      reminderPermissionPlatformProvider.overrideWithValue(platform),
      reminderPrefsProvider.overrideWithValue(prefs),
      reminderAnalyticsProvider.overrideWithValue((_, __) {}),
      reminderRescheduleProvider.overrideWithValue(() async {}),
      remindersProvider.overrideWith((ref) => FakeRemindersNotifier(const [
            Reminder(id: 'r1', title: 'Drink water', hour: 6, minute: 25),
          ])),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(extensions: const [ColorTokens.light]),
        home: const RemindersScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Reminders might arrive late'), findsNothing);

    // QC steps: open the card's edit sheet and save.
    await tester.tap(find.text('Drink water'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Save changes'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Reminders might arrive late'), findsOneWidget);

    final card = find.text('Drink water');
    final painted = tester.getRect(card);
    final sem = globalSemanticsRect(tester.getSemantics(card), 2.625);
    final banner = globalSemanticsRect(
        tester.getSemantics(find.text('Reminders might arrive late')), 2.625);
    expect(sem.top, closeTo(painted.top, 40),
        reason: 'semantics rect $sem vs painted $painted');
    expect(sem.overlaps(banner), isFalse,
        reason: 'card node $sem overlaps banner node $banner');
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('card semantics follow the card when the banner appears',
      (tester) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final platform = FakePlatform(exact: false);
    final prefs = MemoryPrefs()
      ..dismissed = DateTime.now().add(const Duration(days: 7));
    final container = ProviderContainer(overrides: [
      reminderPermissionPlatformProvider.overrideWithValue(platform),
      reminderPrefsProvider.overrideWithValue(prefs),
      reminderAnalyticsProvider.overrideWithValue((_, __) {}),
      reminderRescheduleProvider.overrideWithValue(() async {}),
      remindersProvider.overrideWith((ref) => FakeRemindersNotifier(const [
            Reminder(id: 'r1', title: 'Drink water', hour: 6, minute: 25),
          ])),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(extensions: const [ColorTokens.light]),
        home: const RemindersScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    // "Not now" is active: no banner yet.
    expect(find.text('Reminders might arrive late'), findsNothing);
    final card = find.text('Drink water');
    final before = tester.getRect(card);

    // Saving an edit clears "Not now": the banner is inserted above the list.
    await tester.runAsync(() => container
        .read(reminderPermissionProvider.notifier)
        .onReminderSaved(enabled: true));
    await tester.pumpAndSettle();
    expect(find.text('Reminders might arrive late'), findsOneWidget);

    final painted = tester.getRect(card);
    expect(painted.top, greaterThan(before.top + 50),
        reason: 'the card is pushed down by the banner');

    final sem = globalSemanticsRect(tester.getSemantics(card), 2.625);
    final banner = globalSemanticsRect(
        tester.getSemantics(find.text('Reminders might arrive late')), 2.625);
    expect(sem.top, closeTo(painted.top, 40),
        reason: 'semantics rect $sem vs painted $painted');
    expect(sem.overlaps(banner), isFalse,
        reason: 'card node $sem overlaps banner node $banner');
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
