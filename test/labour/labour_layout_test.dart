// P0-7: Labour screen layout stability, empty state, Clear and resume.
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/regulate/models/contraction.dart';
import 'package:eddy/features/regulate/screens/labour_breathing_screen.dart';
import 'package:eddy/features/regulate/services/contraction_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryContractionStore implements ContractionStore {
  ContractionLog log;
  int writes = 0;
  MemoryContractionStore([this.log = ContractionLog.empty]);

  @override
  Future<ContractionLoadResult> load(DateTime now) async {
    final r = ContractionRules.normalize(log, now);
    log = r.log;
    return r;
  }

  @override
  Future<void> saveActive(DateTime start) async {
    writes++;
    log = ContractionLog(items: log.items, activeStart: start);
  }

  @override
  Future<void> saveStopped(List<Contraction> items) async {
    writes++;
    log = ContractionLog(items: items);
  }

  @override
  Future<void> clear() async {
    writes++;
    log = ContractionLog.empty;
  }
}

const _techniqueNames = [
  'Slow Breathing',
  'Cleansing Breath',
  'Surge Breathing',
  'Butterfly Breathing',
  'J-Breath',
];

Future<void> pumpLabour(WidgetTester tester, MemoryContractionStore store,
    {double scale = 1.0,
    Brightness brightness = Brightness.light,
    bool? reduceMotion,
    String? fontFamily}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [contractionStoreProvider.overrideWithValue(store)],
    child: MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        fontFamily: fontFamily,
        extensions: [
          brightness == Brightness.dark ? ColorTokens.dark : ColorTokens.light
        ],
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const LabourBreathingScreen(),
    ),
  ));
  await tester.pump();
}

/// Button top relative to the screen title: invariant to scrolling, so it
/// only changes if content above the button changes height.
double buttonTop(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(labourTimerButtonKey)).dy -
    tester.getTopLeft(find.text('Labour Breathing')).dy;

Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}

/// Technique chips live in a horizontal scroller: scroll it to the chip.
Future<void> selectTechnique(WidgetTester tester, String name) async {
  final chips = find
      .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right)
      .first;
  await tester.ensureVisible(chips);
  await tester.pump();
  await tester.scrollUntilVisible(find.text(name), 120, scrollable: chips);
  await tester.pump();
  await tapVisible(tester, find.text(name));
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

