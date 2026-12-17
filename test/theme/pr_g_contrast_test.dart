// PR G: regression tests for all 5 contrast areas (light & dark, worst
// gradient/alpha-composited backing, 1x & 2x text scale overflow sanity).
import 'dart:async';
import 'dart:io';

import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/journal/providers/drive_backup_provider.dart';
import 'package:eddy/features/journal/screens/journal_screen.dart';
import 'package:eddy/features/journal/services/drive_backup_service.dart';
import 'package:eddy/features/regulate/models/contraction.dart';
import 'package:eddy/features/regulate/screens/labour_breathing_screen.dart';
import 'package:eddy/features/regulate/screens/physiological_sigh_screen.dart';
import 'package:eddy/features/regulate/screens/regulate_screen.dart';
import 'package:eddy/features/regulate/services/contraction_store.dart';
import 'package:eddy/features/reminders/models/reminder.dart';
import 'package:eddy/features/reminders/providers/reminder_permission_provider.dart';
import 'package:eddy/features/reminders/providers/reminders_provider.dart';
import 'package:eddy/features/reminders/screens/reminders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import '../labour/labour_layout_test.dart' show MemoryContractionStore;
import '../proportional_font.dart';
import '../reminders/reminder_permission_test.dart' show FakePlatform, MemoryPrefs;
import '../reminders/reminders_banner_semantics_test.dart'
    show FakeRemindersNotifier;
import 'contrast_test.dart' show contrast;

class _StubDriveService extends DriveBackupService {
  @override
  Future<bool> signInSilently() => Completer<bool>().future;
  @override
  bool get isSignedIn => false;
}

class _StubDrive extends DriveBackupNotifier {
  _StubDrive() : super(_StubDriveService()) {
    state = DriveSignInStatus.signedIn;
  }
}

