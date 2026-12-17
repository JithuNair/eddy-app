import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/anchor.dart';

/// Persistence layer for NFC Anchors.
///
/// Uses a single device-local Hive box (`anchors`) with plain JSON maps under
/// `items` and a per-install 128-bit random salt under `_salt`. Never included
/// in Drive backup.
abstract class AnchorsStore {
  Future<String> getOrCreateSalt();
  Future<List<Anchor>> loadAll();
  Future<void> saveAll(List<Anchor> anchors);

  static String computeTagKeyForUid(String salt, Uint8List uidBytes) {
    final hex = bytesToHex(uidBytes);
    return _sha256('$salt:uid:$hex');
  }

  static String computeTagKeyForUidHex(String salt, String uidHex) {
    return _sha256('$salt:uid:${uidHex.toLowerCase()}');
  }

  static String computeTagKeyForId(String salt, String id) {
    return _sha256('$salt:id:$id');
  }

  static String computeTagKeyForFallbackBytes(String salt, Uint8List bytes) {
    return _sha256('$salt:raw:${bytesToHex(bytes)}');
  }

  static String bytesToHex(Uint8List bytes) {
    final buf = StringBuffer();
    for (final b in bytes) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  static String formatHintFromHexOrId(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    final src = cleaned.isNotEmpty ? cleaned : value;
    final upper = src.toUpperCase();
    if (upper.length <= 4) return upper.padLeft(4, '0');
    return upper.substring(upper.length - 4);
  }

  static String _sha256(String input) =>
      sha256.convert(utf8.encode(input)).toString();
}

class HiveAnchorsStore implements AnchorsStore {
  static const boxName = 'anchors';
  static const itemsKey = 'items';
  static const saltKey = '_salt';

  final Box? _injectedBox;

  HiveAnchorsStore({Box? box}) : _injectedBox = box;

  Future<Box> _box() async {
    if (_injectedBox != null && _injectedBox!.isOpen) return _injectedBox!;
    if (Hive.isBoxOpen(boxName)) return Hive.box(boxName);
    return Hive.openBox(boxName);
  }

  @override
  Future<String> getOrCreateSalt() async {
    final box = await _box();
    final existing = box.get(saltKey);
    if (existing is String && existing.isNotEmpty) return existing;
    final rng = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(16, (_) => rng.nextInt(256)),
    );
    final salt = AnchorsStore.bytesToHex(bytes);
    await box.put(saltKey, salt);
    return salt;
  }

  @override
  Future<List<Anchor>> loadAll() async {
    final box = await _box();
    final raw = box.get(itemsKey);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => Anchor.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  @override
  Future<void> saveAll(List<Anchor> anchors) async {
    final box = await _box();
    await box.put(itemsKey, anchors.map((a) => a.toJson()).toList());
  }
}

class MemoryAnchorsStore implements AnchorsStore {
  final String _salt;
  List<Anchor> _items;

  MemoryAnchorsStore({
    String salt = '00112233445566778899aabbccddeeff',
    List<Anchor> initial = const [],
  })  : _salt = salt,
        _items = List<Anchor>.from(initial);

  @override
  Future<String> getOrCreateSalt() async => _salt;

  @override
  Future<List<Anchor>> loadAll() async => List<Anchor>.from(_items);

  @override
  Future<void> saveAll(List<Anchor> anchors) async {
    _items = List<Anchor>.from(anchors);
  }
}
