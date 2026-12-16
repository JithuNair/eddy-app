// P1-26 Physiological Sigh cues + P1-27 reduced motion.
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/core/widgets/breathing_orb.dart';
import 'package:eddy/features/regulate/screens/physiological_sigh_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sigh_test_utils.dart';

const _i1 = 'Inhale · 1 of 2';
const _i2 = 'Inhale · 2 of 2';

/// Expected label timeline from the tap (ms → label).
const _timeline = <(int, String)>[
  (0, _i1), (1800, _i2), (2600, 'Exhale'), (6600, 'Pause'), //
  (7800, _i1), (9600, _i2), (10400, 'Exhale'), (14400, 'Pause'), //
  (15600, _i1), (17400, _i2), (18200, 'Exhale'), (22200, 'Well done'),
];

/// Runs a whole session in 100ms frames, recording each label change and
/// the countdown texts seen per (round-local) phase.
Future<({List<(int, String)> changes, Map<String, List<String>> counts})>
    _runSession(WidgetTester tester, {void Function(int ms)? onFrame}) async {
  await startSigh(tester);
  final changes = <(int, String)>[(0, currentLabel(tester)!)];
  final counts = <String, List<String>>{};
  for (var ms = 0; ms <= 23000; ms += 100) {
    if (ms > 0) await tester.pump(const Duration(milliseconds: 100));
    final label = currentLabel(tester)!;
    if (label != changes.last.$2) changes.add((ms, label));
    onFrame?.call(ms);
    if (countdownVisible(tester) && ms < 2600) {
      final list = counts.putIfAbsent(label, () => []);
      final t = countdownText(tester);
      if (list.isEmpty || list.last != t) list.add(t);
    }
    if (ms >= 2600 && ms < 6600) {
      final list = counts.putIfAbsent('Exhale', () => []);
      final t = countdownText(tester);
      if (list.isEmpty || list.last != t) list.add(t);
    }
  }
  return (changes: changes, counts: counts);
}

List<String> _tenths(int fromTenths) =>
    [for (var t = fromTenths; t >= 1; t--) '${(t / 10).toStringAsFixed(1)}s'];

