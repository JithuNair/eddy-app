// P0-4: the Momentum "Today" toggle must be its own TalkBack node. A
// double-tap (SemanticsAction.tap) on it must mark/unmark today, and must
// not open the card's "..." options sheet, which is a separate node.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/features/momentum/screens/momentum_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('eddy_momentum_test');
    Hive.init(hiveDir.path);
    // In-memory box: writes made inside the fake-async test zone would never
    // flush to disk and Hive.close() in tearDownAll would hang.
    await Hive.openBox('habits', bytes: Uint8List(0));
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  testWidgets('Today toggle is its own semantics node and tap toggles it',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(theme: AppTheme.light, home: const MomentumScreen()),
    ));
    await tester.pumpAndSettle();

    final todayFinder = find.bySemanticsLabel('Today');
    final optionsFinder =
        find.bySemanticsLabel('Options for 30 mins of movement');
    expect(todayFinder, findsOneWidget);
    expect(optionsFinder, findsOneWidget);

    final today = tester.getSemantics(todayFinder);
    final options = tester.getSemantics(optionsFinder);

    for (final node in [
      today,
      options,
      tester.getSemantics(find.text('Tracker'))
    ]) {
      expect(node.rect.width, greaterThanOrEqualTo(48));
      expect(node.rect.height, greaterThanOrEqualTo(48));
    }

    // Separate nodes: Today is not merged into the card / options node.
    expect(today.id, isNot(options.id));
    expect(today.label, 'Today');
    expect(options.label, isNot(contains('Today')));
    expect(
      today,
      matchesSemantics(
        label: 'Today',
        hint: 'Mark 30 mins of movement done',
        isButton: true,
        hasToggledState: true,
        isToggled: false,
        hasTapAction: true,
      ),
    );
    expect(
      options,
      matchesSemantics(
        label: 'Options for 30 mins of movement',
        isButton: true,
        hasTapAction: true,
      ),
    );

    final owner = today.owner!;

    // TalkBack double-tap on Today marks today done, no options sheet.
    owner.performAction(today.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Today')),
      matchesSemantics(
        label: 'Today',
        hint: 'Mark 30 mins of movement not done',
        isButton: true,
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
      ),
    );

    // Second double-tap unmarks it.
    owner.performAction(
        tester.getSemantics(find.bySemanticsLabel('Today')).id,
        SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Today')),
      matchesSemantics(
        label: 'Today',
        hint: 'Mark 30 mins of movement done',
        isButton: true,
        hasToggledState: true,
        isToggled: false,
        hasTapAction: true,
      ),
    );

    final bounds = tester.getRect(todayFinder);
    for (final edge in [bounds.topLeft + const Offset(1, 1),
                        bounds.bottomRight - const Offset(1, 1)]) {
      await tester.tapAt(edge);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getSemantics(todayFinder).hint,
          edge == bounds.topLeft + const Offset(1, 1)
              ? 'Mark 30 mins of movement not done'
              : 'Mark 30 mins of movement done');
    }

    // The options node opens the sheet on its own.
    owner.performAction(options.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);

    for (final label in ['Rename', 'Delete habit']) {
      expect(tester.getSemantics(find.text(label)).rect.height,
          greaterThanOrEqualTo(48));
    }
    handle.dispose();
  });
}