bool clearVisible(WidgetTester tester) => tester
    .widget<Visibility>(find
        .ancestor(of: find.text('Clear'), matching: find.byType(Visibility))
        .first)
    .visible;

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets(
        'START/STOP stays within 1dp through every phase and technique '
        '(text scale $scale)', (tester) async {
      await pumpLabour(tester, MemoryContractionStore(), scale: scale);
      final base = buttonTop(tester);

      for (final name in _techniqueNames) {
        await selectTechnique(tester, name);
        await tester.pump(const Duration(milliseconds: 600));
        expect(buttonTop(tester), closeTo(base, 1.0),
            reason: 'switch to $name');

        // ready → inhale → (hold) → exhale → … sampled every 250ms for one
        // full cycle plus change (longest cycle: 4+8 = 12s).
        await tapVisible(tester, find.text('TAP'));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 250));
          expect(buttonTop(tester), closeTo(base, 1.0),
              reason: '$name at ${i * 250}ms');
        }
        // Back to ready (Cleansing Breath already returned by itself).
        final stop = find.text('End breathing');
        if (tester
            .widget<Visibility>(find
                .ancestor(of: stop, matching: find.byType(Visibility))
                .first)
            .visible) {
          await tapVisible(tester, stop);
        }
        await tester.pump(const Duration(milliseconds: 600));
        expect(buttonTop(tester), closeTo(base, 1.0),
            reason: '$name back to ready');
      }
      await unmount(tester);
    });

    testWidgets('START/STOP stays put through timer states (text scale $scale)',
        (tester) async {
      await pumpLabour(tester, MemoryContractionStore(), scale: scale);
      final base = buttonTop(tester);
      final button = find.byKey(labourTimerButtonKey);

      // first START, first STOP, 2nd START, … 4th STOP (history full).
      for (var i = 0; i < 8; i++) {
        await tapVisible(tester, button);
        await tester.pump(const Duration(milliseconds: 300));
        expect(buttonTop(tester), closeTo(base, 1.0), reason: 'tap ${i + 1}');
      }
      await unmount(tester);
    });
  }

  testWidgets('empty state shows the hint; Clear hidden', (tester) async {
    await pumpLabour(tester, MemoryContractionStore());
    expect(find.text(labourTimerEmptyHint), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('duration'), findsOneWidget);
    expect(clearVisible(tester), isFalse);
    await unmount(tester);
  });

  testWidgets('START/STOP writes once each and saves the contraction',
      (tester) async {
    final store = MemoryContractionStore();
    await pumpLabour(tester, store);
    final button = find.byKey(labourTimerButtonKey);

    await tapVisible(tester, button);
    expect(store.log.activeStart, isNotNull);
    expect(store.writes, 1);
    expect(clearVisible(tester), isFalse, reason: 'hidden while running');

    await tester.pump(const Duration(seconds: 3)); // ticks don't write
    expect(store.writes, 1);

    await tapVisible(tester, button);
    expect(store.writes, 2);
    expect(store.log.activeStart, isNull);
    expect(store.log.items, hasLength(1));
    expect(
        tester
            .widget<Visibility>(find
                .ancestor(
                    of: find.text(labourTimerEmptyHint),
                    matching: find.byType(Visibility))
                .first)
            .visible,
        isFalse);
    expect(clearVisible(tester), isTrue);
    await unmount(tester);
  });

  testWidgets('resumes a saved running timing on open', (tester) async {
    final store = MemoryContractionStore(ContractionLog(
        activeStart: DateTime.now().subtract(const Duration(seconds: 30))));
    await pumpLabour(tester, store);
    expect(find.text('contraction in progress'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^0:3\d$')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('drops a forgotten timing with a SnackBar', (tester) async {
    final store = MemoryContractionStore(ContractionLog(
        activeStart: DateTime.now().subtract(const Duration(minutes: 25))));
    await pumpLabour(tester, store);
    await tester.pump();
    expect(find.text('An unfinished timing was cleared.'), findsOneWidget);
    expect(find.text('duration'), findsOneWidget);
    expect(store.log.activeStart, isNull);
    await unmount(tester);
  });

  testWidgets('Clear → Cancel keeps data; Clear → Clear empties it',
      (tester) async {
    final store = MemoryContractionStore(ContractionLog(items: [
      Contraction(
          start: DateTime.now().subtract(const Duration(minutes: 5)),
          duration: const Duration(seconds: 50)),
    ]));
    await pumpLabour(tester, store);
    expect(find.text('lasted 0:50'), findsOneWidget);
    expect(find.text('avg 0:50'), findsOneWidget);

    await tapVisible(tester, find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Clear contraction history?'), findsOneWidget);
    expect(find.text('This removes all timed contractions from this phone.'),
        findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.log.items, hasLength(1));
    expect(find.text('lasted 0:50'), findsOneWidget);

    await tapVisible(tester, find.text('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Clear')));
    await tester.pumpAndSettle();
    expect(store.log.isEmpty, isTrue);
    expect(find.text(labourTimerEmptyHint), findsOneWidget);
    expect(find.text('History cleared'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('renders in dark theme with labour tokens', (tester) async {
    await pumpLabour(tester, MemoryContractionStore(),
        brightness: Brightness.dark);
    final tap = tester.widget<Text>(find.text('TAP'));
    expect(tap.style?.color, ColorTokens.dark.onLabour);
    // The label sits on a solid labour fill (the orb itself is translucent).
    final pill = tester.widget<Container>(find
        .ancestor(of: find.text('TAP'), matching: find.byType(Container))
        .first);
    expect((pill.decoration as BoxDecoration).color, ColorTokens.dark.labour);
    await unmount(tester);
  });
}
