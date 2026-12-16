// PR A (UI audit items 10-16): nav & theming consistency.
import 'package:eddy/core/providers/theme_provider.dart';
import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/core/theme/eddy_theme.dart';
import 'package:eddy/core/widgets/app_shell.dart';
import 'package:eddy/core/widgets/eddy_header.dart';
import 'package:eddy/core/widgets/eddy_theme_toggle.dart';
import 'package:eddy/features/reminders/models/reminder.dart';
import 'package:eddy/features/reminders/providers/reminder_permission_provider.dart';
import 'package:eddy/features/reminders/providers/reminders_provider.dart';
import 'package:eddy/features/reminders/screens/reminders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'reminders/reminder_permission_test.dart' show FakePlatform, MemoryPrefs;
import 'reminders/reminders_banner_semantics_test.dart'
    show FakeRemindersNotifier;

final _rootKey = GlobalKey<NavigatorState>();

/// The real AppShell + theme wiring around stub or real tab pages.
GoRouter _router({required String initial, Widget? reminders}) => GoRouter(
      navigatorKey: _rootKey,
      initialLocation: initial,
      routes: [
        ShellRoute(
          builder: (_, __, child) => AppShell(child: child),
          routes: [
            GoRoute(
              path: '/momentum',
              builder: (_, __) => const Scaffold(body: Text('momentum page')),
              routes: [
                GoRoute(
                  path: 'tracker',
                  builder: (_, __) =>
                      const Scaffold(body: Text('tracker page')),
                ),
              ],
            ),
            GoRoute(
              path: '/reminders',
              builder: (_, __) =>
                  reminders ?? const Scaffold(body: Text('reminders page')),
            ),
          ],
        ),
      ],
    );

class _App extends ConsumerWidget {
  final GoRouter router;
  const _App(this.router);

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ref.watch(themeModeProvider),
        routerConfig: router,
      );
}

