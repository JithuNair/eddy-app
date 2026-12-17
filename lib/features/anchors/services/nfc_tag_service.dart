import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:nfc_manager/nfc_manager.dart';

import 'anchors_store.dart';

enum NfcAvailability { enabled, disabled, unsupported }

enum PairingWriteStatus { ready, openAppOnly }

class PairingScanOutcome {
  final String tagKey;
  final String tagHint;
  final PairingWriteStatus status;
  final String message;

  const PairingScanOutcome({
    required this.tagKey,
    required this.tagHint,
    required this.status,
    required this.message,
  });

  static const String readyMessage =
      'Tag ready — works even when Eddy is closed.';
  static const String openAppOnlyMessage =
      "Saved. This tag wasn't written, so it will only run while Eddy is open.";
}

abstract class NdefTagHandle {
  bool get isWritable;
  NdefMessage? get cachedMessage;
  Future<void> write(NdefMessage message);
}

class NfcManagerNdefHandle implements NdefTagHandle {
  final Ndef _ndef;
  NfcManagerNdefHandle(this._ndef);

  @override
  bool get isWritable => _ndef.isWritable;

  @override
  NdefMessage? get cachedMessage => _ndef.cachedMessage;

  @override
  Future<void> write(NdefMessage message) => _ndef.write(message);
}

class DiscoveredNfcTag {
  final Uint8List? uidBytes;
  final Uint8List? fallbackPayloadBytes;
  final String? intentId;
  final NdefTagHandle? ndef;

  const DiscoveredNfcTag({
    this.uidBytes,
    this.fallbackPayloadBytes,
    this.intentId,
    this.ndef,
  });

  factory DiscoveredNfcTag.fromNfcTag(NfcTag tag) {
    final ndef = Ndef.from(tag);
    final uid = _extractUid(tag);
    Uint8List? fallback;
    if ((uid == null || uid.isEmpty) &&
        ndef?.cachedMessage != null &&
        ndef!.cachedMessage!.records.isNotEmpty) {
      fallback = ndef.cachedMessage!.records.first.payload;
    }
    return DiscoveredNfcTag(
      uidBytes: uid,
      fallbackPayloadBytes: fallback,
      ndef: ndef == null ? null : NfcManagerNdefHandle(ndef),
    );
  }

  static Uint8List? _extractUid(NfcTag tag) {
    const keys = [
      'nfca',
      'nfcb',
      'nfcf',
      'nfcv',
      'isodep',
      'mifareclassic',
      'mifareultralight',
      'ndefformatable',
      'iso7816',
      'iso15693',
      'mifare',
    ];
    for (final key in keys) {
      final entry = tag.data[key];
      if (entry is Map && entry['identifier'] is Uint8List) {
        final id = entry['identifier'] as Uint8List;
        if (id.isNotEmpty) return id;
      }
    }
    final felica = tag.data['felica'];
    if (felica is Map && felica['currentIDm'] is Uint8List) {
      final idm = felica['currentIDm'] as Uint8List;
      if (idm.isNotEmpty) return idm;
    }
    return null;
  }
}

class NfcIntentPayload {
  final String? id;
  final String? uidHex;
  final bool consumedByWaterNag;

  const NfcIntentPayload({
    this.id,
    this.uidHex,
    this.consumedByWaterNag = false,
  });

  factory NfcIntentPayload.fromMap(Map<dynamic, dynamic> map) {
    return NfcIntentPayload(
      id: map['id'] as String?,
      uidHex: map['uidHex'] as String?,
      consumedByWaterNag: map['consumedByWaterNag'] as bool? ?? false,
    );
  }
}

