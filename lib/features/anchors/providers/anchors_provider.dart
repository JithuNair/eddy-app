import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../focus/models/sound_option.dart';
import '../../focus/providers/focus_timer_provider.dart';
import '../../focus/providers/sound_provider.dart';
import '../../reminders/services/notification_service.dart';
import '../models/anchor.dart';
import '../models/anchor_action.dart';
import '../services/anchors_store.dart';
import '../services/nfc_tag_service.dart';

class AnchorsState {
  final List<Anchor> anchors;
  final NfcAvailability availability;
  final bool waterNagActive;
  final bool loaded;

  const AnchorsState({
    this.anchors = const [],
    this.availability = NfcAvailability.unsupported,
    this.waterNagActive = false,
    this.loaded = false,
  });

  AnchorsState copyWith({
    List<Anchor>? anchors,
    NfcAvailability? availability,
    bool? waterNagActive,
    bool? loaded,
  }) {
    return AnchorsState(
      anchors: anchors ?? this.anchors,
      availability: availability ?? this.availability,
      waterNagActive: waterNagActive ?? this.waterNagActive,
      loaded: loaded ?? this.loaded,
    );
  }
}

class TagExecutionResult {
  final bool matched;
  final bool unassigned;
  final String? unassignedTagKey;
  final String? unassignedTagHint;
  final String? message;
  final bool navigateToFocusSession;

  const TagExecutionResult({
    this.matched = false,
    this.unassigned = false,
    this.unassignedTagKey,
    this.unassignedTagHint,
    this.message,
    this.navigateToFocusSession = false,
  });
}

class AnchorsNotifier extends StateNotifier<AnchorsState> {
  final Ref _ref;
  final AnchorsStore _store;
  final NfcPlatformBridge _bridge;
  final NotificationService _notifications;

  Future<void>? _initFuture;
  String? _salt;

  AnchorsNotifier(
    this._ref, {
    AnchorsStore? store,
    NfcPlatformBridge? bridge,
    NotificationService? notifications,
  })  : _store = store ?? HiveAnchorsStore(),
        _bridge = bridge ?? MethodChannelNfcBridge(),
        _notifications = notifications ?? NotificationService.instance,
        super(const AnchorsState()) {
    _bridge.setWaterNagStateHandler((active) {
      if (mounted) {
        state = state.copyWith(waterNagActive: active);
      }
    });
    ensureLoaded();
  }

  Future<void> ensureLoaded() => _initFuture ??= _load();

  Future<void> _load() async {
    final salt = await _store.getOrCreateSalt();
    _salt = salt;
    final items = await _store.loadAll();
    final results = await Future.wait([
      _bridge.getAvailability(),
      _bridge.isWaterNagActive(),
    ]);
    if (!mounted) return;
    state = AnchorsState(
      anchors: items,
      availability: results[0] as NfcAvailability,
      waterNagActive: results[1] as bool,
      loaded: true,
    );
  }

  Future<String> getSalt() async {
    await ensureLoaded();
    return _salt!;
  }

  Future<void> refreshStatus() async {
    await ensureLoaded();
    final results = await Future.wait([
      _bridge.getAvailability(),
      _bridge.isWaterNagActive(),
    ]);
    if (!mounted) return;
    state = state.copyWith(
      availability: results[0] as NfcAvailability,
      waterNagActive: results[1] as bool,
    );
  }

  Future<void> openNfcSettings() => _bridge.openNfcSettings();

  Anchor? findByTagKey(String tagKey, {String? excludeId}) {
    if (tagKey.isEmpty) return null;
    for (final a in state.anchors) {
      if (a.id != excludeId && a.tagKey == tagKey) return a;
    }
    return null;
  }

  Future<void> save(Anchor anchor) async {
    await ensureLoaded();
    final exists = state.anchors.any((a) => a.id == anchor.id);
    final next = exists
        ? state.anchors.map((a) => a.id == anchor.id ? anchor : a).toList()
        : [...state.anchors, anchor];
    state = state.copyWith(anchors: next);
    await _store.saveAll(next);
  }

  /// Detaches a tag link from [otherAnchorId] when moving a duplicate tag.
  Future<void> detachTagFrom(String otherAnchorId) async {
    await ensureLoaded();
    final next = state.anchors.map((a) {
      if (a.id != otherAnchorId) return a;
      return a.copyWith(tagKey: '', tagHint: '', enabled: false);
    }).toList();
    state = state.copyWith(anchors: next);
    await _store.saveAll(next);
  }

