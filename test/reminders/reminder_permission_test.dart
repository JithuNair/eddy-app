// P0-9: Reminders permission states, banner, button behaviour, scheduling mode.
import 'package:eddy/core/theme/color_tokens.dart';
import 'package:eddy/features/reminders/providers/reminder_permission_provider.dart';
import 'package:eddy/features/reminders/screens/reminders_screen.dart';
import 'package:eddy/features/reminders/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePlatform implements ReminderPermissionPlatform {
  bool notifications;
  bool exact;
  bool grantOnPrompt;
  Duration promptDelay;
  int prompts = 0, settingsOpened = 0, exactPages = 0;

  FakePlatform({
    this.notifications = true,
    this.exact = true,
    this.grantOnPrompt = false,
    this.promptDelay = const Duration(milliseconds: 600),
  });

  @override
  Future<bool> notificationsEnabled() async => notifications;
  @override
  Future<bool> canScheduleExact() async => exact;
  @override
  Future<bool> requestNotifications() async {
    prompts++;
    await Future<void>.delayed(promptDelay);
    if (grantOnPrompt) notifications = true;
    return notifications;
  }

  @override
  Future<void> requestExactAlarms() async => exactPages++;
  @override
  Future<void> openNotificationSettings() async => settingsOpened++;
}

class MemoryPrefs implements ReminderPrefs {
  int count = 0;
  DateTime? dismissed;
  @override
  Future<int> notifPromptCount() async => count;
  @override
  Future<void> setNotifPromptCount(int value) async => count = value;
  @override
  Future<DateTime?> exactDismissedUntil() async => dismissed;
  @override
  Future<void> setExactDismissedUntil(DateTime? value) async =>
      dismissed = value;
}

class Harness {
  final platform = FakePlatform();
  final prefs = MemoryPrefs();
  final events = <(String, Map<String, Object>)>[];
  int reschedules = 0;
  DateTime now = DateTime(2026, 12, 16, 9);
  late final ProviderContainer container = ProviderContainer(overrides: [
    reminderPermissionPlatformProvider.overrideWithValue(platform),
    reminderPrefsProvider.overrideWithValue(prefs),
    reminderAnalyticsProvider
        .overrideWithValue((e, p) => events.add((e, p))),
    reminderRescheduleProvider.overrideWithValue(() async => reschedules++),
    reminderClockProvider.overrideWithValue(() => now),
  ]);

  ReminderPermissionNotifier get notifier =>
      container.read(reminderPermissionProvider.notifier);
  Future<ReminderPermissionState> get state =>
      container.read(reminderPermissionProvider.future);
  Future<ReminderBanner> banner({bool hasEnabled = true}) async =>
      (await state).bannerFor(hasEnabledReminder: hasEnabled, now: now);
}