abstract class NfcPlatformBridge {
  Future<NfcAvailability> getAvailability();
  Future<void> openNfcSettings();
  Future<NfcIntentPayload?> getInitialIntentPayload();
  void setIntentHandler(Future<void> Function(NfcIntentPayload) handler);
  void setWaterNagStateHandler(void Function(bool active) handler);
  Future<void> startSession(Future<void> Function(DiscoveredNfcTag tag) onTag);
  Future<void> stopSession();
  Future<void> startWaterNag({
    required String confirmTagKey,
    required String salt,
    int maxMinutes = 3,
  });
  Future<void> stopWaterNag();
  Future<bool> isWaterNagActive();
}

class MethodChannelNfcBridge implements NfcPlatformBridge {
  static const _channel = MethodChannel('com.kami.eddy/nfc_intent');

  Future<void> Function(NfcIntentPayload)? _intentHandler;
  void Function(bool)? _nagStateHandler;
  bool _channelBound = false;
  bool _sessionActive = false;

  void _ensureChannelBound() {
    if (_channelBound) return;
    _channelBound = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onTagIntent' && call.arguments is Map) {
        final payload = NfcIntentPayload.fromMap(call.arguments as Map);
        await _intentHandler?.call(payload);
      } else if (call.method == 'onWaterNagStateChanged' &&
          call.arguments is bool) {
        _nagStateHandler?.call(call.arguments as bool);
      }
    });
  }

  @override
  Future<NfcAvailability> getAvailability() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return NfcAvailability.unsupported;
    }
    try {
      final raw = await _channel.invokeMethod<String>('getNfcStatus');
      return switch (raw) {
        'enabled' => NfcAvailability.enabled,
        'disabled' => NfcAvailability.disabled,
        _ => NfcAvailability.unsupported,
      };
    } catch (_) {
      return NfcAvailability.unsupported;
    }
  }

  @override
  Future<void> openNfcSettings() async {
    try {
      await _channel.invokeMethod<void>('openNfcSettings');
    } catch (_) {}
  }

  @override
  Future<NfcIntentPayload?> getInitialIntentPayload() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('getInitialTagPayload');
      if (raw == null) return null;
      return NfcIntentPayload.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  void setIntentHandler(Future<void> Function(NfcIntentPayload) handler) {
    _ensureChannelBound();
    _intentHandler = handler;
  }

  @override
  void setWaterNagStateHandler(void Function(bool active) handler) {
    _ensureChannelBound();
    _nagStateHandler = handler;
  }

  @override
  Future<void> startSession(
      Future<void> Function(DiscoveredNfcTag tag) onTag) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final available = await NfcManager.instance.isAvailable();
      if (!available) return;
      if (_sessionActive) {
        await stopSession();
      }
      _sessionActive = true;
      await NfcManager.instance.startSession(
        onDiscovered: (tag) async {
          await onTag(DiscoveredNfcTag.fromNfcTag(tag));
        },
      );
    } catch (_) {
      _sessionActive = false;
    }
  }

  @override
  Future<void> stopSession() async {
    if (!_sessionActive) return;
    _sessionActive = false;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }

  @override
  Future<void> startWaterNag({
    required String confirmTagKey,
    required String salt,
    int maxMinutes = 3,
  }) async {
    try {
      await _channel.invokeMethod<void>('startWaterNag', {
        'confirmTagKey': confirmTagKey,
        'salt': salt,
        'maxMinutes': maxMinutes,
      });
    } catch (_) {}
  }

  @override
  Future<void> stopWaterNag() async {
    try {
      await _channel.invokeMethod<void>('stopWaterNag');
    } catch (_) {}
  }

  @override
  Future<bool> isWaterNagActive() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return await _channel.invokeMethod<bool>('isWaterNagActive') ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Handles tag identity hashing and single-write NDEF pairing semantics.
class NfcPairingProcessor {
  const NfcPairingProcessor._();