  Future<void> toggle(String id) async {
    await ensureLoaded();
    final next = state.anchors
        .map((a) => a.id == id ? a.copyWith(enabled: !a.enabled) : a)
        .toList();
    state = state.copyWith(anchors: next);
    await _store.saveAll(next);
  }

  Future<({Anchor anchor, int index})?> remove(String id) async {
    await ensureLoaded();
    final idx = state.anchors.indexWhere((a) => a.id == id);
    if (idx < 0) return null;
    final removed = state.anchors[idx];
    final next = List<Anchor>.from(state.anchors)..removeAt(idx);
    state = state.copyWith(anchors: next);
    await _store.saveAll(next);
    return (anchor: removed, index: idx);
  }

  Future<void> restore(Anchor anchor, {int? index}) async {
    await ensureLoaded();
    if (state.anchors.any((a) => a.id == anchor.id)) return;
    final next = List<Anchor>.from(state.anchors);
    if (index != null && index >= 0 && index <= next.length) {
      next.insert(index, anchor);
    } else {
      next.add(anchor);
    }
    state = state.copyWith(anchors: next);
    await _store.saveAll(next);
  }

  Future<void> stopWaterNag() async {
    await _bridge.stopWaterNag();
    if (mounted) {
      state = state.copyWith(waterNagActive: false);
    }
  }

  Future<TagExecutionResult> handleTag({
    String? anchorId,
    Uint8List? uidBytes,
    String? uidHex,
    Uint8List? fallbackPayloadBytes,
    bool consumedByWaterNag = false,
  }) async {
    await ensureLoaded();
    final salt = _salt!;

    if (consumedByWaterNag) {
      if (mounted) state = state.copyWith(waterNagActive: false);
      return const TagExecutionResult(
        matched: true,
        message: 'Water check-in complete',
      );
    }

    final candidateKeys = <String>[];
    String? primaryKey;
    String? primaryHint;

    if (uidBytes != null && uidBytes.isNotEmpty) {
      final hex = AnchorsStore.bytesToHex(uidBytes);
      final k = AnchorsStore.computeTagKeyForUid(salt, uidBytes);
      candidateKeys.add(k);
      primaryKey ??= k;
      primaryHint ??= AnchorsStore.formatHintFromHexOrId(hex);
    } else if (uidHex != null && uidHex.isNotEmpty) {
      final k = AnchorsStore.computeTagKeyForUidHex(salt, uidHex);
      candidateKeys.add(k);
      primaryKey ??= k;
      primaryHint ??= AnchorsStore.formatHintFromHexOrId(uidHex);
    }

    if (anchorId != null && anchorId.isNotEmpty) {
      final k = AnchorsStore.computeTagKeyForId(salt, anchorId);
      candidateKeys.add(k);
      primaryKey ??= k;
      primaryHint ??= AnchorsStore.formatHintFromHexOrId(anchorId);
    }

    if (fallbackPayloadBytes != null && fallbackPayloadBytes.isNotEmpty) {
      final k =
          AnchorsStore.computeTagKeyForFallbackBytes(salt, fallbackPayloadBytes);
      candidateKeys.add(k);
      primaryKey ??= k;
      primaryHint ??= AnchorsStore.formatHintFromHexOrId(
          AnchorsStore.bytesToHex(fallbackPayloadBytes));
    }

    if (candidateKeys.isEmpty) {
      return const TagExecutionResult();
    }

    // Check active Water Nag confirm tag first.
    final nagActive = state.waterNagActive || await _bridge.isWaterNagActive();
    if (nagActive && _matchesActiveWaterConfirm(candidateKeys)) {
      await stopWaterNag();
      return const TagExecutionResult(
        matched: true,
        message: 'Water check-in complete',
      );
    }

    Anchor? matched;
    if (anchorId != null && anchorId.isNotEmpty) {
      for (final a in state.anchors) {
        if (a.id == anchorId) {
          matched = a;
          break;
        }
      }
    }
    if (matched == null) {
      for (final a in state.anchors) {
        if (a.tagKey.isNotEmpty && candidateKeys.contains(a.tagKey)) {
          matched = a;
          break;
        }
      }
    }

    if (matched == null) {
      return TagExecutionResult(
        unassigned: true,
        unassignedTagKey: primaryKey,
        unassignedTagHint: primaryHint ?? '0000',
      );
    }

    if (!matched.enabled) {
      return TagExecutionResult(
        matched: true,
        message: '"${matched.name}" is turned off',
      );
    }

    return _executeChain(matched, salt);
  }

