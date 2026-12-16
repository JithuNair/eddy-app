import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import '../services/notification_service.dart';
import 'reminders_provider.dart';

// ── State ────────────────────────────────────────────────────────────────────

/// Which permission banner the Reminders tab shows (P0-9 §2).
enum ReminderBanner { none, notificationsOff, exactOff }

extension ReminderBannerAnalytics on ReminderBanner {
  /// Value for the analytics `state` param.
  String get analyticsState => switch (this) {
        ReminderBanner.notificationsOff => 'notifications_off',
        ReminderBanner.exactOff => 'exact_off',
        ReminderBanner.none => 'none',
      };
}

@immutable
class ReminderPermissionState {
  final bool notificationsAllowed;
  final bool exactAllowed;

  /// "Not now" on the exact-timing banner hides it until this moment.
  final DateTime? exactDismissedUntil;

  const ReminderPermissionState({
    required this.notificationsAllowed,
    required this.exactAllowed,
    this.exactDismissedUntil,
  });

  static const exactDismissFor = Duration(days: 7);

  /// Highest-priority banner for this state. No banner while nothing is
  /// enabled (nothing would be missed).
  ReminderBanner bannerFor({required bool hasEnabledReminder, required DateTime now}) {
    if (!hasEnabledReminder) return ReminderBanner.none;
    if (!notificationsAllowed) return ReminderBanner.notificationsOff;
    if (!exactAllowed) {
      final until = exactDismissedUntil;
      if (until != null && now.isBefore(until)) return ReminderBanner.none;
      return ReminderBanner.exactOff;
    }
    return ReminderBanner.none;
  }

  ReminderPermissionState copyWith({DateTime? exactDismissedUntil, bool clearDismissed = false}) =>
      ReminderPermissionState(
        notificationsAllowed: notificationsAllowed,
        exactAllowed: exactAllowed,
        exactDismissedUntil:
            clearDismissed ? null : (exactDismissedUntil ?? this.exactDismissedUntil),
      );
}

// ── Dependencies (overridable in tests) ──────────────────────────────────────

/// Platform calls used by the permission flow.
abstract class ReminderPermissionPlatform {
  Future<bool> notificationsEnabled();
  Future<bool> canScheduleExact();
  Future<bool> requestNotifications();
  Future<void> requestExactAlarms();
  Future<void> openNotificationSettings();
}

class _DefaultPermissionPlatform implements ReminderPermissionPlatform {
  NotificationService get _n => NotificationService.instance;

  @override
  Future<bool> notificationsEnabled() => _n.notificationsEnabled();
  @override
  Future<bool> canScheduleExact() => _n.canScheduleExact();
  @override
  Future<bool> requestNotifications() => _n.requestNotifications();
  @override
  Future<void> requestExactAlarms() => _n.requestExactAlarms();

  /// permission_handler's app settings page (one level above the
  /// notification page; accepted fallback in the spec).
  @override
  Future<void> openNotificationSettings() async {
    try {
      await ph.openAppSettings();
    } catch (_) {}
  }
}

/// Small persisted settings in the `reminder_settings` Hive box.
abstract class ReminderPrefs {
  Future<int> notifPromptCount();
  Future<void> setNotifPromptCount(int value);
  Future<DateTime?> exactDismissedUntil();
  Future<void> setExactDismissedUntil(DateTime? value);
}

class HiveReminderPrefs implements ReminderPrefs {
  static const boxName = 'reminder_settings';
  static const _promptKey = 'notifPromptCount';
  static const _dismissKey = 'exactDismissedUntil';

  Future<Box> _box() async => Hive.isBoxOpen(boxName)
      ? Hive.box(boxName)
      : await Hive.openBox(boxName);

  @override
  Future<int> notifPromptCount() async {
    try {
      final v = (await _box()).get(_promptKey);
      return v is int ? v : 0;
    } catch (_) {
      return 0;
    }
  }

  @override
  Future<void> setNotifPromptCount(int value) async {
    try {
      await (await _box()).put(_promptKey, value);
    } catch (_) {}
  }

