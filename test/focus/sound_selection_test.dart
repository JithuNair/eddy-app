// Item 20: Focus sound chips wrap (no clipped or hidden chips), are 48dp
// targets, and the selected sound is saved and restored.
import 'dart:io';

import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/focus/models/sound_option.dart';
import 'package:eddy/features/focus/providers/sound_provider.dart';
import 'package:eddy/features/focus/services/sound_prefs_store.dart';
import 'package:eddy/features/focus/widgets/sound_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:just_audio/just_audio.dart';

import '../theme/contrast_test.dart' show contrast;
import '../regulate/sigh_test_utils.dart' show midWordBreaks, paragraphsUnder;

class MemorySoundPrefs implements SoundPrefsStore {
  SoundPrefs? saved;
  int writes = 0;
  MemorySoundPrefs([this.saved]);

  @override
  Future<SoundPrefs?> load() async => saved;

  @override
  Future<void> save(SoundPrefs prefs) async {
    writes++;
    saved = prefs;
  }
}

/// No platform audio in tests.
class FakePlayer implements AudioPlayer {
  @override
  Stream<PlaybackEvent> get playbackEventStream => const Stream.empty();
  @override
  Stream<ProcessingState> get processingStateStream => const Stream.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SoundNotifier _notifier(SoundPrefsStore prefs) =>
    SoundNotifier(prefs: prefs, player: FakePlayer());

Future<void> _pumpPicker(WidgetTester tester, MemorySoundPrefs prefs,
    {double scale = 1.0, Brightness brightness = Brightness.dark}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    // A fresh scope = the app coming back to Focus with nothing in memory.
    key: UniqueKey(),
    overrides: [soundProvider.overrideWith((ref) => _notifier(prefs))],
    child: MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        extensions: [
          brightness == Brightness.dark ? ColorTokens.dark : ColorTokens.light
        ],
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      // Same 24dp column padding as the Focus screen.
      home: const Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 32, 24, 0),
            child: SoundPicker(),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

const _labels = [
  'None',
  'Brown Noise',
  'Rain',
  'Nature',
  'Café',
  'Vinyl Crackle',
  'Music Stream',
];

bool _isSelected(WidgetTester tester, String label) => tester
    .widget<Semantics>(find
        .ancestor(of: find.text(label), matching: find.byType(Semantics))
        .first)
    .properties
    .selected!;

void main() {
  group('SoundNotifier persistence', () {
    test('saves the picked sound and restores it in a new session', () async {
      final prefs = MemorySoundPrefs();
      final a = _notifier(prefs);
      await Future<void>.delayed(Duration.zero);
      expect(a.state.selected.id, 'none');
      await a.select(kBundledSounds.firstWhere((s) => s.id == 'rain'));
      expect(prefs.saved!.selectedId, 'rain');
      a.dispose();

      final b = _notifier(prefs);
      await Future<void>.delayed(Duration.zero);
      expect(b.state.selected.id, 'rain');
      b.dispose();
    });

    test('restores the music stream with its custom URL', () async {
      final prefs = MemorySoundPrefs();
      final a = _notifier(prefs);
      await a.setCustomStreamUrl('https://example.com/radio');
      a.dispose();

      final b = _notifier(prefs);
      await Future<void>.delayed(Duration.zero);
      expect(b.state.selected.source, SoundSource.stream);
      expect(b.state.selected.streamUrl, 'https://example.com/radio');
      expect(b.state.customStreamUrl, 'https://example.com/radio');
      b.dispose();
    });

    test('a pick made before the restore finishes wins', () async {
      final prefs = MemorySoundPrefs(const SoundPrefs(selectedId: 'rain'));
      final n = _notifier(prefs);
      await n.select(kBundledSounds.firstWhere((s) => s.id == 'cafe'));
      await Future<void>.delayed(Duration.zero);
      expect(n.state.selected.id, 'cafe');
      n.dispose();
    });

    test('unknown saved id falls back to the default', () async {
      final n =
          _notifier(MemorySoundPrefs(const SoundPrefs(selectedId: 'gone')));
      await Future<void>.delayed(Duration.zero);
      expect(n.state.selected.id, 'none');
      n.dispose();
    });
  });

  group('HiveSoundPrefsStore', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('eddy_focus_prefs');
      Hive.init(dir.path);
    });
    tearDown(() async {
      await Hive.deleteFromDisk();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('round-trips across an app restart', () async {
      expect(await HiveSoundPrefsStore().load(), isNull);
      await HiveSoundPrefsStore().save(const SoundPrefs(
          selectedId: 'stream', customStreamUrl: 'https://example.com/a'));
      await Hive.close();
      Hive.init(dir.path);
      final loaded = await HiveSoundPrefsStore().load();
      expect(loaded!.selectedId, 'stream');
      expect(loaded.customStreamUrl, 'https://example.com/a');
    });
  });