  bool _matchesActiveWaterConfirm(List<String> candidateKeys) {
    for (final a in state.anchors) {
      for (final action in a.actions) {
        if (action.type == AnchorActionType.waterNag) {
          final confirmKey = action.params['confirmTagKey'] as String? ?? '';
          if (confirmKey.isNotEmpty && candidateKeys.contains(confirmKey)) {
            return true;
          }
        }
      }
    }
    return false;
  }

  Future<TagExecutionResult> _executeChain(Anchor anchor, String salt) async {
    String? notice;
    var openTimerScreen = false;

    for (final action in anchor.actions) {
      switch (action.type) {
        case AnchorActionType.dismissReminder:
          final cancelled =
              await _notifications.dismissActiveReminderNotifications();
          if (cancelled == null) {
            notice ??= 'No active Eddy reminder right now';
          }
          break;

        case AnchorActionType.snoozeReminder:
          final cancelled =
              await _notifications.dismissActiveReminderNotifications();
          await _notifications.scheduleSnooze(
            cancelled ?? 'Eddy reminder',
            10,
          );
          break;

        case AnchorActionType.startFocusSound:
          final soundId =
              action.params['soundId'] as String? ?? 'brown_noise';
          final soundNotifier = _ref.read(soundProvider.notifier);
          final currentSound = _ref.read(soundProvider);
          final SoundOption option;
          if (soundId == 'stream') {
            option = streamSoundOption(currentSound.customStreamUrl);
          } else {
            final match = kBundledSounds.where((s) => s.id == soundId);
            option = match.isNotEmpty ? match.first : kBundledSounds[1];
          }
          if (currentSound.selected.id != option.id) {
            await soundNotifier.select(option);
          }
          if (!_ref.read(soundProvider).isPlaying) {
            await soundNotifier.play();
          }
          break;

        case AnchorActionType.startFocusTimer:
          final timer = _ref.read(focusTimerProvider);
          if (timer.phase == FocusPhase.running) {
            notice ??= 'Focus timer already running';
          } else {
            final minutes = action.params['durationMinutes'] as int? ?? 25;
            final intention = action.params['intention'] as String? ?? '';
            final timerNotifier = _ref.read(focusTimerProvider.notifier);
            timerNotifier.setDuration(minutes);
            timerNotifier.setIntention(intention);
            timerNotifier.start();
            openTimerScreen = true;
          }
          break;

        case AnchorActionType.fireReminder:
          final title =
              (action.params['title'] as String? ?? 'Reminder').trim();
          final delayMinutes = action.params['delayMinutes'] as int? ?? 0;
          final loud = action.params['loud'] as bool? ?? true;
          await _notifications.fireOneShotReminder(
            title: title.isEmpty ? 'Reminder' : title,
            delayMinutes: delayMinutes,
            loud: loud,
          );
          break;

        case AnchorActionType.waterNag:
          final confirmKey =
              action.params['confirmTagKey'] as String? ?? '';
          await _bridge.startWaterNag(
            confirmTagKey: confirmKey,
            salt: salt,
            maxMinutes: 3,
          );
          if (mounted) {
            state = state.copyWith(waterNagActive: true);
          }
          break;

        case AnchorActionType.pauseSocialStub:
          break;
      }
    }

    final message = (anchor.actions.length == 1 && notice != null)
        ? notice
        : 'Ran "${anchor.name}"';

    return TagExecutionResult(
      matched: true,
      message: message,
      navigateToFocusSession: openTimerScreen,
    );
  }
}

final nfcPlatformBridgeProvider =
    Provider<NfcPlatformBridge>((ref) => MethodChannelNfcBridge());

final anchorsStoreProvider = Provider<AnchorsStore>((ref) => HiveAnchorsStore());

final anchorNotificationsProvider =
    Provider<NotificationService>((ref) => NotificationService.instance);

final anchorsProvider =
    StateNotifierProvider<AnchorsNotifier, AnchorsState>((ref) {
  return AnchorsNotifier(
    ref,
    store: ref.read(anchorsStoreProvider),
    bridge: ref.read(nfcPlatformBridgeProvider),
    notifications: ref.read(anchorNotificationsProvider),
  );
});
