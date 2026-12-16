import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../journal/providers/drive_backup_provider.dart';
import '../models/reminder.dart';
import '../services/notification_service.dart';

const _boxName = 'reminders';

class RemindersNotifier extends StateNotifier<List<Reminder>> {
  late Box _box;
  final Ref _ref;

  final NotificationService _notifications;

  RemindersNotifier(this._ref, {NotificationService? notifications})
      : _notifications = notifications ?? NotificationService.instance,
        super([]) {
    _load();
  }

  void _load() {
    _box = Hive.box(_boxName);
    state = _box.values.cast<String>().map(Reminder.fromJsonString).toList()
      ..sort(_byTime);
    // Re-register alarms on app start so they survive reinstalls/updates.
    for (final r in state) {
      _scheduleSafely(r);
    }
  }

  static int _byTime(Reminder a, Reminder b) =>
      (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

  // Undo only needs a corrective upload when another change has already
  // queued a snapshot without this reminder (e.g. a previous bar closed).
  final _pending = <String, int>{};
  int _backupRevision = 0;
  Future<void> _backupTail = Future.value();
  final _alarmTails = <String, Future<void>>{};

  void commitBackup(String id) {
    if (_pending.remove(id) != null) _backup();
  }

  /// Backup to Drive in the background (fire-and-forget, same as Momentum).
  void _backup() {
    final drive = _ref.read(driveBackupServiceProvider);
    _backupRevision++;
    final snapshot = state;
    _backupTail = _backupTail.then(
        (_) => drive.backupReminders(snapshot.map((r) => r.toJson()).toList()));
  }

  // Order operations per reminder so a slow cancel cannot erase Undo's alarm.
  Future<void> _alarm(Reminder r, Future<void> Function(Reminder) run) {
    final previous = _alarmTails[r.id];
    Future<void> apply() async {
      if (previous != null) await previous;
      try {
        await run(r);
      } catch (_) {
        // Platform failures must not prevent local edits.
      }
    }

    final next = apply();
    _alarmTails[r.id] = next;
    return next.whenComplete(() {
      if (_alarmTails[r.id] == next) _alarmTails.remove(r.id);
    });
  }

  Future<void> _scheduleSafely(Reminder r) =>
      _alarm(r, _notifications.schedule);

  Future<void> add(Reminder reminder) async {
    _box.put(reminder.id, reminder.toJsonString());
    state = [...state, reminder]..sort(_byTime);
    await _scheduleSafely(reminder);
    _backup();
  }

  Future<void> update(Reminder reminder) async {
    _box.put(reminder.id, reminder.toJsonString());
    state = state.map((r) => r.id == reminder.id ? reminder : r).toList()
      ..sort(_byTime);
    await _scheduleSafely(reminder);
    _backup();
  }

  /// Cancel + schedule every reminder (disabled ones are just cancelled).
  /// Called when a permission becomes allowed so late alarms become exact.
  Future<void> rescheduleAll() async {
    await Future.wait(state.map(_scheduleSafely));
  }

  Future<void> toggle(String id) async {
    final r = state.firstWhere((r) => r.id == id);
    await update(r.copyWith(enabled: !r.enabled));
  }

  Future<void> remove(String id) async {
    final r = state.firstWhere((r) => r.id == id);
    _pending[id] = _backupRevision;
    _box.delete(id);
    state = state.where((r) => r.id != id).toList();
    await _alarm(r, _notifications.cancel);
  }

  Future<void> restore(Reminder r) async {
    if (state.any((item) => item.id == r.id)) return;
    final revision = _pending.remove(r.id);
    _box.put(r.id, r.toJsonString());
    state = [...state, r]..sort(_byTime);
    if (revision != _backupRevision) _backup();
    await _scheduleSafely(r);
  }
}

final remindersProvider =
    StateNotifierProvider<RemindersNotifier, List<Reminder>>(
        (ref) => RemindersNotifier(ref));
