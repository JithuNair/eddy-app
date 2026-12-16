import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/regulate/screens/physiological_sigh_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps the Sigh screen on a 411x914dp phone.
Future<void> pumpSighScreen(
  WidgetTester tester, {
  Brightness brightness = Brightness.dark,
  bool reduceMotion = false,
  double scale = 1.0,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(
      brightness: brightness,
      extensions: [
        brightness == Brightness.dark ? ColorTokens.dark : ColorTokens.light,
      ],
    ),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduceMotion,
        textScaler: TextScaler.linear(scale),
      ),
      child: child!,
    ),
    home: const PhysiologicalSighScreen(),
  ));
  await tester.pump();
}

const sighLabels = [
  'Ready when you are',
  'Inhale · 1 of 2',
  'Inhale · 2 of 2',
  'Exhale',
  'Pause',
  'Well done',
];

/// The phase label currently shown. The reserved-height placeholders are
/// unkeyed, and an outgoing label (still fading) sits before the incoming one
/// in the switcher's Stack, so the last keyed label in tree order is current.
String? currentLabel(WidgetTester tester) {
  final found = find
      .byWidgetPredicate((w) =>
          w is Semantics &&
          w.key is ValueKey<String> &&
          sighLabels.contains((w.key! as ValueKey<String>).value))
      .evaluate()
      .map((e) => (e.widget.key! as ValueKey<String>).value)
      .toList();
  return found.isEmpty ? null : found.last;
}

String countdownText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(sighCountdownKey)).data!;

bool countdownVisible(WidgetTester tester) => tester
    .widget<Visibility>(find
        .ancestor(
            of: find.byKey(sighCountdownKey), matching: find.byType(Visibility))
        .first)
    .visible;

/// Starts a session: tap the orb, then one frame so the ticker starts at 0.
Future<void> startSigh(WidgetTester tester) async {
  await tester.tap(find.text('TAP'));
  await tester.pump();
}

/// Ends the session and unmounts so no ticker is left running.
Future<void> unmountSigh(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

bool _isWordChar(String ch) => RegExp(r'[A-Za-z0-9]').hasMatch(ch);

/// Lines in [paragraphs] that break between two letters/digits.
List<String> midWordBreaks(Iterable<RenderParagraph> paragraphs) {
  final out = <String>[];
  for (final rp in paragraphs) {
    final text = rp.text.toPlainText();
    final tp = TextPainter(
      text: rp.text,
      textAlign: rp.textAlign,
      textDirection: rp.textDirection,
      textScaler: rp.textScaler,
      maxLines: rp.maxLines,
    )..layout(maxWidth: rp.size.width);
    var offset = 0;
    while (offset < text.length) {
      final end = tp.getLineBoundary(TextPosition(offset: offset)).end;
      if (end <= offset) {
        offset++;
        continue;
      }
      if (end < text.length &&
          _isWordChar(text[end - 1]) &&
          _isWordChar(text[end])) {
        out.add('"$text" breaks at $end');
      }
      offset = end;
    }
    tp.dispose();
  }
  return out;
}

/// Every paragraph laid out under [of].
Iterable<RenderParagraph> paragraphsUnder(WidgetTester tester, Finder of) =>
    find
        .descendant(of: of, matching: find.byType(RichText))
        .evaluate()
        .map((e) => e.renderObject! as RenderParagraph);