class _StubRestore extends RestoreNotifier {
  _StubRestore(Ref ref) : super(_StubDriveService(), ref) {
    state = RestoreStatus.done;
  }
  @override
  Future<void> checkAndRestore() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('eddy_pr_g_contrast');
    Hive.init(hiveDir.path);
    await loadProportionalFont();
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Future<void> pumpThemed(
    WidgetTester tester, {
    required Brightness brightness,
    required double scale,
    required Widget home,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625; // ~411x914dp
    addTearDown(tester.view.reset);

    final theme = brightness == Brightness.dark ? AppTheme.dark : AppTheme.light;
    await tester.pumpWidget(ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: home,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final brightness in Brightness.values) {
    final c =
        brightness == Brightness.dark ? ColorTokens.dark : ColorTokens.light;
    final mode = brightness.name;

    for (final scale in [1.0, 2.0]) {
      testWidgets(
          '1. Physiological Sigh subtitle contrast & layout ($mode, ${scale}x)',
          (tester) async {
        await pumpThemed(
          tester,
          brightness: brightness,
          scale: scale,
          home: const PhysiologicalSighScreen(),
        );
        expect(tester.takeException(), isNull);

        const copy = 'Fastest-acting technique for acute dysregulation';
        final text = tester.widget<Text>(find.text(copy));
        final fg = text.style!.color!;
        expect(fg, c.textSecondary);

        final glowBg =
            Color.alphaBlend(c.regulate.withValues(alpha: 0.08), c.background);
        expect(contrast(fg, c.background), greaterThanOrEqualTo(4.5));
        expect(contrast(fg, glowBg), greaterThanOrEqualTo(4.5));

        await tester.pumpWidget(const SizedBox());
      });

      testWidgets(
          '2. Regulate Sigh, Box & Grounding cards contrast & layout ($mode, ${scale}x)',
          (tester) async {
        await pumpThemed(
          tester,
          brightness: brightness,
          scale: scale,
          home: const RegulateScreen(),
        );
        expect(tester.takeException(), isNull);

        for (final cardCopy in [
          (
            sub: 'Fastest relief for acute spikes',
            desc:
                'Double inhale through nose, long exhale. Offloads CO₂ faster than any other breath pattern.',
          ),
          (
            sub: 'Steady, rhythmic reset',
            desc:
                'Inhale 4 · hold 4 · exhale 4 · hold 4. Used by special forces to stay calm under pressure.',
          ),
          (
            sub: 'Anchor to the present moment',
            desc:
                '5 things you see · 4 hear · 3 touch · 2 smell · 1 taste. Breaks dissociation fast.',
          ),
        ]) {
          final subFinder = find.text(cardCopy.sub);
          await tester.scrollUntilVisible(subFinder, 150);
          await tester.pump();
          expect(tester.takeException(), isNull);

          final subText = tester.widget<Text>(subFinder);
          final descText = tester.widget<Text>(find.text(cardCopy.desc));
          final subFg = subText.style!.color!;
          final descFg = descText.style!.color!;
          expect(subFg, c.regulateText);
          expect(descFg, c.textSecondary);

          void checkGradientStops(BoxDecoration decoration) {
            final gradient = decoration.gradient!;
            expect(gradient.colors, hasLength(2));
            for (final stop in gradient.colors) {
              expect(stop.a, 1.0);
              expect(contrast(subFg, stop), greaterThanOrEqualTo(4.5));
              expect(contrast(descFg, stop), greaterThanOrEqualTo(4.5));
            }
          }

          final cardFinder = find
              .ancestor(of: subFinder, matching: find.byType(AnimatedContainer))
              .first;
          checkGradientStops(
            tester.widget<AnimatedContainer>(cardFinder).decoration!
                as BoxDecoration,
          );

          final gesture = await tester.press(subFinder);
          await tester.pump();
          expect(tester.takeException(), isNull);
          checkGradientStops(
            tester.widget<AnimatedContainer>(cardFinder).decoration!
                as BoxDecoration,
          );
          await gesture.cancel();
          await tester.pump();
        }

        await tester.pumpWidget(const SizedBox());
      });

      testWidgets(
          '2b. Labour Breathing card contrast & layout ($mode, ${scale}x)',
          (tester) async {
        await pumpThemed(
          tester,
          brightness: brightness,
          scale: scale,
          home: const RegulateScreen(),
        );
        expect(tester.takeException(), isNull);

        final subFinder = find.text('Breathe through every stage');
        final descFinder = find.text(
            'Guided rhythms from early labour to pushing, plus a contraction timer.');
        final tagFinder = find.text('5 TECHNIQUES');

        await tester.scrollUntilVisible(descFinder, 150);
        await tester.pump();
        expect(tester.takeException(), isNull);

        final subFg = tester.widget<Text>(subFinder).style!.color!;
        final descFg = tester.widget<Text>(descFinder).style!.color!;
        final tagFg = tester.widget<Text>(tagFinder).style!.color!;
        expect(subFg, c.labourText);
        expect(descFg, c.textSecondary);
        expect(tagFg, c.labourText);

        final cardFinder = find
            .ancestor(of: subFinder, matching: find.byType(AnimatedContainer))
            .first;
        final pillFinder = find
            .ancestor(of: tagFinder, matching: find.byType(Container))
            .first;

        void checkCardAndPill() {
          final cardDeco = tester
              .widget<AnimatedContainer>(cardFinder)
              .decoration! as BoxDecoration;
          final gradient = cardDeco.gradient!;
          expect(gradient.colors, hasLength(2));

          final pillDeco =
              tester.widget<Container>(pillFinder).decoration! as BoxDecoration;
          final pillFill = pillDeco.color ?? Colors.transparent;

          for (final stop in gradient.colors) {
            expect(stop.a, 1.0);
            expect(contrast(subFg, stop), greaterThanOrEqualTo(4.5));
            expect(contrast(descFg, stop), greaterThanOrEqualTo(4.5));

            final effectivePillBg = Color.alphaBlend(pillFill, stop);
            expect(effectivePillBg.a, 1.0);
            expect(contrast(tagFg, effectivePillBg), greaterThanOrEqualTo(4.5));
          }
        }

        checkCardAndPill();

        final gesture = await tester.press(subFinder);
        await tester.pump();
        expect(tester.takeException(), isNull);
        checkCardAndPill();
        await gesture.cancel();
        await tester.pump();

        await tester.pumpWidget(const SizedBox());
      });

      testWidgets(
          '3. Labour contraction history duration & average contrast & layout ($mode, ${scale}x)',
          (tester) async {
        final store = MemoryContractionStore(ContractionLog(items: [
          Contraction(
            start: DateTime(2026, 12, 17, 12, 15),
            duration: const Duration(seconds: 50),
          ),
        ]));
        await pumpThemed(
          tester,
          brightness: brightness,
          scale: scale,
          overrides: [contractionStoreProvider.overrideWithValue(store)],
          home: const LabourBreathingScreen(),
        );
        expect(tester.takeException(), isNull);

        final avgText = tester.widget<Text>(find.text('avg 0:50'));
        final durLabel = tester.widget<Text>(find.text('duration'));
        final rowClock = tester.widget<Text>(find.text('12:15').first);
        final rowLasted = tester.widget<Text>(find.text('lasted 0:50').first);

        final card = tester.widget<Container>(find
            .ancestor(of: find.text('avg 0:50'), matching: find.byType(Container))
            .first);
        final gradient = (card.decoration! as BoxDecoration).gradient!;
        expect(gradient.colors, hasLength(2));

        for (final w in [avgText, durLabel, rowClock, rowLasted]) {
          final fg = w.style!.color!;
          for (final bg in gradient.colors) {
            expect(bg.a, 1.0);
            expect(contrast(fg, bg), greaterThanOrEqualTo(4.5));
          }
        }

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });

      testWidgets(
          '4. Journal header lock pill contrast & layout ($mode, ${scale}x)',
          (tester) async {
        await pumpThemed(
          tester,
          brightness: brightness,
          scale: scale,
          overrides: [
            driveBackupProvider.overrideWith((ref) => _StubDrive()),
            restoreProvider.overrideWith((ref) => _StubRestore(ref)),
          ],
          home: const JournalScreen(),
        );
        expect(tester.takeException(), isNull);

        final pillText = tester.widget<Text>(find.text('App lock: Off'));
        expect(pillText.style!.color, c.textSecondary);
        expect(contrast(pillText.style!.color!, c.surfaceElevated),
            greaterThanOrEqualTo(4.5));

        final lockedFill =
            Color.alphaBlend(c.journal.withValues(alpha: 0.15), c.background);
        expect(contrast(c.journalText, lockedFill), greaterThanOrEqualTo(4.5));

        await tester.pumpWidget(const SizedBox());
      });

      testWidgets(
          '5. Reminders card summary & Edit REPEAT label contrast & layout ($mode, ${scale}x)',
          (tester) async {
        const sample = Reminder(
          id: 'r1',
          title: 'Water',
          hour: 6,
          minute: 10,
          weekdays: [1, 4],
        );
        await pumpThemed(
          tester,
          brightness: brightness,
          scale: scale,
          overrides: [
            reminderPermissionPlatformProvider
                .overrideWithValue(FakePlatform(exact: true)),
            reminderPrefsProvider.overrideWithValue(MemoryPrefs()),
            reminderAnalyticsProvider.overrideWithValue((_, __) {}),
            reminderRescheduleProvider.overrideWithValue(() async {}),
            remindersProvider
                .overrideWith((ref) => FakeRemindersNotifier(const [sample])),
          ],
          home: const RemindersScreen(),
        );
        expect(tester.takeException(), isNull);

        final summaryText =
            tester.widget<Text>(find.text('6:10 AM · Mon · Thu'));
        expect(summaryText.style!.color, c.textSecondary);
        expect(
            contrast(summaryText.style!.color!, c.surface),
            greaterThanOrEqualTo(4.5));

        await tester.ensureVisible(find.text('Water'));
        await tester.pump();
        await tester.tap(find.text('Water'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final repeatText = tester.widget<Text>(find.text('REPEAT'));
        expect(repeatText.style!.color, c.textSecondary);
        expect(
            contrast(repeatText.style!.color!, c.surface),
            greaterThanOrEqualTo(4.5));

        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
