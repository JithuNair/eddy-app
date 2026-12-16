import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/features/focus/models/sound_option.dart';
import 'package:eddy/features/focus/providers/sound_provider.dart';
import 'package:eddy/features/focus/screens/focus_timer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'proportional_font.dart';

class _Playing extends StateNotifier<SoundState> implements SoundNotifier {
  _Playing()
      : super(SoundState(
            selected: kBundledSounds[1],
            volume: .5,
            isPlaying: true,
            isLoading: false,
            customStreamUrl: ''));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadProportionalFont);
  for (final dark in [true, false]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Focus targets dark=$dark scale=$scale', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(
          overrides: [soundProvider.overrideWith((ref) => _Playing())],
          child: MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true),
              child: child!,
            ),
            home: const FocusTimerScreen(),
          ),
        ));
        await tester.pump();
        expect(tester.getSemantics(find.byIcon(Icons.pause_rounded)).label,
            'Pause');
        for (final control in [
          find.text('Ease out'),
          find.byIcon(Icons.pause_rounded)
        ]) {
          final target = find
              .ancestor(of: control, matching: find.byType(GestureDetector))
              .first;
          expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
