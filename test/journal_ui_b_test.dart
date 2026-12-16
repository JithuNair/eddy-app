// PR B (UI audit items 18 and 19): Journal list polish.
//  - 18: the "today" CTA and the "Past date" tile share height and border,
//        and nothing breaks mid-word at 2x text.
//  - 19: at most one Drive banner shows for any sign-in / restore state.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:eddy/core/theme/app_theme.dart';
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/journal/providers/drive_backup_provider.dart';
import 'package:eddy/features/journal/screens/journal_screen.dart';
import 'package:eddy/features/journal/services/drive_backup_service.dart';

/// Never touches Google Sign-In; silent sign-in never resolves, so the
/// notifier keeps whatever state the test sets.
class _FakeDriveService extends DriveBackupService {
  @override
  Future<bool> signInSilently() => Completer<bool>().future;
  @override
  Future<bool> signInInteractive() async => false;
  @override
  bool get isSignedIn => false;
}

class _FixedDrive extends DriveBackupNotifier {
  _FixedDrive(DriveSignInStatus s) : super(_FakeDriveService()) {
    state = s;
  }
}

class _FixedRestore extends RestoreNotifier {
  _FixedRestore(Ref ref, RestoreStatus s) : super(_FakeDriveService(), ref) {
    state = s;
  }
  @override
  Future<void> checkAndRestore() async {}
}

/// The app font (Plus Jakarta Sans via google_fonts) is fetched at runtime
/// and is unavailable in tests, which would fall back to the square-glyph
/// test font and make every width check meaningless. Register the SDK's
/// bundled Roboto under the app's family name so text has real proportions.
Future<void> _loadProportionalFont() async {
  // flutter_tester lives in <sdk>/bin/cache/artifacts/engine/<platform>/.
  final artifacts =
      File(Platform.resolvedExecutable).parent.parent.parent.path;
  final fonts = '$artifacts${Platform.pathSeparator}material_fonts';
  Future<ByteData> read(String name) async {
    final f = File('$fonts${Platform.pathSeparator}$name');
    if (!f.existsSync()) {
      fail('Roboto not found at ${f.path}; cannot measure text widths.');
    }
    return ByteData.sublistView(await f.readAsBytes());
  }

  for (final family in [
    'PlusJakartaSans',
    'PlusJakartaSans_regular',
    'PlusJakartaSans_500',
    'PlusJakartaSans_600',
    'PlusJakartaSans_700',
  ]) {
    final loader = FontLoader(family)
      ..addFont(read('roboto-regular.ttf'))
      ..addFont(read('roboto-medium.ttf'))
      ..addFont(read('roboto-bold.ttf'));
    await loader.load();
  }
}

