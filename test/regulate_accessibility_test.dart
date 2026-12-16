import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/core/widgets/ripple_circle.dart';
import 'package:eddy/features/regulate/screens/regulate_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'proportional_font.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadProportionalFont);

  for (final dark in [true, false]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Regulate titles wrap at spaces, dark=$dark scale=$scale',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(
            child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale), disableAnimations: true),
            child: child!,
          ),
          home: const RegulateScreen(),
        )));
        await tester.pump();
        expect(find.byType(RippleCircle), findsNothing);
        for (final title in [
          'Physiological Sigh',
          'Box Breathing',
          '5-4-3-2-1 Grounding',
          'Labour Breathing'
        ]) {
          final finder = find.text(title);
          await tester.scrollUntilVisible(finder, 150);
          await tester.pump();
          final paragraph = tester.renderObject<RenderParagraph>(finder);
          for (final word in title.split(' ')) {
            final start = title.indexOf(word);
            final boxes = paragraph.getBoxesForSelection(TextSelection(
                baseOffset: start, extentOffset: start + word.length));
            expect(boxes.map((box) => box.top).toSet(), hasLength(1),
                reason: word);
          }
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
