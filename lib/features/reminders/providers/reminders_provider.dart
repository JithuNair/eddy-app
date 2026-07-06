import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/reminder.dart';
import '../services/notification_service.dart';

const _boxName = 'reminders';

class RemindersNotifier extends StateNotifier<List<Reminder>> {
  late Box _box;

  RemindersNotifier() : super([]) {
    _load();
  }

  void _load() {
    _box = Hive.box(_boxName);
    state = _box.values.cast<String>().map(Reminder.fromJsonString).toList()
      ..sort(_byTime);
    // Re-register alarms on app start so they survive reinstalls/updates.
    for (final r in state) {
      NotificationService.instance.schedule(r);
    }
  }

  static int _byTime(Reminder a, Reminder b) =>
      (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

  Future<void> add(Reminder reminder) async {
    _box.put(reminder.id, reminder.toJsonString());
    state = [...state, reminder]..sort(_byTime);
    await NotificationService.instance.schedule(reminder);
  }

  Future<void> update(Reminder reminder) async {
    _box.put(reminder.id, reminder.toJsonString());
    state = state.map((r) => r.id == reminder.id ? reminder : r).toList()
      ..sort(_byTime);
    await NotificationService.instance.schedule(reminder);
  }

  Future<void> toggle(String id) async {
    final r = state.firstWhere((r) => r.id == id);
    await update(r.copyWith(enabled: !r.enabled));
  }

  Future<void> remove(String id) async {
    final r = state.firstWhere((r) => r.id == id);
    await NotificationService.instance.cancel(r);
    _box.delete(id);
    state = state.where((r) => r.id != id).toList();
  }
}

final remindersProvider =
    StateNotifierProvider<RemindersNotifier, List<Reminder>>(
        (ref) => RemindersNotifier());