const _cta = ValueKey('journal-today-cta');
const _past = ValueKey('journal-past-date-tile');
const _banner = ValueKey('journal-drive-banner');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('eddy_journal_ui_b');
    Hive.init(hiveDir.path);
    await _loadProportionalFont();
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Future<void> pumpJournal(
    WidgetTester tester, {
    double textScale = 1.0,
    DriveSignInStatus drive = DriveSignInStatus.signedIn,
    RestoreStatus restore = RestoreStatus.done,
    bool light = false,
  }) async {
    // A typical 411x914dp phone.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1080 / 411;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        driveBackupProvider.overrideWith((ref) => _FixedDrive(drive)),
        restoreProvider.overrideWith((ref) => _FixedRestore(ref, restore)),
      ],
      child: MaterialApp(
        theme: light ? AppTheme.light : AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const JournalScreen(),
      ),
    ));
    await tester.pump();
  }

  /// Fails if any word in [finder]'s paragraphs is wider than its line box,
  /// which is when Flutter breaks a word in the middle.
  void expectNoMidWordBreak(WidgetTester tester, Finder finder) {
    final paragraphs = tester
        .renderObjectList<RenderParagraph>(
            find.descendant(of: finder, matching: find.byType(RichText)))
        .toList();
    expect(paragraphs, isNotEmpty);
    for (final p in paragraphs) {
      final span = p.text as TextSpan;
      // Icons render as a single glyph in RichText; they cannot wrap.
      if (span.style?.fontFamily == 'MaterialIcons') continue;
      final text = span.toPlainText();
      for (final word in text.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        final tp = TextPainter(
          text: TextSpan(text: word, style: span.style),
          textScaler: p.textScaler,
          textDirection: TextDirection.ltr,
        )..layout();
        // +10%: Plus Jakarta Sans runs a little wider than the Roboto
        // stand-in loaded for tests.
        expect(tp.width * 1.1, lessThanOrEqualTo(p.size.width),
            reason: '"$word" (from "$text") would break mid-word');
        tp.dispose();
      }
    }
  }

  group('item 18: today CTA and Past date tile', () {
    for (final light in [false, true]) {
      testWidgets(
          'equal heights, top edges and border at 1x '
          '(${light ? 'light' : 'dark'})', (tester) async {
        await pumpJournal(tester, light: light);

        final cta = tester.getRect(find.byKey(_cta));
        final past = tester.getRect(find.byKey(_past));
        expect(cta.height, past.height);
        expect(cta.top, past.top);

        BoxBorder borderOf(Key k) => (tester
                .widget<DecoratedBox>(find
                    .descendant(
                        of: find.byKey(k), matching: find.byType(DecoratedBox))
                    .first)
                .decoration as BoxDecoration)
            .border!;
        final ctaBorder = borderOf(_cta) as Border;
        final pastBorder = borderOf(_past) as Border;
        expect(ctaBorder, pastBorder);
        expect(ctaBorder.top.width, ColorTokens.tileBorderWidth);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('tap targets are at least 48dp', (tester) async {
      await pumpJournal(tester);
      for (final k in [_cta, _past]) {
        final s = tester.getSize(find.byKey(k));
        expect(s.height, greaterThanOrEqualTo(48));
        expect(s.width, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('1x: no mid-word break in the CTA or the tile',
        (tester) async {
      await pumpJournal(tester);
      expectNoMidWordBreak(tester, find.byKey(_cta));
      expectNoMidWordBreak(tester, find.byKey(_past));
    });

    testWidgets('2x: tiles stack full width, no overflow, no mid-word break',
        (tester) async {
      await pumpJournal(tester, textScale: 2.0);
      expect(tester.takeException(), isNull);

      final cta = tester.getRect(find.byKey(_cta));
      final past = tester.getRect(find.byKey(_past));
      expect(past.top, greaterThan(cta.bottom), reason: 'stacked');
      expect(past.width, cta.width, reason: 'same full width');

      expectNoMidWordBreak(tester, find.byKey(_cta));
      expectNoMidWordBreak(tester, find.byKey(_past));
    });
  });

  group('text contrast >= 4.5:1 (tokens, both themes)', () {
    for (final (name, t) in [('dark', ColorTokens.dark), ('light', ColorTokens.light)]) {
      Color on(Color fill) => Color.alphaBlend(fill, t.background);
      final pairs = {
        'CTA title textPrimary/journalSubtle': (t.textPrimary, t.journalSubtle),
        'CTA date textSecondary/journalSubtle': (t.textSecondary, t.journalSubtle),
        'Past date textSecondary/surfaceElevated': (t.textSecondary, t.surfaceElevated),
        'connect banner textSecondary/surfaceElevated': (t.textSecondary, t.surfaceElevated),
        'restore/progress banner journalText/journal@10%':
            (t.journalText, on(t.journal.withValues(alpha: 0.1))),
      };
      pairs.forEach((label, p) {
        test('$name: $label', () {
          expect(_contrast(p.$1, p.$2), greaterThanOrEqualTo(4.5));
        });
      });
    }
  });

  group('item 19: one Drive banner per state', () {
    test('selector never yields more than one banner, for every state', () {
      for (final empty in [true, false]) {
        for (final d in DriveSignInStatus.values) {
          for (final r in RestoreStatus.values) {
            final b = journalDriveBannerFor(
                journalEmpty: empty, drive: d, restore: r);
            // In-flight work always wins.
            if (r == RestoreStatus.checking || r == RestoreStatus.restoring) {
              expect(b, JournalDriveBanner.progress);
            } else if (d == DriveSignInStatus.signedOut) {
              expect(b, JournalDriveBanner.connect);
            } else if (!empty) {
              expect(b, JournalDriveBanner.none);
            }
          }
        }
      }
      // The two states that used to stack two banners on an empty journal.
      expect(
          journalDriveBannerFor(
              journalEmpty: true,
              drive: DriveSignInStatus.signedOut,
              restore: RestoreStatus.needsAuth),
          JournalDriveBanner.connect);
      expect(
          journalDriveBannerFor(
              journalEmpty: true,
              drive: DriveSignInStatus.signedIn,
              restore: RestoreStatus.idle),
          JournalDriveBanner.restore);
      expect(
          journalDriveBannerFor(
              journalEmpty: true,
              drive: DriveSignInStatus.signedIn,
              restore: RestoreStatus.done),
          JournalDriveBanner.none);
    });

    final cases = <(DriveSignInStatus, RestoreStatus, String?)>[
      // Device evidence (d29/l01): signed out + no token on an empty journal.
      (
        DriveSignInStatus.signedOut,
        RestoreStatus.needsAuth,
        'Back up or restore with Google Drive'
      ),
      (
        DriveSignInStatus.signedOut,
        RestoreStatus.idle,
        'Back up or restore with Google Drive'
      ),
      (DriveSignInStatus.signedIn, RestoreStatus.idle, 'Restore from Drive backup'),
      (DriveSignInStatus.unknown, RestoreStatus.needsAuth, 'Restore from Drive backup'),
      (DriveSignInStatus.signedOut, RestoreStatus.checking, 'Looking for your backup…'),
      (DriveSignInStatus.signedIn, RestoreStatus.restoring, 'Restoring your journal…'),
      (DriveSignInStatus.signedIn, RestoreStatus.done, null),
      (DriveSignInStatus.unknown, RestoreStatus.idle, null),
    ];
    for (final (drive, restore, copy) in cases) {
      testWidgets('empty journal, $drive + $restore → ${copy ?? 'no banner'}',
          (tester) async {
        await pumpJournal(tester, drive: drive, restore: restore);
        expect(find.byKey(_banner), copy == null ? findsNothing : findsOneWidget);
        if (copy != null) {
          expect(find.text(copy), findsOneWidget);
          expect(tester.getSize(find.byKey(_banner)).height,
              greaterThanOrEqualTo(48));
        }
        expect(find.text('Tap to enable Google Drive backup'), findsNothing);
      });
    }

    testWidgets('2x: the banner wraps without overflow', (tester) async {
      await pumpJournal(tester,
          textScale: 2.0,
          drive: DriveSignInStatus.signedOut,
          restore: RestoreStatus.needsAuth);
      expect(tester.takeException(), isNull);
      expect(find.byKey(_banner), findsOneWidget);
      expectNoMidWordBreak(tester, find.byKey(_banner));
    });
  });
}

// Contrast of the text on the tiles and banners this PR touches, measured on
// the colour the user actually sees (alpha fills blended onto the page).
double _lin(double v) =>
    v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
double _lum(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
double _contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
