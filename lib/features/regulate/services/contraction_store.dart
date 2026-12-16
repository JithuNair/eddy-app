import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/contraction.dart';

/// Persists Labour contraction timings on this phone only.
///
/// Privacy (P0-7): this data is never added to Drive backup, never synced or
/// exported, and never sent to analytics. Storage errors are reported to
/// Crashlytics with the error type only — no timings, no timestamps.
abstract class ContractionStore {
  /// Reads the saved log, applies [ContractionRules.normalize] and writes
  /// back any change (stale clear, dropped timing, cap).
  Future<ContractionLoadResult> load(DateTime now);

  /// START: remember the timing in progress.
  Future<void> saveActive(DateTime start);

  /// STOP: store the new history and clear the active timing in one write.
  Future<void> saveStopped(List<Contraction> items);

  /// Remove everything.
  Future<void> clear();
}

const labourContractionsBox = 'labour_contractions';

class HiveContractionStore implements ContractionStore {
  static const _itemsKey = 'items';
  static const _activeKey = 'activeStart';

  Box? _box;

  /// Opened lazily when the Labour screen first opens, not at app start.
  Future<Box> _open() async {
    final existing = _box;
    if (existing != null && existing.isOpen) return existing;
    final box = Hive.isBoxOpen(labourContractionsBox)
        ? Hive.box(labourContractionsBox)
        : await Hive.openBox(labourContractionsBox);
    _box = box;
    return box;
  }

  static ContractionLog decode(Object? rawItems, Object? rawActive) {
    final items = <Contraction>[];
    if (rawItems is List) {
      for (final raw in rawItems) {
        final c = Contraction.tryFromMap(raw);
        if (c != null) items.add(c);
      }
    }
    final active = rawActive is int
        ? DateTime.fromMillisecondsSinceEpoch(rawActive, isUtc: true)
        : null;
    return ContractionLog(items: items, activeStart: active);
  }

  static List<Map<String, int>> encodeItems(List<Contraction> items) =>
      items.map((c) => c.toMap()).toList();

  @override
  Future<ContractionLoadResult> load(DateTime now) async {
    final box = await _open();
    final raw = decode(box.get(_itemsKey), box.get(_activeKey));
    final result = ContractionRules.normalize(raw, now);
    if (result.staleCleared) {
      await box.clear();
    } else if (result.changed) {
      await box.putAll({
        _itemsKey: encodeItems(result.log.items),
        _activeKey: result.log.activeStart?.toUtc().millisecondsSinceEpoch,
      });
    }
    return result;
  }

  @override
  Future<void> saveActive(DateTime start) async {
    final box = await _open();
    await box.put(_activeKey, start.toUtc().millisecondsSinceEpoch);
  }

  @override
  Future<void> saveStopped(List<Contraction> items) async {
    final box = await _open();
    await box.putAll({_itemsKey: encodeItems(items), _activeKey: null});
  }

  @override
  Future<void> clear() async {
    final box = await _open();
    await box.clear();
  }
}

/// Reports a storage failure without any contraction data.
void reportContractionStorageError(Object error, StackTrace stack) {
  try {
    FirebaseCrashlytics.instance.recordError(
      'labour_contractions storage error (${error.runtimeType})',
      stack,
      reason: 'Labour contraction timer storage',
    ).catchError((Object _) {});
  } catch (_) {
    // Firebase not available (tests, early start-up): nothing to report to.
  }
}

final contractionStoreProvider =
    Provider<ContractionStore>((ref) => HiveContractionStore());
