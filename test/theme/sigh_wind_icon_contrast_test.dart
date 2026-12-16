// QC follow-up: the wind icon above the Sigh orb "TAP" label measured
// 2.78–8.32:1 across the dark-mode pulse. It now sits on the same solid
// regulate pill as TAP, so its contrast no longer depends on the pulse.
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/core/widgets/breathing_orb.dart';
import 'package:eddy/features/regulate/screens/physiological_sigh_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contrast_test.dart' show contrast;
import 'sigh_tap_pill_test.dart' show pumpSigh;

/// The orb core's centre colour at pulse value [t] (BreathingOrb paints
/// `color` at alpha 0.55 + 0.2t at the centre) over [bg].
Color orbCentre(Color orb, Color bg, double t) =>
    Color.alphaBlend(orb.withValues(alpha: 0.55 + 0.2 * t), bg);

void main() {
  testWidgets('dark: wind icon sits fully on the opaque pill, >= 4.5:1',
      (tester) async {
    await pumpSigh(tester, Brightness.dark);
    const t = ColorTokens.dark;
    final pill = tester.widget<DecoratedBox>(find.byKey(sighTapPillKey));
    final fill = (pill.decoration as BoxDecoration).color!;
    expect(fill, t.regulate);
    expect(fill.a, 1.0);

    final icon = tester.widget<Icon>(find.byIcon(Icons.air_rounded));
    expect(icon.color, t.onRegulate);
    expect(contrast(icon.color!, fill), greaterThanOrEqualTo(4.5));

    final pillRect = tester.getRect(find.byKey(sighTapPillKey));
    final iconRect = tester.getRect(find.byIcon(Icons.air_rounded));
    expect(pillRect.contains(iconRect.topLeft), isTrue);
    expect(pillRect.contains(iconRect.bottomRight), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dark: pill covers the icon at every pulse frame',
      (tester) async {
    await pumpSigh(tester, Brightness.dark);
    final ctrl =
        tester.widget<BreathingOrb>(find.byType(BreathingOrb)).controller;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final pillRect = tester.getRect(find.byKey(sighTapPillKey));
      final iconRect = tester.getRect(find.byIcon(Icons.air_rounded));
      expect(pillRect.contains(iconRect.topLeft), isTrue,
          reason: 'pulse ${ctrl.value}');
      expect(pillRect.contains(iconRect.bottomRight), isTrue);
    }
    await tester.pumpWidget(const SizedBox());
  });

  test('light: bare icon on the pale orb stays >= 4.5:1 across the pulse', () {
    const t = ColorTokens.light;
    for (var i = 0; i <= 10; i++) {
      final bg = orbCentre(t.regulate, t.background, i / 10);
      expect(contrast(t.onRegulate, bg), greaterThanOrEqualTo(4.5),
          reason: 'pulse ${i / 10}');
    }
  });
}
