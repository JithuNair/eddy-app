// P0-1 acceptance 1: WCAG 2.x contrast for every accent token pair, both themes.
import 'dart:math' as math;

import 'package:eddy/core/theme/color_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _channel(double v) =>
    v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('contrast helper matches known values', () {
    expect(contrast(Colors.black, Colors.white), closeTo(21, 0.01));
    expect(contrast(Colors.white, Colors.white), closeTo(1, 0.001));
  });

  for (final entry in {'dark': ColorTokens.dark, 'light': ColorTokens.light}.entries) {
    final name = entry.key;
    final t = entry.value;

    group('$name theme', () {
      final onPairs = {
        'onRegulate/regulate': (t.onRegulate, t.regulate),
        'onFocus/focus': (t.onFocus, t.focus),
        'onMomentum/momentum': (t.onMomentum, t.momentum),
        'onJournal/journal': (t.onJournal, t.journal),
        'onReminders/reminders': (t.onReminders, t.reminders),
        'onAnchors/anchors': (t.onAnchors, t.anchors),
        'onLabour/labour': (t.onLabour, t.labour),
      };
      onPairs.forEach((label, pair) {
        test('$label >= 4.5', () {
          expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
        });
      });

      final textTokens = {
        'regulateText': (t.regulateText, t.regulateSubtle),
        'focusText': (t.focusText, t.focusSubtle),
        'momentumText': (t.momentumText, t.momentumSubtle),
        'journalText': (t.journalText, t.journalSubtle),
        'remindersText': (t.remindersText, t.remindersSubtle),
        'anchorsText': (t.anchorsText, t.anchorsSubtle),
        'labourText': (t.labourText, t.labourSubtle),
      };
      textTokens.forEach((label, pair) {
        final backgrounds = {
          'background': t.background,
          'surface': t.surface,
          'surfaceElevated': t.surfaceElevated,
          'subtle': pair.$2,
        };
        backgrounds.forEach((bgName, bg) {
          test('$label on $bgName >= 4.5', () {
            expect(contrast(pair.$1, bg), greaterThanOrEqualTo(4.5));
          });
        });
      });

      test('focus arc on focusTrack >= 3.0', () {
        expect(contrast(t.focus, t.focusTrack), greaterThanOrEqualTo(3.0));
      });

      test('onFor / textFor map each accent to its token', () {
        expect(t.onFor(t.regulate), t.onRegulate);
        expect(t.onFor(t.anchors), t.onAnchors);
        expect(t.onFor(t.labour), t.onLabour);
        expect(t.onFor(const Color(0xFF123456)), t.onRegulate);
        expect(t.textFor(t.focus), t.focusText);
        expect(t.textFor(t.momentum), t.momentumText);
        expect(t.textFor(t.journal), t.journalText);
        expect(t.textFor(t.reminders), t.remindersText);
        expect(t.textFor(t.anchors), t.anchorsText);
        expect(t.textFor(t.labour), t.labourText);
        expect(t.textFor(const Color(0xFF123456)), t.textPrimary);
      });
    });
  }

  test('copyWith and lerp carry the new tokens', () {
    const d = ColorTokens.dark, l = ColorTokens.light;
    expect(d.copyWith(focusTrack: Colors.red).focusTrack, Colors.red);
    expect(d.copyWith().anchorsText, d.anchorsText);
    expect(d.copyWith().labourText, d.labourText);
    expect(d.lerp(l, 1).anchorsText, l.anchorsText);
    expect(d.lerp(l, 1).remindersText, l.remindersText);
    expect(d.lerp(l, 0).onLabour, d.onLabour);
  });
}