  static ({String tagKey, String tagHint}) identifyTag({
    required String salt,
    required DiscoveredNfcTag tag,
  }) {
    final uid = tag.uidBytes;
    if (uid != null && uid.isNotEmpty) {
      final hex = AnchorsStore.bytesToHex(uid);
      return (
        tagKey: AnchorsStore.computeTagKeyForUid(salt, uid),
        tagHint: AnchorsStore.formatHintFromHexOrId(hex),
      );
    }
    if (tag.intentId != null && tag.intentId!.isNotEmpty) {
      return (
        tagKey: AnchorsStore.computeTagKeyForId(salt, tag.intentId!),
        tagHint: AnchorsStore.formatHintFromHexOrId(tag.intentId!),
      );
    }
    final fallback = tag.fallbackPayloadBytes ?? Uint8List(0);
    final hex = AnchorsStore.bytesToHex(fallback);
    return (
      tagKey: AnchorsStore.computeTagKeyForFallbackBytes(salt, fallback),
      tagHint: AnchorsStore.formatHintFromHexOrId(hex.isEmpty ? '0000' : hex),
    );
  }

  static Future<PairingScanOutcome> pairTag({
    required String salt,
    required String anchorId,
    required DiscoveredNfcTag tag,
    required Future<bool> Function() confirmReplace,
    bool writeNdef = true,
  }) async {
    final identity = identifyTag(salt: salt, tag: tag);
    final ndef = tag.ndef;

    if (!writeNdef || ndef == null || !ndef.isWritable) {
      return PairingScanOutcome(
        tagKey: identity.tagKey,
        tagHint: identity.tagHint,
        status: PairingWriteStatus.openAppOnly,
        message: PairingScanOutcome.openAppOnlyMessage,
      );
    }

    final existing = ndef.cachedMessage;
    final empty = existing == null || existing.records.isEmpty;
    final eddyOnly = !empty && isEddyAnchorOnly(existing);

    if (!empty && !eddyOnly) {
      final shouldReplace = await confirmReplace();
      if (!shouldReplace) {
        return PairingScanOutcome(
          tagKey: identity.tagKey,
          tagHint: identity.tagHint,
          status: PairingWriteStatus.openAppOnly,
          message: PairingScanOutcome.openAppOnlyMessage,
        );
      }
    }

    try {
      final msg = NdefMessage([
        NdefRecord.createUri(Uri.parse('eddy://anchor?id=$anchorId')),
      ]);
      await ndef.write(msg);
      return PairingScanOutcome(
        tagKey: identity.tagKey,
        tagHint: identity.tagHint,
        status: PairingWriteStatus.ready,
        message: PairingScanOutcome.readyMessage,
      );
    } catch (_) {
      return PairingScanOutcome(
        tagKey: identity.tagKey,
        tagHint: identity.tagHint,
        status: PairingWriteStatus.openAppOnly,
        message: PairingScanOutcome.openAppOnlyMessage,
      );
    }
  }

  static bool isEddyAnchorOnly(NdefMessage message) {
    if (message.records.isEmpty) return false;
    return message.records.every(isEddyAnchorRecord);
  }

  static bool isEddyAnchorRecord(NdefRecord record) {
    final uriString = decodeUriRecord(record);
    if (uriString == null) return false;
    final uri = Uri.tryParse(uriString);
    return uri != null && uri.scheme == 'eddy' && uri.host == 'anchor';
  }

  static String? decodeUriRecord(NdefRecord record) {
    if (record.typeNameFormat == NdefTypeNameFormat.nfcWellknown &&
        record.type.length == 1 &&
        record.type[0] == 0x55 &&
        record.payload.isNotEmpty) {
      final prefixIdx = record.payload[0];
      final prefix = prefixIdx < NdefRecord.URI_PREFIX_LIST.length
          ? NdefRecord.URI_PREFIX_LIST[prefixIdx]
          : '';
      return '$prefix${utf8.decode(record.payload.sublist(1), allowMalformed: true)}';
    }
    if (record.typeNameFormat == NdefTypeNameFormat.absoluteUri) {
      return utf8.decode(record.type, allowMalformed: true);
    }
    return null;
  }
}
