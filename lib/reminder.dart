// Daily reminder: one local notification at a set time (default 8:30 PM)
// asking the user to update today's entries. Works offline.

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'attention.dart' show Alert;
import 'strings.dart';

class Reminder {
  Reminder._();

  static const _id = 1;
  static const _channelId = 'daily_reminder';
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Called when the user taps the reminder while the app is running or in
  /// the background. The app sets it to "show the Today screen".
  static void Function()? onTap;

  static Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('Reminder: timezone lookup failed, using Asia/Kolkata ($e)');
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (_) => onTap?.call(),
    );
    _ready = true;
  }

  /// Asks for notification permission (Android 13+, iOS). Returns true if granted.
  static Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
  }

  static Future<bool?> permissionEnabled() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return android.areNotificationsEnabled();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return (await ios?.checkPermissions())?.isEnabled;
  }

  /// Next occurrence of [hour]:[minute] after [now], in local time.
  static tz.TZDateTime nextAt(int hour, int minute, tz.TZDateTime now) {
    var t = tz.TZDateTime(now.location, now.year, now.month, now.day, hour, minute);
    if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
    return t;
  }

  /// Replaces any existing reminder with one repeating daily at [hour]:[minute].
  static Future<void> schedule({
    required int hour,
    required int minute,
    required String lang,
  }) async {
    await init();
    await _plugin.cancel(id: _id);
    await _plugin.zonedSchedule(
      id: _id,
      title: tr(lang, 'reminderTitle'),
      body: tr(lang, 'reminderBody'),
      scheduledDate: nextAt(hour, minute, tz.TZDateTime.now(tz.local)),
      notificationDetails: _details(lang),
      // Inexact is fine for a reminder and needs no exact-alarm permission.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// True when the app was started by tapping the reminder.
  static Future<bool> launchedFromReminder() async {
    await init();
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp ?? false;
  }

  static NotificationDetails _details(String lang) => NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          tr(lang, 'dailyReminder'),
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: const DarwinNotificationDetails(),
      );

  /// A notification right away (a budget just crossed).
  static Future<void> showAlert(int id, String title, String body, String lang) async {
    await init();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails('bills_pay', tr(lang, 'alertChannel'),
            importance: Importance.defaultImportance, priority: Priority.defaultPriority),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }

  /// Shows the reminder right now. Debug builds only, for testing on a device.
  static Future<void> showNow(String lang) async {
    await init();
    await _plugin.show(
      id: 2,
      title: tr(lang, 'reminderTitle'),
      body: tr(lang, 'reminderBody'),
      notificationDetails: _details(lang),
    );
  }

  static Future<void> cancel() async {
    await init();
    await _plugin.cancel(id: _id);
  }

  /// Bill and pay-day reminders: cancels [oldIds], then schedules [alerts]
  /// (one-off, at their own times). Returns the ids now scheduled.
  static Future<List<int>> scheduleAlerts(
      List<Alert> alerts, List<int> oldIds, String lang) async {
    await init();
    for (final id in oldIds) {
      await _plugin.cancel(id: id);
    }
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'bills_pay',
        tr(lang, 'alertChannel'),
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    final done = <int>[];
    final now = DateTime.now();
    for (final a in alerts) {
      if (!a.when.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: a.id,
        title: a.title,
        body: a.body,
        scheduledDate: tz.TZDateTime.from(a.when, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      done.add(a.id);
    }
    return done;
  }
}
