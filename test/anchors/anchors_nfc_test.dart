import 'dart:io';
import 'dart:typed_data';

import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/anchors/models/anchor.dart';
import 'package:eddy/features/anchors/models/anchor_action.dart';
import 'package:eddy/features/anchors/providers/anchors_provider.dart';
import 'package:eddy/features/anchors/screens/anchors_screen.dart';
import 'package:eddy/features/anchors/services/anchors_store.dart';
import 'package:eddy/features/anchors/services/nfc_tag_service.dart';
import 'package:eddy/features/reminders/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_manager/nfc_manager.dart';

import '../proportional_font.dart';

class _FakeNdefHandle implements NdefTagHandle {
  @override
  final bool isWritable;
  @override
  final NdefMessage? cachedMessage;
  final bool throwOnWrite;
  final List<NdefMessage> writes = [];

  _FakeNdefHandle({
    this.isWritable = true,
    this.cachedMessage,
    this.throwOnWrite = false,
  });

  @override
  Future<void> write(NdefMessage message) async {
    writes.add(message);
    if (throwOnWrite) {
      throw StateError('Tag lost');
    }
  }
}

class _FakeBridge implements NfcPlatformBridge {
  NfcAvailability availability;
  bool waterNagActive;
  Future<void> Function(DiscoveredNfcTag)? activeOnTag;
  int openSettingsCalls = 0;
  int startNagCalls = 0;
  int stopNagCalls = 0;
  void Function(bool)? _nagHandler;

  _FakeBridge({
    this.availability = NfcAvailability.enabled,
    this.waterNagActive = false,
  });

  Future<void> simulateTagScan(DiscoveredNfcTag tag) async {
    await activeOnTag?.call(tag);
  }

  @override
  Future<NfcAvailability> getAvailability() async => availability;

  @override
  Future<NfcIntentPayload?> getInitialIntentPayload() async => null;

  @override
  Future<bool> isWaterNagActive() async => waterNagActive;

  @override
  Future<void> openNfcSettings() async {
    openSettingsCalls++;
  }

  @override
  void setIntentHandler(Future<void> Function(NfcIntentPayload) handler) {}

  @override
  void setWaterNagStateHandler(void Function(bool active) handler) {
    _nagHandler = handler;
  }

  @override
  Future<void> startSession(
      Future<void> Function(DiscoveredNfcTag tag) onTag) async {
    activeOnTag = onTag;
  }

  @override
  Future<void> stopSession() async {
    activeOnTag = null;
  }

  @override
  Future<void> startWaterNag({
    required String confirmTagKey,
    required String salt,
    int maxMinutes = 3,
  }) async {
    startNagCalls++;
    waterNagActive = true;
    _nagHandler?.call(true);
  }

  @override
  Future<void> stopWaterNag() async {
    stopNagCalls++;
    waterNagActive = false;
    _nagHandler?.call(false);
  }
}

class _FakeNotifications implements NotificationService {
  String? activeTitle;
  int dismissCalls = 0;
  int snoozeCalls = 0;
  int fireCalls = 0;

  @override
  Future<String?> dismissActiveReminderNotifications() async {
    dismissCalls++;
    final t = activeTitle;
    activeTitle = null;
    return t;
  }

  @override
  Future<void> scheduleSnooze(String title, int minutes,
      {bool loud = true}) async {
    snoozeCalls++;
  }

  @override
  Future<void> fireOneShotReminder({
    required String title,
    String? body,
    int delayMinutes = 0,
    bool loud = true,
  }) async {
    fireCalls++;
  }

