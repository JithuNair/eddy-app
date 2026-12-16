// PR A item 10 (QC hold): modal sheets and dialogs must follow a light/dark
// switch made while they are open. Foreground colours used to be read from
// the page context before the modal opened, while the surface followed the
// live theme, so "Choose from gallery" fell to ~1.1:1 after a switch.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';

import 'package:eddy/core/providers/theme_provider.dart';
import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/features/journal/screens/journal_entry_screen.dart';

import 'theme/contrast_test.dart' show contrast;

/// Theme mode driven by the app's real provider; tests set it directly.
class _TestThemeMode extends ThemeModeNotifier {
  _TestThemeMode(ThemeMode initial) {
    state = initial;
  }
  set mode(ThemeMode m) => state = m;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('eddy_live_theme_test');
    Hive.init(hiveDir.path);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
      'com.llfbandit.record/messages',
    ]) {
      messenger.setMockMethodCallHandler(
          MethodChannel(name), (call) async => null);
    }
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Future<_TestThemeMode> pumpEditor(
      WidgetTester tester, ThemeMode initial) async {
    final mode = _TestThemeMode(initial);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => context.push('/journal/entry/new_2026-12-16'),
                child: const Text('open editor'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/journal/entry/:entryId',
          builder: (_, state) =>
              JournalEntryScreen(entryId: state.pathParameters['entryId']!),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [themeModeProvider.overrideWith((ref) => mode)],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ref.watch(themeModeProvider),
          routerConfig: router,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open editor'));
    await tester.pumpAndSettle();
    expect(find.byType(JournalEntryScreen), findsOneWidget);
    return mode;
  }

  Color surfaceOf(WidgetTester tester, Finder modal) => tester
      .widget<Material>(
          find.descendant(of: modal, matching: find.byType(Material)).first)
      .color!;

  Color textColor(WidgetTester tester, String text) =>
      tester.widget<Text>(find.text(text)).style!.color!;

  Color iconColor(WidgetTester tester, IconData icon) =>
      tester.widget<Icon>(find.byIcon(icon)).color!;

  void expectReadable(WidgetTester tester, Finder modal, String phase,
      {required List<String> texts, List<IconData> icons = const []}) {
    final bg = surfaceOf(tester, modal);
    for (final t in texts) {
      expect(contrast(textColor(tester, t), bg), greaterThanOrEqualTo(4.5),
          reason: '"$t" on $bg ($phase)');
    }
    for (final i in icons) {
      expect(contrast(iconColor(tester, i), bg), greaterThanOrEqualTo(4.5),
          reason: 'icon $i on $bg ($phase)');
    }
  }

  for (final (from, to) in [
    (ThemeMode.light, ThemeMode.dark),
    (ThemeMode.dark, ThemeMode.light),
  ]) {
    testWidgets('photo sheet stays readable: ${from.name} -> ${to.name}',
        (tester) async {
      final mode = await pumpEditor(tester, from);
      await tester.tap(find.byIcon(Icons.add_photo_alternate_outlined));
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);

      const texts = ['Choose from gallery', 'Take a photo'];
      const icons = [Icons.photo_library_outlined, Icons.camera_alt_outlined];
      expectReadable(tester, sheet, 'before', texts: texts, icons: icons);
      final before = surfaceOf(tester, sheet);

      mode.mode = to; // flip the theme with the sheet open
      await tester.pumpAndSettle();
      expect(surfaceOf(tester, sheet), isNot(before),
          reason: 'surface follows the live theme');
      expectReadable(tester, sheet, 'after', texts: texts, icons: icons);
    });

    testWidgets('discard dialog stays readable: ${from.name} -> ${to.name}',
        (tester) async {
      final mode = await pumpEditor(tester, from);
      await tester.enterText(find.byType(TextField).last, 'Unsaved thought');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);

      const texts = [
        'Discard changes?',
        'Your unsaved changes will be lost.',
        'Keep editing',
      ];
      expectReadable(tester, dialog, 'before', texts: texts);
      final before = surfaceOf(tester, dialog);

      mode.mode = to;
      await tester.pumpAndSettle();
      expect(surfaceOf(tester, dialog), isNot(before));
      expectReadable(tester, dialog, 'after', texts: texts);
    });
  }
}
