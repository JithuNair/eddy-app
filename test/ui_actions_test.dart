import 'package:go_router/go_router.dart';
import 'package:eddy/core/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/core/widgets/eddy_actions.dart';
import 'package:eddy/features/focus/models/sound_option.dart';

void main() {
  test('Vinyl keeps playback identity', () {
    final sound = kBundledSounds.singleWhere((s) => s.id == 'vinyl');
    expect(sound.label, 'Vinyl Crackle');
    expect(sound.assetPath, 'assets/audio/vinyl_70s.ogg');
    expect(sound.iconAsset, 'assets/icons/focus_sounds/vinyl.png');
  });
  for (final c in [ColorTokens.light, ColorTokens.dark]) {
    final dark = c == ColorTokens.dark;
    test('action and label contrast dark=$dark', () {
      void check(Color a, Color b) {
        final l = [a.computeLuminance(), b.computeLuminance()]..sort();
        expect((l.last + .05) / (l.first + .05), greaterThanOrEqualTo(4.5));
      }

      for (final a in [c.momentum, c.journal, c.reminders, c.anchors]) {
        check(a, c.onFor(a));
      }
      for (final a in [
        c.regulate,
        c.focus,
        c.momentum,
        c.journal,
        c.reminders,
        c.anchors,
      ]) {
        check(c.textFor(a), c.surface);
      }
      check(c.textSecondary, c.surface);
      check(c.textPrimary, c.background);
      check(c.textSecondary, c.background);
      check(c.focusText, c.focusSubtle);
      check(c.remindersText, c.remindersSubtle);
      check(c.textSecondary, c.surfaceElevated);
    });
    for (final scale in [1.0, 2.0]) {
      testWidgets('navigation dark=$dark scale=$scale', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = GoRouter(routes: [
          GoRoute(
              path: '/',
              builder: (_, state) => const AppShell(child: SizedBox()))
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
            routerConfig: router,
            theme: ThemeData(
                brightness: dark ? Brightness.dark : Brightness.light,
                extensions: [c]),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true),
                child: child!)));
        await tester.pumpAndSettle();
        expect(find.byType(Image), findsNWidgets(6));
        for (final name in [
          'Regulate',
          'Focus',
          'Momentum',
          'Reminders',
          'Journal',
          'Anchors',
        ]) {
          final target = find.ancestor(
              of: find.text(name), matching: find.byType(InkWell));
          expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48));
        }
        expect(tester.takeException(), isNull);
      });
      testWidgets('empty actions dark=$dark scale=$scale', (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        for (final item in [
          ('Add reminder', c.reminders),
          ('New note', c.journal),
          ('Add habit', c.momentum)
        ]) {
          final journal = item.$2 == c.journal;
          var tapped = false;
          await tester.pumpWidget(MaterialApp(
              theme: ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light,
                  extensions: [c]),
              home: MediaQuery(
                  data: MediaQueryData(
                      size: const Size(320, 568),
                      textScaler: TextScaler.linear(scale),
                      disableAnimations: true),
                  child: Scaffold(
                      body: EddyEmptyState(
                          section: journal ? 'journal' : 'reminders',
                          title: journal
                              ? 'Nothing here yet.'
                              : 'No reminders yet',
                          hint: journal
                              ? 'Tap + to add your first note.'
                              : 'Tap + to set your first one.'),
                      floatingActionButton: EddyExtendedFab(
                          label: item.$1,
                          accent: item.$2,
                          onPressed: () => tapped = true)))));
          await tester.pumpAndSettle();
          final fab = find.byType(FloatingActionButton);
          final rect = tester.getRect(fab);
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(find.byTooltip(item.$1), findsOneWidget);
          await tester.tap(fab);
          expect(tapped, isTrue);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
