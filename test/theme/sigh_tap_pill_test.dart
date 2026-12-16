// Sigh orb "TAP" label: in dark mode it sits on a solid regulate pill
// (the translucent orb alone dips below 4.5:1); light mode keeps the bare
// label. The pill must not move the label in either theme.
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/regulate/screens/physiological_sigh_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contrast_test.dart' show contrast;

Future<void> pumpSigh(WidgetTester tester, Brightness brightness) async {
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
    home: const PhysiologicalSighScreen(),
  ));
  // The orb pulses forever: pump a fixed time, never settle.
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('dark: TAP sits on a solid regulate pill at >= 4.5:1',
      (tester) async {
    await pumpSigh(tester, Brightness.dark);
    const t = ColorTokens.dark;

    final pill = tester.widget<DecoratedBox>(find.byKey(sighTapPillKey));
    final fill = (pill.decoration as BoxDecoration).color!;
    expect(fill, t.regulate);
    expect(fill.a, 1.0, reason: 'the pill must be opaque');

    final label = tester.widget<Text>(find.text('TAP'));
    expect(label.style!.color, t.onRegulate);
    expect(contrast(label.style!.color!, fill), greaterThanOrEqualTo(4.5));

    final pillRect = tester.getRect(find.byKey(sighTapPillKey));
    final textRect = tester.getRect(find.text('TAP'));
    expect(pillRect.contains(textRect.topLeft), isTrue);
    expect(pillRect.contains(textRect.bottomRight), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('light: no pill; TAP and icon positions match dark',
      (tester) async {
    await pumpSigh(tester, Brightness.dark);
    final darkText = tester.getRect(find.text('TAP'));
    final darkIcon = tester.getRect(find.byIcon(Icons.air_rounded));

    await pumpSigh(tester, Brightness.light);
    expect(find.byKey(sighTapPillKey), findsNothing);
    expect(tester.getRect(find.text('TAP')), darkText);
    expect(tester.getRect(find.byIcon(Icons.air_rounded)), darkIcon);
    await tester.pumpWidget(const SizedBox());
  });
}
