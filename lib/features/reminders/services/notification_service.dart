import 'dart:typed_data';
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

    // Ask for permissions separately and defensively — a failure here must
    // never block app startup. If denied/unavailable, reminders still save;
    // permissions are re-requested when the user opens the Reminders tab.
    await requestPermissions();
  }

  Future<void> requestPermissions() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      await android?.requestExactAlarmsPermission();
    } catch (_) {
      // Ignore — scheduling still works; the OS simply prompts later.
    }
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

  Future<void> schedule(Reminder r) async {
    await cancel(r);
    if (!r.enabled) return;

    final details = NotificationDetails(android: _details(r));

    if (r.isDaily) {
      await _plugin.zonedSchedule(
        _notifId(r.id, 0),
        r.title,
        'Eddy reminder — ${r.timeLabel}',
        _nextInstance(r.hour, r.minute),
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } else {
      for (final day in r.weekdays) {
        await _plugin.zonedSchedule(
          _notifId(r.id, day),
          r.title,
          'Eddy reminder — ${r.timeLabel}',
          _nextInstance(r.hour, r.minute, weekday: day),
          details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
  }

  Future<void> cancel(Reminder r) async {
    for (var day = 0; day <= 7; day++) {
      await _plugin.cancel(_notifId(r.id, day));
    }
  }
}