void main() {
  group('normal motion', () {
    testWidgets('3 rounds: 1.8s / 0.8s / 4.0s with 1.2s pauses, then done',
        (tester) async {
      await pumpSighScreen(tester);
      expect(currentLabel(tester), 'Ready when you are');
      final r = await _runSession(tester);
      expect(r.changes, _timeline);
      expect(
          find.byKey(const ValueKey('Three cycles complete.')), findsNothing);
      // Done copy is unchanged (clinician review).
      expect(find.byKey(const ValueKey('Your nervous system has been reset')),
          findsOneWidget);
      await unmountSigh(tester);
    });

    testWidgets('countdown in tenths: 1.8s→0.1s, 0.8s→0.1s, 4.0s→0.1s',
        (tester) async {
      await pumpSighScreen(tester);
      final r = await _runSession(tester);
      expect(r.counts[_i1], _tenths(18));
      expect(r.counts[_i2], _tenths(8));
      expect(r.counts['Exhale'], _tenths(40));
      await unmountSigh(tester);
    });

    testWidgets('labels swap within 150ms (second inhale shows promptly)',
        (tester) async {
      await pumpSighScreen(tester);
      await startSigh(tester);
      await tester.pump(const Duration(milliseconds: 1800));
      expect(currentLabel(tester), _i2);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byKey(const ValueKey(_i1)), findsNothing,
          reason: 'old label must be gone 150ms after the switch');
      final fade = tester.widget<FadeTransition>(find
          .ancestor(
              of: find.byKey(const ValueKey(_i2)),
              matching: find.byType(FadeTransition))
          .first);
      expect(fade.opacity.value, 1.0);
      await unmountSigh(tester);
    });

    testWidgets('cue bar highlights 1 / 2 / 3, none during Pause',
        (tester) async {
      await pumpSighScreen(tester);
      Color fill(int i) => ((tester
              .widget<Container>(find.byKey(ValueKey('sighStep$i')))
              .decoration! as BoxDecoration)
          .color)!;
      const t = ColorTokens.dark;
      List<bool> active() =>
          [for (var i = 0; i < 3; i++) fill(i) == t.regulateSubtle];

      await startSigh(tester);
      expect(active(), [true, false, false]);
      await tester.pump(const Duration(milliseconds: 1800));
      expect(active(), [false, true, false]);
      await tester.pump(const Duration(milliseconds: 800));
      expect(active(), [false, false, true]);
      final activeSize =
          tester.getSize(find.byKey(const ValueKey('sighStep2')));
      await tester.pump(const Duration(milliseconds: 4000));
      expect(currentLabel(tester), 'Pause');
      expect(active(), [false, false, false]);
      // Same pill size active or not (the border width differs), so the
      // Wrap run height and everything below it never shift.
      expect(
          tester.getSize(find.byKey(const ValueKey('sighStep2'))), activeSize);
      expect(countdownText(tester), '1s');
      await unmountSigh(tester);
    });

    testWidgets('orb grows on inhale, shrinks on exhale; ready orb pulses',
        (tester) async {
      await pumpSighScreen(tester);
      final pulse =
          tester.widget<BreathingOrb>(find.byType(BreathingOrb)).controller;
      expect(pulse.isAnimating, isTrue);
      await startSigh(tester);
      double orb() => tester
          .widget<BreathingOrb>(find.byType(BreathingOrb))
          .controller
          .value;
      expect(orb(), 0.0);
      await tester.pump(const Duration(milliseconds: 1800));
      expect(orb(), closeTo(0.65, 0.01));
      await tester.pump(const Duration(milliseconds: 790));
      expect(orb(), greaterThan(0.99));
      await tester.pump(const Duration(milliseconds: 2010));
      expect(orb(), closeTo(0.5, 0.05));
      await unmountSigh(tester);
    });

    testWidgets('Reset mid-session returns to ready and stops the clock',
        (tester) async {
      await pumpSighScreen(tester);
      await startSigh(tester);
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.tap(find.text('Reset'));
      await tester.pump();
      expect(currentLabel(tester), 'Ready when you are');
      expect(countdownVisible(tester), isFalse);
      await tester.pump(const Duration(seconds: 30));
      expect(currentLabel(tester), 'Ready when you are');
      await unmountSigh(tester);
    });

    testWidgets('leaving mid-session leaves no timers running', (tester) async {
      await pumpSighScreen(tester);
      await startSigh(tester);
      await tester.pump(const Duration(milliseconds: 2000));
      await unmountSigh(tester);
      // The test binding fails the test if a timer/ticker were still pending.
    });
  });

  group('reduced motion (disableAnimations)', () {
    testWidgets('ready orb is static: no pulse across 1.5s', (tester) async {
      await pumpSighScreen(tester, reduceMotion: true);
      final orbFinder = find.byType(BreathingOrb);
      final ctrl = tester.widget<BreathingOrb>(orbFinder).controller;
      expect(ctrl.isAnimating, isFalse);
      final size = tester.getSize(find
          .descendant(of: orbFinder, matching: find.byType(Container))
          .at(2));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(ctrl.value, 0.5);
      expect(
          tester.getSize(find
              .descendant(of: orbFinder, matching: find.byType(Container))
              .at(2)),
          size);
      expect(size.width, 150, reason: 'static intermediate size');
      expect(tester.hasRunningAnimations, isFalse);
      await unmountSigh(tester);
    });

    testWidgets(
        'session: orb constant, cue bar static, countdown at 1s cadence, '
        'instant label swaps', (tester) async {
      await pumpSighScreen(tester, reduceMotion: true);
      final values = <double>{};
      final r = await _runSession(tester, onFrame: (ms) {
        final orb = find.byType(BreathingOrb);
        if (orb.evaluate().isEmpty) return; // done
        final ctrl = tester.widget<BreathingOrb>(orb).controller;
        expect(ctrl.isAnimating, isFalse, reason: 'at $ms ms');
        values.add(ctrl.value);
        // The step pills are plain Containers: no implicit animation.
        expect(
            find.descendant(
                of: find.byKey(sighStepBarKey),
                matching: find.byType(AnimatedContainer)),
            findsNothing);
      });
      expect(values, {0.5}, reason: 'orb never grows or shrinks');
      expect(r.changes, _timeline, reason: 'same timings as full motion');
      expect(r.counts[_i1], ['2s', '1s']);
      expect(r.counts[_i2], ['1s']);
      expect(r.counts['Exhale'], ['4s', '3s', '2s', '1s']);
      for (final s in tester
          .widgetList<AnimatedSwitcher>(find.byType(AnimatedSwitcher))) {
        expect(s.duration, Duration.zero);
        expect(s.reverseDuration, Duration.zero);
      }
      await unmountSigh(tester);
    });

    testWidgets('countdown text changes at most once per second',
        (tester) async {
      await pumpSighScreen(tester, reduceMotion: true);
      await startSigh(tester);
      var last = countdownText(tester);
      var lastChange = 0;
      final gaps = <int>[];
      for (var ms = 100; ms < 22200; ms += 100) {
        await tester.pump(const Duration(milliseconds: 100));
        final t = countdownVisible(tester) ? countdownText(tester) : '';
        if (t != last) {
          gaps.add(ms - lastChange);
          last = t;
          lastChange = ms;
        }
      }
      // Phase boundaries (e.g. 1.8s) can land between whole seconds; no
      // change ever comes sooner than 0.8s (the second inhale) after another.
      expect(gaps.every((g) => g >= 800), isTrue, reason: '$gaps');
      await unmountSigh(tester);
    });

    testWidgets('done shows check and buttons immediately, no animate()',
        (tester) async {
      await pumpSighScreen(tester, reduceMotion: true);
      await startSigh(tester);
      await tester.pump(const Duration(milliseconds: 22300));
      expect(currentLabel(tester), 'Well done');
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('Do it again'), findsOneWidget);
      expect(find.byType(Animate), findsNothing);
      // Material's own button state transitions (under 300ms) may still run;
      // nothing of ours keeps animating.
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.hasRunningAnimations, isFalse);
      await unmountSigh(tester);
    });

    testWidgets('full motion done still animates in (control)', (tester) async {
      await pumpSighScreen(tester);
      await startSigh(tester);
      await tester.pump(const Duration(milliseconds: 22300));
      expect(find.byType(Animate), findsWidgets);
      await unmountSigh(tester);
    });
  });

  group('copy', () {
    testWidgets('subtitle and done line stay exactly as on main',
        (tester) async {
      await pumpSighScreen(tester);
      expect(find.text('Fastest-acting technique for acute dysregulation'),
          findsOneWidget);
      expect(find.text('Two quick inhales, one long exhale.'), findsNothing);
      await unmountSigh(tester);
    });

    testWidgets('phase label is a live region for TalkBack', (tester) async {
      await pumpSighScreen(tester);
      await startSigh(tester);
      final sem = tester.widget<Semantics>(find.byKey(const ValueKey(_i1)));
      expect(sem.properties.liveRegion, isTrue);
      await unmountSigh(tester);
    });
  });

  group('2x text, 411dp', () {
    for (final b in Brightness.values) {
      testWidgets('no overflow or mid-word break, every phase (${b.name})',
          (tester) async {
        await pumpSighScreen(tester, brightness: b, scale: 2.0);
        void check(String when) {
          expect(tester.takeException(), isNull, reason: when);
          for (final f in [
            find.byKey(sighStepBarKey),
            find.byKey(sighCountdownKey),
            ...sighLabels.map((l) => find.text(l)),
            find.text('Tap the orb to begin'),
            find.text('Long, slow breath out through your mouth'),
            find.text('Your nervous system has been reset'),
          ]) {
            final ps = f.evaluate().isEmpty
                ? const <Never>[]
                : paragraphsUnder(tester, f.first);
            expect(midWordBreaks(ps), isEmpty, reason: when);
          }
        }

        check('ready');
        final stepTop = tester.getTopLeft(find.byKey(sighStepBarKey)).dy;
        final countTop = tester.getTopLeft(find.byKey(sighCountdownKey)).dy;
        await startSigh(tester);
        for (final ms in [0, 1800, 800, 4000]) {
          await tester.pump(Duration(milliseconds: ms));
          check('${currentLabel(tester)}');
          expect(tester.getTopLeft(find.byKey(sighStepBarKey)).dy,
              closeTo(stepTop, 1.0),
              reason: 'cue bar must not jump');
          expect(tester.getTopLeft(find.byKey(sighCountdownKey)).dy,
              closeTo(countTop, 1.0),
              reason: 'countdown must not jump');
        }
        await tester.pump(const Duration(milliseconds: 16000));
        expect(currentLabel(tester), 'Well done');
        await tester.pump(const Duration(seconds: 1));
        check('done');
        for (final label in ['Do it again', 'Back to tools']) {
          final size = tester.getSize(find
              .ancestor(of: find.text(label), matching: find.byType(InkWell))
              .first);
          expect(size.height, greaterThanOrEqualTo(48), reason: label);
          expect(size.width, greaterThanOrEqualTo(48), reason: label);
        }
        await unmountSigh(tester);
      });
    }
  });
}