  group('SoundPicker', () {
    testWidgets('stream details follow saved selection without exposing URL',
        (tester) async {
      final prefs = MemorySoundPrefs();
      await _pumpPicker(tester, prefs, scale: 2);
      await tester.tap(find.text('Music Stream'));
      await tester.pumpAndSettle();
      expect(find.text('Lofi stream'), findsOneWidget);
      expect(find.textContaining('Use default'), findsNothing);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(TextField), 'https://example.com/radio');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await _pumpPicker(tester, prefs, brightness: Brightness.light);
      expect(find.text('Custom stream'), findsOneWidget);
      expect(find.textContaining('https://'), findsNothing);
      await tester.tap(find.textContaining('Use default'));
      await tester.pumpAndSettle();
      expect(find.text('Lofi stream'), findsOneWidget);
    });
    for (final scale in [1.0, 2.0]) {
      testWidgets('all 7 chips fully on screen, >= 48dp, no clip (x$scale)',
          (tester) async {
        await _pumpPicker(tester, MemorySoundPrefs(), scale: scale);
        expect(tester.takeException(), isNull);
        final wrap = tester.getRect(find.byKey(soundChipWrapKey));
        expect(wrap.left, 24);
        const screenRight = 411.43 - 24; // column padding edge
        expect(wrap.right, lessThanOrEqualTo(screenRight));
        for (final l in _labels) {
          final chip = find
              .ancestor(
                  of: find.text(l), matching: find.byType(GestureDetector))
              .first;
          final r = tester.getRect(chip);
          expect(r.left, greaterThanOrEqualTo(wrap.left), reason: l);
          expect(r.right, lessThanOrEqualTo(screenRight), reason: l);
          expect(r.height, greaterThanOrEqualTo(48), reason: l);
          expect(r.width, greaterThanOrEqualTo(48), reason: l);
        }
        expect(find.byType(ListView), findsNothing,
            reason: 'no sideways scroller hiding chips');
        // Real fonts are narrower than the 1em test glyphs, so a pass here
        // is conservative.
        expect(
            midWordBreaks(
                paragraphsUnder(tester, find.byKey(soundChipWrapKey))),
            isEmpty);
      });
    }

    testWidgets('selection is restored when coming back to Focus',
        (tester) async {
      final prefs = MemorySoundPrefs();
      await _pumpPicker(tester, prefs);
      expect(_isSelected(tester, 'None'), isTrue);
      await tester.tap(find.text('Vinyl Crackle'));
      await tester.pump(const Duration(seconds: 2));
      expect(_isSelected(tester, 'Vinyl Crackle'), isTrue);
      expect(prefs.saved!.selectedId, 'vinyl');

      // Leave and come back with a fresh provider scope.
      await tester.pumpWidget(const SizedBox());
      await _pumpPicker(tester, prefs);
      expect(_isSelected(tester, 'Vinyl Crackle'), isTrue);
      expect(_isSelected(tester, 'None'), isFalse);
      // The restored chip is visible without scrolling.
      final r = tester.getRect(find.text('Vinyl Crackle'));
      expect(r.right, lessThanOrEqualTo(411.43 - 24));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('selected chip text meets 4.5:1 on its fill (both themes)',
        (tester) async {
      for (final b in Brightness.values) {
        await _pumpPicker(tester, MemorySoundPrefs(), brightness: b);
        final t = b == Brightness.dark ? ColorTokens.dark : ColorTokens.light;
        final text = tester.widget<Text>(find.text('None'));
        expect(text.style!.color, t.focusText);
        expect(contrast(t.focusText, t.focusSubtle), greaterThanOrEqualTo(4.5));
        final unselected = tester.widget<Text>(find.text('Rain'));
        expect(unselected.style!.color, t.textSecondary);
        expect(contrast(t.textSecondary, t.surface), greaterThanOrEqualTo(4.5));
      }
      await tester.pumpWidget(const SizedBox());
    });
  });
}