  @override
  Future<bool> notificationsEnabled() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await loadProportionalFont();
  });

  group('Ndef write at pairing', () {
    const salt = '00112233445566778899aabbccddeeff';
    final uid = Uint8List.fromList([0x04, 0xA1, 0xB2, 0xC3]);

    test('empty NDEF tag writes eddy://anchor?id=<id> once', () async {
      final ndef = _FakeNdefHandle(isWritable: true, cachedMessage: null);
      var replacePrompted = 0;
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a1',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: ndef),
        confirmReplace: () async {
          replacePrompted++;
          return false;
        },
      );

      expect(replacePrompted, 0);
      expect(ndef.writes, hasLength(1));
      final uri =
          NfcPairingProcessor.decodeUriRecord(ndef.writes.single.records.single);
      expect(uri, 'eddy://anchor?id=a1');
      expect(out.status, PairingWriteStatus.ready);
      expect(out.message, 'Tag ready — works even when Eddy is closed.');
      expect(out.tagHint, 'B2C3');
      expect(out.tagKey, isNot('04a1b2c3'));
    });

    test('existing eddy://anchor NDEF tag overwrites once without prompt',
        () async {
      final existing = NdefMessage([
        NdefRecord.createUri(Uri.parse('eddy://anchor?id=old')),
      ]);
      final ndef = _FakeNdefHandle(isWritable: true, cachedMessage: existing);
      var replacePrompted = 0;
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a2',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: ndef),
        confirmReplace: () async {
          replacePrompted++;
          return false;
        },
      );

      expect(replacePrompted, 0);
      expect(ndef.writes, hasLength(1));
      expect(out.status, PairingWriteStatus.ready);
    });

    test('unrelated NDEF content: Cancel skips write and saves open-app-only',
        () async {
      final existing = NdefMessage([NdefRecord.createText('Hello world')]);
      final ndef = _FakeNdefHandle(isWritable: true, cachedMessage: existing);
      var replacePrompted = 0;
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a3',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: ndef),
        confirmReplace: () async {
          replacePrompted++;
          return false;
        },
      );

      expect(replacePrompted, 1);
      expect(ndef.writes, isEmpty);
      expect(out.status, PairingWriteStatus.openAppOnly);
      expect(
        out.message,
        "Saved. This tag wasn't written, so it will only run while Eddy is open.",
      );
    });

    test('mixed NDEF records (eddy + other) still prompts Replace', () async {
      final existing = NdefMessage([
        NdefRecord.createUri(Uri.parse('eddy://anchor?id=old')),
        NdefRecord.createText('extra'),
      ]);
      final ndef = _FakeNdefHandle(isWritable: true, cachedMessage: existing);
      var replacePrompted = 0;
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a4',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: ndef),
        confirmReplace: () async {
          replacePrompted++;
          return true;
        },
      );

      expect(replacePrompted, 1);
      expect(ndef.writes, hasLength(1));
      expect(out.status, PairingWriteStatus.ready);
    });

    test('tag loss on Replace falls back to open-app-only without retry',
        () async {
      final existing = NdefMessage([NdefRecord.createText('Other')]);
      final ndef = _FakeNdefHandle(
        isWritable: true,
        cachedMessage: existing,
        throwOnWrite: true,
      );
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a5',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: ndef),
        confirmReplace: () async => true,
      );

      expect(ndef.writes, hasLength(1));
      expect(out.status, PairingWriteStatus.openAppOnly);
    });

    test('non-NDEF card never calls write() and saves open-app-only', () async {
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a6',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: null),
        confirmReplace: () async => true,
      );

      expect(out.status, PairingWriteStatus.openAppOnly);
      expect(
        out.message,
        "Saved. This tag wasn't written, so it will only run while Eddy is open.",
      );
    });

    test('read-only NDEF tag never calls write() and saves open-app-only',
        () async {
      final ndef = _FakeNdefHandle(
        isWritable: false,
        cachedMessage: NdefMessage([NdefRecord.createText('locked')]),
      );
      final out = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: 'a7',
        tag: DiscoveredNfcTag(uidBytes: uid, ndef: ndef),
        confirmReplace: () async => true,
      );

      expect(ndef.writes, isEmpty);
      expect(out.status, PairingWriteStatus.openAppOnly);
    });
  });

  group('Privacy & Tier 2 flag', () {
    test('Tier 2 flag is false and hidden from availableTypes', () {
      expect(kEnableAnchorAppPause, isFalse);
      expect(FeatureFlags.anchorAppPause, isFalse);
      expect(
        AnchorAction.availableTypes,
        isNot(contains(AnchorActionType.pauseSocialStub)),
      );
    });

    test('DriveBackupService contains zero anchors/tagKey references', () {
      final source = File(
        'lib/features/journal/services/drive_backup_service.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('anchors')));
      expect(source, isNot(contains('tagKey')));
    });
  });

  group('AnchorsScreen & Editor UI', () {
    Widget wrapApp(
      ProviderContainer container, {
      Brightness brightness = Brightness.dark,
      double textScale = 1.0,
      bool disableAnimations = false,
      Size size = const Size(360, 800),
    }) {
      final tokens =
          brightness == Brightness.dark ? ColorTokens.dark : ColorTokens.light;
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(
            brightness: brightness,
            fontFamily: 'PlusJakartaSans',
            extensions: [tokens],
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: size,
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          home: const AnchorsScreen(),
        ),
      );
    }

    testWidgets('duplicate tag warning and Move to this anchor', (tester) async {
      final uid = Uint8List.fromList([0x04, 0x12, 0x34, 0xAB]);
      const salt = '00112233445566778899aabbccddeeff';
      final tagKey = AnchorsStore.computeTagKeyForUid(salt, uid);
      final store = MemoryAnchorsStore(
        salt: salt,
        initial: [
          Anchor(
            id: 'existing1',
            name: 'Desk tag',
            tagKey: tagKey,
            tagHint: '34AB',
            actions: const [
              AnchorAction(type: AnchorActionType.dismissReminder),
            ],
            createdAtMs: 1,
          ),
        ],
      );
      final bridge = _FakeBridge();
      final container = ProviderContainer(overrides: [
        anchorsStoreProvider.overrideWithValue(store),
        nfcPlatformBridgeProvider.overrideWithValue(bridge),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(wrapApp(container));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Bedside tag');
      await tester.tap(find.text('Link a tag'));
      await tester.pumpAndSettle();
      expect(find.text('Hold your phone to the tag'), findsOneWidget);

      await bridge.simulateTagScan(
        DiscoveredNfcTag(
          uidBytes: uid,
          ndef: _FakeNdefHandle(isWritable: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Already linked to "Desk tag"'), findsOneWidget);
      await tester.tap(find.text('Move to this anchor'));
      await tester.pumpAndSettle();
      expect(find.text('Tag linked (••••34AB)'), findsOneWidget);

      // Add action — verify Tier 2 is hidden.
      await tester.tap(find.text('Add action'));
      await tester.pumpAndSettle();
      expect(find.text('Pause social apps'), findsNothing);
      await tester.tap(find.text('Cancel Eddy reminder'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save anchor'));
      await tester.pumpAndSettle();

      final list = container.read(anchorsProvider).anchors;
      expect(list, hasLength(2));
      expect(list.firstWhere((a) => a.id == 'existing1').tagKey, isEmpty);
      expect(list.firstWhere((a) => a.name == 'Bedside tag').tagKey, tagKey);
    });

    testWidgets('Delete + 5s Undo from swipe and edit sheet', (tester) async {
      const anchor = Anchor(
        id: 'a1',
        name: 'Morning tag',
        tagKey: 'k1',
        tagHint: 'A1B2',
        actions: [AnchorAction(type: AnchorActionType.snoozeReminder)],
        createdAtMs: 1,
      );
      final store = MemoryAnchorsStore(initial: [anchor]);
      final bridge = _FakeBridge();
      final container = ProviderContainer(overrides: [
        anchorsStoreProvider.overrideWithValue(store),
        nfcPlatformBridgeProvider.overrideWithValue(bridge),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(wrapApp(container));
      await tester.pumpAndSettle();

      // Swipe delete + Undo
      await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Deleted "Morning tag"'), findsOneWidget);
      expect(container.read(anchorsProvider).anchors, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(anchorsProvider).anchors, hasLength(1));

      // Edit sheet Delete anchor + Undo
      await tester.tap(find.text('Morning tag'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete anchor'));
      await tester.tap(find.text('Delete anchor'));
      await tester.pumpAndSettle();
      expect(find.text('Deleted "Morning tag"'), findsOneWidget);
      expect(container.read(anchorsProvider).anchors, isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(anchorsProvider).anchors, hasLength(1));
    });

    testWidgets('2.0x text scale, reduced motion, and NFC-off banner',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final brightness in Brightness.values) {
        final store = MemoryAnchorsStore();
        final bridge = _FakeBridge(availability: NfcAvailability.disabled);
        final container = ProviderContainer(overrides: [
          anchorsStoreProvider.overrideWithValue(store),
          nfcPlatformBridgeProvider.overrideWithValue(bridge),
        ]);

        await tester.pumpWidget(
          wrapApp(
            container,
            brightness: brightness,
            textScale: 2.0,
            disableAnimations: true,
          ),
        );
        await container.read(anchorsProvider.notifier).refreshStatus();
        await tester.pumpAndSettle();

        expect(find.text('NFC is off'), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
        expect(find.text('No anchors yet'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Open settings'));
        expect(bridge.openSettingsCalls, 1);

        container.dispose();
      }
    });

    test('waterNag confirm tag stops active nag and reminders actions behave safely',
        () async {
      const salt = '00112233445566778899aabbccddeeff';
      final confirmKey = AnchorsStore.computeTagKeyForId(salt, 'tagB');
      final startKey = AnchorsStore.computeTagKeyForId(salt, 'tagA');
      final store = MemoryAnchorsStore(
        salt: salt,
        initial: [
          Anchor(
            id: 'water1',
            name: 'Water',
            tagKey: startKey,
            tagHint: 'TAGA',
            actions: [
              AnchorAction(
                type: AnchorActionType.waterNag,
                params: {
                  'confirmTagKey': confirmKey,
                  'confirmTagHint': 'TAGB',
                },
              ),
            ],
            createdAtMs: 1,
          ),
          Anchor(
            id: 'rem1',
            name: 'Dismiss',
            tagKey: AnchorsStore.computeTagKeyForId(salt, 'tagC'),
            tagHint: 'TAGC',
            actions: const [
              AnchorAction(type: AnchorActionType.dismissReminder),
            ],
            createdAtMs: 2,
          ),
        ],
      );
      final bridge = _FakeBridge();
      final notifications = _FakeNotifications();
      final container = ProviderContainer(overrides: [
        anchorsStoreProvider.overrideWithValue(store),
        nfcPlatformBridgeProvider.overrideWithValue(bridge),
        anchorNotificationsProvider.overrideWithValue(notifications),
      ]);
      addTearDown(container.dispose);

      final notifier = container.read(anchorsProvider.notifier);

      final startRes = await notifier.handleTag(anchorId: 'tagA');
      expect(startRes.matched, isTrue);
      expect(bridge.startNagCalls, 1);
      expect(container.read(anchorsProvider).waterNagActive, isTrue);

      final stopRes = await notifier.handleTag(anchorId: 'tagB');
      expect(stopRes.matched, isTrue);
      expect(stopRes.message, 'Water check-in complete');
      expect(bridge.stopNagCalls, 1);
      expect(container.read(anchorsProvider).waterNagActive, isFalse);

      final noneActive = await notifier.handleTag(anchorId: 'tagC');
      expect(noneActive.message, 'No active Eddy reminder right now');
    });

    testWidgets('Active Water Nag card shows when active and Stop clears it',
        (tester) async {
      final store = MemoryAnchorsStore();
      final bridge = _FakeBridge(waterNagActive: true);
      final container = ProviderContainer(overrides: [
        anchorsStoreProvider.overrideWithValue(store),
        nfcPlatformBridgeProvider.overrideWithValue(bridge),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(wrapApp(container));
      await tester.pumpAndSettle();

      expect(find.text('Water check-in active'), findsOneWidget);
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(bridge.stopNagCalls, 1);
      expect(find.text('Water check-in active'), findsNothing);
    });

    testWidgets(
        'editor Replace dialog: Cancel/dismiss skips write; Replace writes once',
        (tester) async {
      final uid = Uint8List.fromList([0x04, 0xDE, 0xAD, 0xBE]);
      final store = MemoryAnchorsStore();
      final bridge = _FakeBridge();
      final container = ProviderContainer(overrides: [
        anchorsStoreProvider.overrideWithValue(store),
        nfcPlatformBridgeProvider.overrideWithValue(bridge),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(wrapApp(container));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      // 1) Scan unrelated NDEF tag -> tap Cancel
      await tester.tap(find.text('Link a tag'));
      await tester.pumpAndSettle();
      final ndefCancel = _FakeNdefHandle(
        isWritable: true,
        cachedMessage: NdefMessage([NdefRecord.createText('Other')]),
      );
      final cancelScanFuture = bridge.simulateTagScan(
        DiscoveredNfcTag(uidBytes: uid, ndef: ndefCancel),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('This tag already has data. Replace it?'),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await cancelScanFuture;
      await tester.pumpAndSettle();
      expect(ndefCancel.writes, isEmpty);
      expect(
        find.text(
          "Saved. This tag wasn't written, so it will only run while Eddy is open.",
        ),
        findsOneWidget,
      );

      // 2) Change tag -> scan unrelated NDEF tag -> tap Replace
      await tester.tap(find.text('Change tag'));
      await tester.pumpAndSettle();
      final ndefReplace = _FakeNdefHandle(
        isWritable: true,
        cachedMessage: NdefMessage([NdefRecord.createText('Other')]),
      );
      final replaceScanFuture = bridge.simulateTagScan(
        DiscoveredNfcTag(uidBytes: uid, ndef: ndefReplace),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await replaceScanFuture;
      await tester.pumpAndSettle();
      expect(ndefReplace.writes, hasLength(1));
      expect(
        find.text('Tag ready — works even when Eddy is closed.'),
        findsOneWidget,
      );
    });
  });
}