ProviderContainer _remindersContainer() => ProviderContainer(overrides: [
      reminderPermissionPlatformProvider
          .overrideWithValue(FakePlatform(exact: true)),
      reminderPrefsProvider.overrideWithValue(MemoryPrefs()),
      reminderAnalyticsProvider.overrideWithValue((_, __) {}),
      reminderRescheduleProvider.overrideWithValue(() async {}),
      remindersProvider.overrideWith((ref) => FakeRemindersNotifier(const [
            Reminder(id: 'r1', title: 'Drink water', hour: 6, minute: 25),
          ])),
    ]);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('item 11: Plus Jakarta Sans everywhere', () {
    for (final name in ['light', 'dark']) {
      testWidgets('$name: every textTheme style uses Plus Jakarta Sans',
          (tester) async {
        final t =
            (name == 'light' ? AppTheme.light : AppTheme.dark).textTheme;
        final styles = {
          'displayLarge': t.displayLarge,
          'displayMedium': t.displayMedium,
          'displaySmall': t.displaySmall,
          'headlineLarge': t.headlineLarge,
          'headlineMedium': t.headlineMedium,
          'headlineSmall': t.headlineSmall,
          'titleLarge': t.titleLarge,
          'titleMedium': t.titleMedium,
          'titleSmall': t.titleSmall,
          'bodyLarge': t.bodyLarge,
          'bodyMedium': t.bodyMedium,
          'bodySmall': t.bodySmall,
          'labelLarge': t.labelLarge,
          'labelMedium': t.labelMedium,
          'labelSmall': t.labelSmall,
        };
        styles.forEach((name, style) {
          expect(style?.fontFamily, startsWith('PlusJakartaSans'),
              reason: '$name falls back to ${style?.fontFamily}');
        });
        // Custom sizes / weights survive the font wrap.
        expect(t.displayLarge!.fontSize, 34);
        expect(t.displayLarge!.fontWeight, FontWeight.w300);
        expect(t.labelSmall!.letterSpacing, 0.8);
      });
    }

    testWidgets('Focus timer digits use a registered Plus Jakarta family',
        (tester) async {
      expect(EddyText.timerDisplay(ColorTokens.dark).fontFamily,
          startsWith('PlusJakartaSans'));
    });
  });

  group('item 14: sub-routes hide the nav bar', () {
    test('route table', () {
      expect(AppShell.showNavFor('/momentum'), isTrue);
      expect(AppShell.showNavFor('/momentum/tracker'), isFalse);
      expect(AppShell.showNavFor('/regulate/sigh'), isFalse);
    });

    testWidgets('/momentum/tracker renders without the nav bar',
        (tester) async {
      final router = _router(initial: '/momentum');
      await tester.pumpWidget(ProviderScope(child: _App(router)));
      await _settle(tester);
      expect(find.text('Reminders'), findsOneWidget, reason: 'nav on tab');

      router.go('/momentum/tracker');
      await _settle(tester);
      expect(find.text('tracker page'), findsOneWidget);
      expect(find.text('Reminders'), findsNothing, reason: 'nav hidden');
      // The shell no longer overlays a theme toggle anywhere.
      expect(find.byType(EddyThemeToggle), findsNothing);
    });
  });

  group('item 12: theme toggle in the header', () {
    testWidgets('48dp, labelled, and switches the theme', (tester) async {
      final handle = tester.ensureSemantics();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: ref.watch(themeModeProvider),
            home: Scaffold(
              body: Builder(
                builder: (context) => EddyHeader(
                  title: 'Focus',
                  accentColor: context.colors.focus,
                ),
              ),
            ),
          ),
        ),
      ));
      await _settle(tester);

      final toggle = find.byKey(EddyThemeToggle.toggleKey);
      expect(toggle, findsOneWidget);
      final size = tester.getSize(toggle);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(find.text('Light'), findsOneWidget);
      expect(find.bySemanticsLabel('Theme: Light'), findsOneWidget);
      // TalkBack can activate it (excludeSemantics must not drop the tap).
      expect(
          tester.getSemantics(find.bySemanticsLabel('Theme: Light')),
          isSemantics(
              label: 'Theme: Light',
              hint: 'Switch to dark mode',
              isButton: true,
              hasTapAction: true));

      await tester.tap(toggle);
      await _settle(tester);
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(find.text('Dark'), findsOneWidget);
      expect(find.bySemanticsLabel('Theme: Dark'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('drill-in headers can hide it', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: EddyHeader(
              title: 'Momentum Tracker',
              accentColor: ColorTokens.dark.momentum,
              showThemeToggle: false,
            ),
          ),
        ),
      ));
      expect(find.byType(EddyThemeToggle), findsNothing);
    });

    testWidgets('header has no overflow at 2x text', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
                size: Size(411, 914), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: EddyHeader(
                title: 'Journal',
                subtitle: 'Your private space. No judgement.',
                accentColor: ColorTokens.dark.journal,
                actions: const [Chip(label: Text('App lock: Off'))],
              ),
            ),
          ),
        ),
      ));
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('items 10 + 13: reminder sheet', () {
    testWidgets(
        'opens on the root navigator, covering the nav bar, and follows a '
        'live theme switch', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final container = _remindersContainer();
      addTearDown(container.dispose);
      final router =
          _router(initial: '/reminders', reminders: const RemindersScreen());
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container, child: _App(router)));
      await _settle(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);
      final title = find.text('New reminder');
      expect(title, findsOneWidget);

      // Root navigator: the sheet's route sits above the whole shell.
      expect(Navigator.of(tester.element(title)), same(_rootKey.currentState));
      // The nav bar is behind the modal barrier, so it can't be tapped.
      final navLabel = find.text('Momentum');
      final hit = tester.hitTestOnBinding(tester.getCenter(navLabel));
      final navRender = tester.renderObject(navLabel);
      expect(hit.path.any((e) => e.target == navRender), isFalse,
          reason: 'nav bar must be covered by the sheet scrim');

      Color sheetColor() => tester
          .widget<Material>(find
              .descendant(
                  of: find.byType(BottomSheet), matching: find.byType(Material))
              .first)
          .color!;
      Color titleColor() => tester.widget<Text>(title).style!.color!;

      expect(sheetColor(), ColorTokens.light.surface);
      expect(titleColor(), ColorTokens.light.textPrimary);

      // Switch theme with the sheet still open.
      container.read(themeModeProvider.notifier).toggle();
      await _settle(tester);
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(sheetColor(), ColorTokens.dark.surface);
      expect(titleColor(), ColorTokens.dark.textPrimary);
    });

    testWidgets('empty name shows validation feedback', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final container = _remindersContainer();
      addTearDown(container.dispose);
      final router =
          _router(initial: '/reminders', reminders: const RemindersScreen());
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container, child: _App(router)));
      await _settle(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);
      for (final day in ['Monday', 'Sunday']) {
        final rect = tester.getSemantics(find.bySemanticsLabel(day)).rect;
        expect(rect.shortestSide, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.text('Set reminder'));
      await _settle(tester);
      expect(find.text('Give the reminder a name first.'), findsOneWidget);
      expect(find.text('New reminder'), findsOneWidget, reason: 'still open');
      expect(container.read(remindersProvider), hasLength(1));

      await tester.enterText(find.byType(TextField), 'Take meds');
      await tester.pump();
      expect(find.text('Give the reminder a name first.'), findsNothing);
    });
  });
}
