import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/reminder.dart';

/// Schedules reminder alarms via local notifications.
///
/// Two channels:
///  - `eddy_alarm`  — alarm-stream audio (rings at alarm volume, even when
///    media volume is low), full-screen intent, strong vibration.
///  - `eddy_gentle` — normal notification sound, still vibrates.
///
/// Both vibrate so a silenced phone still alerts the user via haptics.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _vibrationPattern = [0, 600, 300, 600, 300, 900];

  Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      final localTz = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(localTz));
    } catch (_) {
      // Fall back to the package default (UTC) — times will still fire,
      // just anchored to whatever tz.local resolves to.
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      const InitializationSettings(android: androidInit),
    );

    _initialized = true;
    // No permission prompts at launch (P0-9 §4). Notifications are asked for
    // after the first enabled reminder is saved; exact alarms only from the
    // Reminders banner's "Allow" button.
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// Notifications allowed for Eddy (Android 13+ grant and app switch).
  Future<bool> notificationsEnabled() async {
    try {
      return await _android?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Exact alarms allowed (Android 12+). Treated as allowed below 12, where
  /// the plugin reports true.
  Future<bool> canScheduleExact() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Shows the system notification prompt where Android still allows it.
  Future<bool> requestNotifications() async {
    try {
      return await _android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system "Alarms & reminders" page for Eddy.
  Future<void> requestExactAlarms() async {
    try {
      await _android?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  AndroidNotificationDetails _details(Reminder r) {
    if (r.loud) {
      return AndroidNotificationDetails(
        'eddy_alarm',
        'Reminders (alarm)',
        channelDescription: 'Loud alarm-style reminders',
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: const UriAndroidNotificationSound(
            'content://settings/system/alarm_alert'),
        enableVibration: true,
        vibrationPattern: Int64List.fromList(_vibrationPattern),
      );
    }
    return AndroidNotificationDetails(
      'eddy_gentle',
      'Reminders (gentle)',
      channelDescription: 'Gentle chime reminders',
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
      vibrationPattern: Int64List.fromList(_vibrationPattern),
    );
  }

  /// Stable notification id per reminder + weekday slot.
  int _notifId(String reminderId, int weekday) =>
      (reminderId.hashCode & 0x3FFFFF) * 8 + weekday;

  tz.TZDateTime _nextInstance(int hour, int minute, {int? weekday}) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    while (scheduled.isBefore(now) ||
        (weekday != null && scheduled.weekday != weekday)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// Schedules [r]. Never throws because of permissions: uses exact alarms
  /// when allowed, otherwise inexact; a PlatformException on exact retries
  /// once as inexact (P0-9 §5).
  Future<void> schedule(Reminder r) async {
    try {
      await cancel(r);
      if (!r.enabled) return;
      final exact = await canScheduleExact();
      await _scheduleAll(r, exact);
    } catch (_) {
      // Scheduling degraded or failed; the reminder itself is still saved.
    }
  }

  /// Cancels and re-schedules every enabled reminder (e.g. after exact
  /// alarms were allowed, so late reminders become on-time).
  Future<void> rescheduleAll(Iterable<Reminder> reminders) async {
    for (final r in reminders) {
      await schedule(r);
    }
  }

  Future<void> _scheduleAll(Reminder r, bool exact) async {
    final details = NotificationDetails(android: _details(r));
    final slots = r.isDaily ? const [0] : r.weekdays;
    for (final day in slots) {
      final id = _notifId(r.id, day);
      final when = _nextInstance(r.hour, r.minute,
          weekday: day == 0 ? null : day);
      final match = day == 0
          ? DateTimeComponents.time
          : DateTimeComponents.dayOfWeekAndTime;
      Future<void> run(AndroidScheduleMode mode) => _plugin.zonedSchedule(
            id,
            r.title,
            'Eddy reminder — ${r.timeLabel}',
            when,
            details,
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            matchDateTimeComponents: match,
          );
      try {
        await run(scheduleModeFor(exactAllowed: exact));
      } on PlatformException {
        if (!exact) rethrow;
        await run(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    }
  }

  /// Exact only when the user has allowed "Alarms & reminders".
  static AndroidScheduleMode scheduleModeFor({required bool exactAllowed}) =>
      exactAllowed
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

  Future<void> cancel(Reminder r) async {
    for (var day = 0; day <= 7; day++) {
      await _plugin.cancel(_notifId(r.id, day));
    }
  }

  /// Cancels any active Eddy reminder notifications currently posted in the
  /// shade and returns the first cancelled title, or `null` if none are active.
  Future<String?> dismissActiveReminderNotifications() async {
    try {
      final active = await _plugin.getActiveNotifications();
      String? cancelledTitle;
      for (final n in active) {
        final isEddyReminderChannel =
            n.channelId == 'eddy_alarm' || n.channelId == 'eddy_gentle';
        if (n.id != null && isEddyReminderChannel) {
          cancelledTitle ??= n.title;
          await _plugin.cancel(n.id!, tag: n.tag);
        }
      }
      return cancelledTitle;
    } catch (_) {
      return null;
    }
  }

  /// Schedules a one-shot snooze notification [minutes] from now using exact
  /// scheduling when permitted, falling back cleanly to inexact.
  Future<void> scheduleSnooze(String title, int minutes,
      {bool loud = true}) async {
    await fireOneShotReminder(
      title: title,
      body: 'Snoozed reminder ($minutes min)',
      delayMinutes: minutes,
      loud: loud,
    );
  }

  /// Fires an immediate notification (`delayMinutes <= 0`) or schedules a
  /// one-shot notification [delayMinutes] from now.
  Future<void> fireOneShotReminder({
    required String title,
    String? body,
    int delayMinutes = 0,
    bool loud = true,
  }) async {
    try {
      if (!_initialized) await init();
      final id = DateTime.now().millisecondsSinceEpoch & 0x3FFFFFFF;
      final details = NotificationDetails(
        android: _details(Reminder(
          id: 'anchor_$id',
          title: title,
          hour: 0,
          minute: 0,
          loud: loud,
        )),
      );
      if (delayMinutes <= 0) {
        await _plugin.show(id, title, body ?? 'Eddy reminder', details);
        return;
      }
      final when =
          tz.TZDateTime.now(tz.local).add(Duration(minutes: delayMinutes));
      final exact = await canScheduleExact();
      Future<void> run(AndroidScheduleMode mode) => _plugin.zonedSchedule(
            id,
            title,
            body ?? 'Eddy reminder',
            when,
            details,
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
      try {
        await run(scheduleModeFor(exactAllowed: exact));
      } on PlatformException {
        if (!exact) rethrow;
        await run(AndroidScheduleMode.inexactAllowWhileIdle);
      }
    } catch (_) {
      // Scheduling/display degraded or failed; never crash anchor execution.
    }
  }
}
