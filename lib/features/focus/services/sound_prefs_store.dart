import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// The Focus background sound the user last picked.
class SoundPrefs {
  /// [SoundOption.id]: a bundled sound id or 'stream'.
  final String selectedId;
  final String? customStreamUrl;

  const SoundPrefs({required this.selectedId, this.customStreamUrl});
}

/// Remembers the Focus sound selection on this device so it is restored on
/// return (and after a restart).
abstract class SoundPrefsStore {
  Future<SoundPrefs?> load();
  Future<void> save(SoundPrefs prefs);
}

const focusPrefsBox = 'focus_prefs';

class HiveSoundPrefsStore implements SoundPrefsStore {
  static const _selectedKey = 'soundId';
  static const _urlKey = 'streamUrl';

  /// Opened lazily the first time Focus reads or writes a preference.
  Future<Box> _open() async => Hive.isBoxOpen(focusPrefsBox)
      ? Hive.box(focusPrefsBox)
      : await Hive.openBox(focusPrefsBox);

  @override
  Future<SoundPrefs?> load() async {
    try {
      final box = await _open();
      final id = box.get(_selectedKey);
      if (id is! String) return null;
      final url = box.get(_urlKey);
      return SoundPrefs(
          selectedId: id, customStreamUrl: url is String ? url : null);
    } catch (_) {
      return null; // A missing preference must never block Focus.
    }
  }

  @override
  Future<void> save(SoundPrefs prefs) async {
    try {
      final box = await _open();
      await box.putAll({
        _selectedKey: prefs.selectedId,
        _urlKey: prefs.customStreamUrl,
      });
    } catch (_) {
      // Best effort: the in-memory selection still holds for this session.
    }
  }
}

final soundPrefsStoreProvider =
    Provider<SoundPrefsStore>((ref) => HiveSoundPrefsStore());
