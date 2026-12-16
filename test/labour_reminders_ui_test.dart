import 'dart:async';

import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/journal/providers/drive_backup_provider.dart';
import 'package:eddy/features/journal/services/drive_backup_service.dart';
import 'package:eddy/features/regulate/screens/labour_breathing_screen.dart';
import 'package:eddy/features/reminders/models/reminder.dart';
import 'package:eddy/features/reminders/providers/reminder_permission_provider.dart';
import 'package:eddy/features/reminders/providers/reminders_provider.dart';
import 'package:eddy/features/reminders/screens/reminders_screen.dart';
import 'package:eddy/features/reminders/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'proportional_font.dart';
import 'labour/labour_layout_test.dart' as labour;
import 'reminders/reminder_permission_test.dart' show FakePlatform, MemoryPrefs;

class _Drive extends DriveBackupService {
  final writes = <List<dynamic>>[];
  @override
  Future<void> backupReminders(List<dynamic> reminders) async {
    writes.add(reminders);
  }
}

class _Alarms implements NotificationService {
  final events = <String>[];
  Completer<void>? pendingCancel;
  @override
  Future<void> cancel(Reminder r) async {
    events.add('cancel ${r.id}');
    await pendingCancel?.future;
  }

  @override
  Future<void> schedule(Reminder r) async =>
      events.add('schedule ${r.id} ${r.enabled}');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _contrast(Color ink, Color fill) {
  final values = [ink.computeLuminance(), fill.computeLuminance()]..sort();
  expect((values.last + .05) / (values.first + .05), greaterThanOrEqualTo(4.5));
}

void _checkWords(WidgetTester tester, String label) {
  final paragraph =
      tester.renderObject<RenderParagraph>(find.text(label).first);
  for (final word in RegExp(r'\S+').allMatches(label)) {
    final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: word.start, extentOffset: word.end));
    expect(boxes, hasLength(1), reason: label);
    expect(boxes.single.right, lessThanOrEqualTo(paragraph.size.width + 1));
    expect(boxes.single.bottom, lessThanOrEqualTo(paragraph.size.height + 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Box box;
  const first = Reminder(
      id: 'a',
      title: 'Water',
      hour: 6,
      minute: 10,
      weekdays: [1, 4],
      loud: false);
  const second =
      Reminder(id: 'b', title: 'Walk', hour: 9, minute: 20, enabled: false);
  setUpAll(() async {
    box = await Hive.openBox('reminders', bytes: Uint8List(0));
    await loadProportionalFont();
  });
  tearDownAll(() async {
    await Hive.close();
  });
  setUp(() async {
    await box.clear();
    for (final r in [first, second]) {
      await box.put(r.id, r.toJsonString());
    }
  });

  test('Undo waits for in-flight cancellation but restores Hive immediately',
      () async {
    final alarms = _Alarms()..pendingCancel = Completer<void>();
    final drive = _Drive();
    final container = ProviderContainer(overrides: [
      driveBackupServiceProvider.overrideWithValue(drive),
      remindersProvider
          .overrideWith((ref) => RemindersNotifier(ref, notifications: alarms)),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(remindersProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    alarms.events.clear();
    final removal = notifier.remove(first.id);
    final undo = notifier.restore(first);
    await Future<void>.delayed(Duration.zero);
    expect(box.get(first.id), first.toJsonString());
    expect(alarms.events, ['cancel a']);
    alarms.pendingCancel!.complete();
    await Future.wait([removal, undo]);
    expect(alarms.events, ['cancel a', 'schedule a true']);
    expect(drive.writes, isEmpty);
  });

  for (final brightness in Brightness.values) {
    final c =
        brightness == Brightness.dark ? ColorTokens.dark : ColorTokens.light;
    for (final scale in [1.0, 2.0]) {
      testWidgets('independent labour controls $brightness $scale',
          (tester) async {
        final store = labour.MemoryContractionStore();
        await labour.pumpLabour(tester, store,
            scale: scale,
            brightness: brightness,
            fontFamily: "PlusJakartaSans",
            reduceMotion: scale == 2);
        final timer = find.byKey(labourTimerButtonKey);
        final height = tester.getSize(timer).height;
        expect(height, greaterThanOrEqualTo(56));
        _checkWords(tester, labourTimerEmptyHint);
        _checkWords(tester, 'Contraction starts');
        await labour.tapVisible(tester, timer);
        _checkWords(tester, 'Contraction ends');
        expect(tester.getSize(timer).height, height);
        await labour.tapVisible(tester, find.text('TAP'));
        _checkWords(tester, 'End breathing');
        expect(
            tester
                .getSize(find.widgetWithText(TextButton, 'End breathing'))
                .height,
            greaterThanOrEqualTo(48));
        await labour.tapVisible(tester, find.text('End breathing'));
        expect(store.log.activeStart, isNotNull);
        expect(find.text('TAP'), findsOneWidget);
        _contrast(c.labourText, c.labourSubtle);
        _contrast(c.onLabour, c.labour);
        final card = tester.widget<Container>(find
            .ancestor(of: timer, matching: find.byType(Container))
            .first);
        final gradient = (card.decoration! as BoxDecoration).gradient!;
        for (final fill in gradient.colors) {
          expect(fill.a, 1);
          _contrast(c.labourText, fill);
          _contrast(c.textSecondary, fill);
        }
        _contrast(c.textSecondary, c.background);
        await labour.unmount(tester);
      });

      testWidgets(
          'edit delete, undo, consecutive swipes and timeout $brightness $scale',
          (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final drive = _Drive();
        final alarms = _Alarms();
        final platform = FakePlatform();
        final container = ProviderContainer(overrides: [
          driveBackupServiceProvider.overrideWithValue(drive),
          reminderPermissionPlatformProvider.overrideWithValue(platform),
          reminderPrefsProvider.overrideWithValue(MemoryPrefs()),
          reminderAnalyticsProvider.overrideWithValue((_, __) {}),
          reminderRescheduleProvider.overrideWithValue(() async {}),
          remindersProvider.overrideWith(
              (ref) => RemindersNotifier(ref, notifications: alarms)),
        ]);
        addTearDown(container.dispose);
        await tester.pumpWidget(UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: ThemeData(
                  brightness: brightness,
                  extensions: [c],
                  fontFamily: 'PlusJakartaSans'),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: scale == 2),
                  child: child!),
              home: const RemindersScreen(),
            )));
        await tester.pumpAndSettle();
        final snapshot = container.read(remindersProvider).first;
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          await tester.tap(f);
          await tester.pumpAndSettle();
        }

        await tap(find.byType(FloatingActionButton));
        expect(find.text('Delete reminder'), findsNothing);
        Navigator.pop(tester.element(find.text('New reminder')));
        await tester.pumpAndSettle();
        await tap(find.text('Water'));
        final timeRow = find
            .ancestor(of: find.text('Change'), matching: find.byType(Wrap))
            .first;
        expect(tester.widget<Wrap>(timeRow).spacing, 12);
        await tester.enterText(find.byType(TextField), 'Unsaved');
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        _checkWords(tester, 'Delete reminder');
        expect(
            tester
                .getSize(find.widgetWithText(TextButton, 'Delete reminder'))
                .height,
            greaterThanOrEqualTo(48));
        await tap(find.text('Delete reminder'));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(box.containsKey('a'), isFalse);
        expect(alarms.events.last, 'cancel a');
        expect(platform.prompts, 0);
        expect(find.text('Deleted "Water"'), findsOneWidget);
        _checkWords(tester, 'Undo');
        expect(tester.getSize(find.byType(SnackBarAction)).height,
            greaterThanOrEqualTo(48));
        _contrast(c.destructive, c.surface);
        _contrast(c.textPrimary, c.surfaceElevated);
        _contrast(c.remindersText, c.surfaceElevated);
        await tap(find.text('Undo'));
        await container.read(remindersProvider.notifier).restore(snapshot);
        expect(container.read(remindersProvider).first, same(snapshot));
        expect(container.read(remindersProvider), hasLength(2));
        expect(box.get('a'), first.toJsonString());
        expect(alarms.events.last, 'schedule a true');
        expect(drive.writes, isEmpty);
        Future<void> swipe() async {
          await tester.drag(
              find.byType(Dismissible).first, const Offset(-320, 0));
          await tester.pumpAndSettle();
        }

        await swipe();
        expect(drive.writes, isEmpty);
        await swipe();
        expect(find.text('Deleted "Walk"'), findsOneWidget);
        expect(drive.writes.single, isEmpty);
        await tap(find.text('Undo'));
        expect(alarms.events.last, 'schedule b false');
        expect(drive.writes.last, [second.toJson()]);
        expect(box.keys, ['b']);
        await swipe();
        await tester.pump(const Duration(seconds: 4));
        expect(find.text('Undo'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(drive.writes.last, isEmpty);
        expect(box.isEmpty, isTrue);
      });
    }
  }
}
