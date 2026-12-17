// P1-27: Box, Labour and the Regulate ripples honour disableAnimations.
import 'package:eddy/core/motion/reduce_motion.dart';
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/core/widgets/breathing_orb.dart';
import 'package:eddy/core/widgets/ripple_circle.dart';
import 'package:eddy/features/regulate/screens/box_breathing_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../labour/labour_layout_test.dart'
    show MemoryContractionStore, pumpLabour;

Widget _app(Widget home, {required bool reduceMotion}) => MaterialApp(
      theme: ThemeData(extensions: const [ColorTokens.dark]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: home,
    );

/// Width of the Box screen's square (the 24-radius bordered Container).
double _boxSize(WidgetTester tester) => tester
    .getSize(find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).border != null &&
        (w.decoration! as BoxDecoration).borderRadius ==
            BorderRadius.circular(24)))
    .width;

void main() {
  testWidgets('runtime reduced motion cancels delayed card entrances',
      (tester) async {
    const card = Text('Card');
    final home = Builder(
      builder: (context) => card.enter(reduceMotionOf(context), 400),
    );
    await tester.pumpWidget(_app(home, reduceMotion: false));
    final fades = find.descendant(
        of: find.byWidget(home), matching: find.byType(FadeTransition));
    expect(fades, findsOneWidget);
    await tester.pumpWidget(_app(home, reduceMotion: true));
    expect(fades, findsNothing);
    expect(find.byWidget(card), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('Box: static square and instant label swaps', (tester) async {
    await tester
        .pumpWidget(_app(const BoxBreathingScreen(), reduceMotion: true));
    await tester.tap(find.text('TAP'));
    await tester.pump();
    final sizes = <double>{};
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      sizes.add(_boxSize(tester));
      expect(tester.hasRunningAnimations, isFalse, reason: 'at ${i * 250}ms');
    }
    expect(sizes.length, 1, reason: 'square never grows or shrinks: $sizes');
    expect(
        tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration,
        Duration.zero);
    await tester.tap(find.text('Stop'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Box: full motion still grows on inhale (control)',
      (tester) async {
    await tester
        .pumpWidget(_app(const BoxBreathingScreen(), reduceMotion: false));
    final before = _boxSize(tester);
    await tester.tap(find.text('TAP'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(_boxSize(tester), greaterThan(before));
    await tester.tap(find.text('Stop'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Labour: orb stays static through a breathing cycle',
      (tester) async {
    await pumpLabour(tester, MemoryContractionStore());
    // pumpLabour has no reduced-motion flag: re-wrap via the binding's
    // platform dispatcher accessibility features.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    final orb =
        tester.widget<BreathingOrb>(find.byType(BreathingOrb)).controller;
    await tester.ensureVisible(find.text('TAP'));
    await tester.pump();
    await tester.tap(find.text('TAP'));
    await tester.pump();
    final values = <double>{};
    for (var i = 0; i < 48; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      expect(orb.isAnimating, isFalse, reason: 'at ${i * 250}ms');
      values.add(orb.value);
    }
    expect(values, {0.5});
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('RippleCircle holds still under reduced motion', (tester) async {
    await tester.pumpWidget(_app(
        const Center(child: RippleCircle(color: Colors.teal)),
        reduceMotion: true));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(_app(
        const Center(child: RippleCircle(color: Colors.teal)),
        reduceMotion: false));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
