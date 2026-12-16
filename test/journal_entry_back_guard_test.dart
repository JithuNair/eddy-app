// P0-2: the journal editor must not silently drop unsaved writing when the
// user presses the system Back button (or uses the back gesture).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';

import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/features/journal/screens/journal_entry_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('eddy_journal_test');
    Hive.init(hiveDir.path);

    // The editor constructs audio recorder/player plugins in its state. They
    // have no platform side in the VM test runner, so answer every plugin
    // channel call with null instead of throwing MissingPluginException.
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

  Future<void> pumpEditor(WidgetTester tester) async {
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
      child: MaterialApp.router(
        theme: AppTheme.dark,
        routerConfig: router,
      ),
    ));
    await tester.tap(find.text('open editor'));
    await tester.pumpAndSettle();
    expect(find.byType(JournalEntryScreen), findsOneWidget);
  }

  testWidgets('Large text keeps Save inset and date visible', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(411, 914);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpEditor(tester);
    expect(tester.getRect(find.text('Save')).right, lessThanOrEqualTo(395));
    expect(tester.getSemantics(find.byIcon(Icons.add_photo_alternate_outlined)).label, 'Add photo');
    expect(tester.getRect(find.text('Wednesday, December 16')).bottom,
        lessThan(914));
    expect(tester.takeException(), isNull);
  });

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  // P1-17: no field is focused (keyboard closed) when the editor opens.
  bool anyEditorFieldFocused(WidgetTester tester) => tester
      .widgetList<EditableText>(find.byType(EditableText))
      .any((e) => e.focusNode.hasFocus);

  Finder editableWithHint(String hint) => find.descendant(
      of: find.ancestor(of: find.text(hint), matching: find.byType(TextField)),
      matching: find.byType(EditableText));

  EditableText fieldWithHint(WidgetTester tester, String hint) =>
      tester.widget<EditableText>(editableWithHint(hint));

  const bodyHint = 'Write anything... no limits, no judgement.';

  testWidgets('editor opens with no field focused (P1-17)', (tester) async {
    await pumpEditor(tester);
    // Let any post-frame callback run.
    await tester.pump(const Duration(milliseconds: 500));
    expect(anyEditorFieldFocused(tester), isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.testTextInput.hasAnyClients, isFalse);
  });

  testWidgets('tapping a field focuses it; tapping outside unfocuses',
      (tester) async {
    await pumpEditor(tester);

    await tester.tap(editableWithHint(bodyHint));
    await tester.pump();
    expect(fieldWithHint(tester, bodyHint).focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(editableWithHint('Heading (optional)'));
    await tester.pump();
    expect(fieldWithHint(tester, 'Heading (optional)').focusNode.hasFocus,
        isTrue);
    expect(fieldWithHint(tester, bodyHint).focusNode.hasFocus, isFalse);

    await tester.tap(editableWithHint('Subheading (optional)'));
    await tester.pump();
    expect(fieldWithHint(tester, 'Subheading (optional)').focusNode.hasFocus,
        isTrue);

    // Tap on empty editor space (below the divider, left of the body text).
    final divider = tester.getRect(find.byType(Divider).first);
    await tester.tapAt(Offset(divider.left - 12, divider.center.dy));
    await tester.pump();
    expect(anyEditorFieldFocused(tester), isFalse);
  });

  testWidgets('focus without typing keeps the editor clean for Back (P0-2)',
      (tester) async {
    await pumpEditor(tester);
    await tester.tap(editableWithHint(bodyHint));
    await tester.pump();
    await systemBack(tester);

    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(JournalEntryScreen), findsNothing);
  });

  testWidgets('clean editor: system Back closes without a prompt',
      (tester) async {
    await pumpEditor(tester);
    await systemBack(tester);

    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(JournalEntryScreen), findsNothing);
    expect(find.text('open editor'), findsOneWidget);
  });

  testWidgets('dirty editor: system Back asks before discarding',
      (tester) async {
    await pumpEditor(tester);
    await tester.enterText(find.byType(TextField).last, 'Unsaved thought');
    await tester.pump();

    // Back is blocked and the confirm dialog appears.
    await systemBack(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.byType(JournalEntryScreen), findsOneWidget);

    // "Keep editing" keeps the text and stays on the editor.
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(JournalEntryScreen), findsOneWidget);
    expect(find.text('Unsaved thought'), findsOneWidget);

    // Back again, then "Discard" leaves the editor.
    await systemBack(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(JournalEntryScreen), findsNothing);
    expect(find.text('open editor'), findsOneWidget);
  });
}