void main() {
  final now = DateTime(2026, 12, 16, 9);

  group('bannerFor', () {
    ReminderBanner b(bool n, bool e, {bool enabled = true, DateTime? until}) =>
        ReminderPermissionState(
                notificationsAllowed: n,
                exactAllowed: e,
                exactDismissedUntil: until)
            .bannerFor(hasEnabledReminder: enabled, now: now);

    test('notifications off wins over exact off', () {
      expect(b(false, false), ReminderBanner.notificationsOff);
      expect(b(false, true), ReminderBanner.notificationsOff);
    });
    test('exact off when notifications allowed', () {
      expect(b(true, false), ReminderBanner.exactOff);
    });
    test('all good → no banner', () => expect(b(true, true), ReminderBanner.none));
    test('no enabled reminders → never a banner', () {
      for (final n in [true, false]) {
        for (final e in [true, false]) {
          expect(b(n, e, enabled: false), ReminderBanner.none);
        }
      }
    });
    test('"Not now" hides exact-off until the date passes', () {
      expect(b(true, false, until: now.add(const Duration(days: 1))),
          ReminderBanner.none);
      expect(b(true, false, until: now.subtract(const Duration(seconds: 1))),
          ReminderBanner.exactOff);
    });
    test('notifications-off cannot be dismissed', () {
      expect(b(false, true, until: now.add(const Duration(days: 7))),
          ReminderBanner.notificationsOff);
    });
  });

  group('ReminderPermissionNotifier', () {
    test('first save with notifications off prompts once', () async {
      final h = Harness()..platform.notifications = false;
      await h.state;
      await h.notifier.onReminderSaved(enabled: true);
      expect(h.platform.prompts, 1);
      expect(h.platform.exactPages, 0, reason: 'never auto-opens exact page');
      expect(h.prefs.count, 1);
    });

    test('save when notifications already on does not prompt', () async {
      final h = Harness();
      await h.state;
      await h.notifier.onReminderSaved(enabled: true);
      expect(h.platform.prompts, 0);
    });

    test('saving clears "Not now"', () async {
      final h = Harness()..platform.exact = false;
      await h.state;
      await h.notifier.dismissExact();
      expect(await h.banner(), ReminderBanner.none);
      expect(h.prefs.dismissed, h.now.add(const Duration(days: 7)));
      await h.notifier.onReminderSaved(enabled: true);
      expect(await h.banner(), ReminderBanner.exactOff);
      expect(h.events.map((e) => e.$1),
          contains('reminders_permission_dismissed'));
    });

    test('Turn on shows the prompt while Android still can', () async {
      final h = Harness()
        ..platform.notifications = false
        ..platform.grantOnPrompt = true;
      await h.state;
      final action = await h.notifier.turnOnNotifications();
      expect(action, 'prompt');
      expect(h.platform.settingsOpened, 0);
      expect(await h.banner(), ReminderBanner.none);
      expect(h.reschedules, 1);
      expect(
          h.events,
          contains(predicate<(String, Map<String, Object>)>((e) =>
              e.$1 == 'reminders_permission_resolved' &&
              e.$2['state'] == 'notifications_off')));
    });

    test('Turn on opens settings after two prompts', () async {
      final h = Harness()..platform.notifications = false;
      h.prefs.count = 2;
      await h.state;
      final action = await h.notifier.turnOnNotifications();
      expect(action, 'settings');
      expect(h.platform.prompts, 0);
      expect(h.platform.settingsOpened, 1);
      expect(h.events.last.$1, 'reminders_permission_cta_tapped');
      expect(h.events.last.$2,
          {'state': 'notifications_off', 'action': 'settings'});
    });

    test('Turn on opens settings when the prompt returns instantly', () async {
      final h = Harness()
        ..platform.notifications = false
        ..platform.promptDelay = Duration.zero;
      await h.state;
      expect(await h.notifier.turnOnNotifications(), 'settings');
      expect(h.platform.settingsOpened, 1);
    });

    test('Allow opens Alarms & reminders; re-check reschedules as exact',
        () async {
      final h = Harness()..platform.exact = false;
      expect(await h.banner(), ReminderBanner.exactOff);
      await h.notifier.allowExact();
      expect(h.platform.exactPages, 1);
      // User enables it in Settings and comes back (resumed → refresh).
      h.platform.exact = true;
      await h.notifier.refresh();
      expect(await h.banner(), ReminderBanner.none);
      expect(h.reschedules, 1);
    });

    test('analytics params never include reminder data', () async {
      final h = Harness()..platform.notifications = false;
      await h.state;
      await h.notifier.turnOnNotifications();
      await h.notifier.allowExact();
      await h.notifier.dismissExact();
      for (final e in h.events) {
        expect(e.$1, startsWith('reminders_permission_'));
        expect(e.$2.keys.toSet().difference({'state', 'action'}), isEmpty);
      }
    });
  });

  test('schedule mode is exact only when allowed', () {
    expect(NotificationService.scheduleModeFor(exactAllowed: true),
        AndroidScheduleMode.exactAllowWhileIdle);
    expect(NotificationService.scheduleModeFor(exactAllowed: false),
        AndroidScheduleMode.inexactAllowWhileIdle);
  });

  group('ReminderPermissionBanner', () {
    Future<void> pump(WidgetTester t, ReminderBanner b,
        {VoidCallback? onDismiss}) async {
      await t.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: const [ColorTokens.light]),
        home: Scaffold(
          body: ReminderPermissionBanner(
              banner: b, onPrimary: () {}, onDismiss: onDismiss),
        ),
      ));
    }

    testWidgets('notifications off: exact copy, no dismiss, 48dp button',
        (t) async {
      await pump(t, ReminderBanner.notificationsOff);
      expect(find.text('Notifications are off for Eddy'), findsOneWidget);
      expect(find.text('Your reminders won\'t appear until you turn them on.'),
          findsOneWidget);
      expect(find.text('Turn on'), findsOneWidget);
      expect(find.text('Not now'), findsNothing);
      expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget);
      expect(t.getSize(find.byType(FilledButton)).height,
          greaterThanOrEqualTo(48));
      expect(
          find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true),
          findsOneWidget);
    });

    testWidgets('exact off: exact copy and Not now', (t) async {
      var dismissed = false;
      await pump(t, ReminderBanner.exactOff, onDismiss: () => dismissed = true);
      expect(find.text('Reminders might arrive late'), findsOneWidget);
      expect(
          find.text('Allow "Alarms & reminders" so Eddy can ring on time.'),
          findsOneWidget);
      expect(find.text('Allow'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      await t.tap(find.text('Not now'));
      expect(dismissed, isTrue);
    });
  });
}