  @override
  Future<DateTime?> exactDismissedUntil() async {
    try {
      final v = (await _box()).get(_dismissKey);
      return v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setExactDismissedUntil(DateTime? value) async {
    try {
      final box = await _box();
      if (value == null) {
        await box.delete(_dismissKey);
      } else {
        await box.put(_dismissKey, value.millisecondsSinceEpoch);
      }
    } catch (_) {}
  }
}

/// Analytics sink. Only the event names and params listed in P0-9 §6 are
/// ever sent: no reminder titles or times.
typedef ReminderAnalytics = void Function(String event, Map<String, Object> params);

void _firebaseLog(String event, Map<String, Object> params) {
  try {
    FirebaseAnalytics.instance
        .logEvent(name: event, parameters: params)
        .catchError((Object _) {});
  } catch (_) {}
}

final reminderPermissionPlatformProvider =
    Provider<ReminderPermissionPlatform>((ref) => _DefaultPermissionPlatform());

final reminderPrefsProvider = Provider<ReminderPrefs>((ref) => HiveReminderPrefs());

final reminderAnalyticsProvider = Provider<ReminderAnalytics>((ref) => _firebaseLog);

/// Re-schedules every enabled reminder (after a permission becomes allowed).
final reminderRescheduleProvider = Provider<Future<void> Function()>(
    (ref) => () => ref.read(remindersProvider.notifier).rescheduleAll());

/// Clock, overridable in tests.
final reminderClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ── Notifier ─────────────────────────────────────────────────────────────────

class ReminderPermissionNotifier extends AsyncNotifier<ReminderPermissionState> {
  /// A prompt that returns faster than this was not shown to the user
  /// (Android ≤12, or denied twice) → open settings instead.
  static const instantReturn = Duration(milliseconds: 400);

  /// After this many prompts Android stops showing the dialog.
  static const maxPrompts = 2;

  ReminderPermissionPlatform get _platform => ref.read(reminderPermissionPlatformProvider);
  ReminderPrefs get _prefs => ref.read(reminderPrefsProvider);
  ReminderAnalytics get _log => ref.read(reminderAnalyticsProvider);

  @override
  Future<ReminderPermissionState> build() => _check();

  Future<ReminderPermissionState> _check() async {
    final results = await Future.wait([
      _platform.notificationsEnabled(),
      _platform.canScheduleExact(),
    ]);
    return ReminderPermissionState(
      notificationsAllowed: results[0],
      exactAllowed: results[1],
      exactDismissedUntil: await _prefs.exactDismissedUntil(),
    );
  }

  /// Re-checks both permissions. When one changes to allowed, fires
  /// `reminders_permission_resolved` and reschedules enabled reminders.
  Future<void> refresh() async {
    final prev = state.valueOrNull;
    final next = await _check();
    state = AsyncData(next);
    if (prev == null) return;
    var becameAllowed = false;
    if (!prev.notificationsAllowed && next.notificationsAllowed) {
      _log('reminders_permission_resolved', {'state': 'notifications_off'});
      becameAllowed = true;
    }
    if (!prev.exactAllowed && next.exactAllowed) {
      _log('reminders_permission_resolved', {'state': 'exact_off'});
      becameAllowed = true;
    }
    if (becameAllowed) {
      try {
        await ref.read(reminderRescheduleProvider)();
      } catch (_) {}
    }
  }

  /// Called after the editor saves a reminder: un-hides the exact banner,
  /// asks for notifications if they are off and Android can still prompt
  /// (P0-9 §4), then re-checks. Never opens the exact-alarm page.
  Future<void> onReminderSaved({required bool enabled}) async {
    await _prefs.setExactDismissedUntil(null);
    final current = await _check();
    if (enabled && !current.notificationsAllowed) {
      final count = await _prefs.notifPromptCount();
      if (count < maxPrompts) {
        await _prefs.setNotifPromptCount(count + 1);
        await _platform.requestNotifications();
      }
    }
    await refresh();
  }

  /// "Turn on" (banner state 1). Returns the action taken.
  Future<String> turnOnNotifications() async {
    final count = await _prefs.notifPromptCount();
    var action = 'settings';
    if (count < maxPrompts) {
      await _prefs.setNotifPromptCount(count + 1);
      final sw = Stopwatch()..start();
      final granted = await _platform.requestNotifications();
      sw.stop();
      if (granted || sw.elapsed >= instantReturn) {
        action = 'prompt';
      } else {
        await _platform.openNotificationSettings();
      }
    } else {
      await _platform.openNotificationSettings();
    }
    _log('reminders_permission_cta_tapped',
        {'state': 'notifications_off', 'action': action});
    await refresh();
    return action;
  }

  /// "Allow" (banner state 2): opens the system Alarms & reminders page.
  /// The re-check happens when the app resumes.
  Future<void> allowExact() async {
    _log('reminders_permission_cta_tapped', {'state': 'exact_off', 'action': 'settings'});
    await _platform.requestExactAlarms();
    await refresh();
  }

  /// "Not now" (banner state 2): hide for 7 days.
  Future<void> dismissExact() async {
    final until = ref.read(reminderClockProvider)().add(ReminderPermissionState.exactDismissFor);
    await _prefs.setExactDismissedUntil(until);
    _log('reminders_permission_dismissed', {'state': 'exact_off'});
    final cur = state.valueOrNull;
    if (cur != null) state = AsyncData(cur.copyWith(exactDismissedUntil: until));
  }
}

final reminderPermissionProvider =
    AsyncNotifierProvider<ReminderPermissionNotifier, ReminderPermissionState>(
        ReminderPermissionNotifier.new);
