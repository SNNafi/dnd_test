import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sound_mode/sound_mode.dart';
import 'package:sound_mode/utils/ringer_mode_statuses.dart';
import 'package:timezone/timezone.dart' as tz;

import 'main.dart' show notificationTapBackground;

const kNotificationPermanentlyDenied = 'n_p_denied';
const kAskedForNotification = 'asked';

final StreamController<NotificationResponse>
didReceiveForegroundNotificationStream =
    StreamController<NotificationResponse>.broadcast();

class NotificationUtil {
  static FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  NotificationUtil._();

  static AndroidNotificationChannel generalChannel =
      const AndroidNotificationChannel(
        '110',
        'General',
        description: 'General Notification',
        importance: Importance.max,
        bypassDnd: true,
      );

  static AndroidNotificationDetails generalChannelDetail =
      const AndroidNotificationDetails(
        '110',
        'General',
        channelDescription: 'General Notification',
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'general-notification',
        channelBypassDnd: true,
      );

  static final List<int> _prayersNotificationIds = [
    9991,
    9992,
    9993,
    9994,
    9995,
  ];

  static Future<void> init() async {
    print("NotificationUtil.init()");
    try {
      await NotificationUtil.initLocalNotifications();
      await NotificationUtil.requestPermission();
      await NotificationUtil.requestFCMPermission();
    } catch (e, s) {
      print(e);
      print(s);
    } finally {
      final status = await NotificationUtil.areNotificationsEnabled();
      final sharedPreferences = await SharedPreferences.getInstance();
      sharedPreferences.setBool(kNotificationPermanentlyDenied, !status);
      if (status) {
        NotificationUtil.schedulePrayerReminders();
      }
    }
  }

  static Future<void> checkPermissionAndInit() async {
    if ((await NotificationUtil.areNotificationsEnabled())) {
      await NotificationUtil.init();
    }
  }

  static Future<bool> isAskedForNotification() async {
    final prefs = await SharedPreferences.getInstance();
    final status = prefs.getBool(kAskedForNotification) ?? false;
    return status;
  }

  static Future<void> setAskedForNotification() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kAskedForNotification, true);
  }

  static Future<bool> checkRequestAndInit() async {
    print("checkRequestAndInit");
    if (!(await NotificationUtil.areNotificationsEnabled())) {
      final sharedPreferences = await SharedPreferences.getInstance();
      final status = await Permission.notification.status;
      bool isNotificationPermanentlyDenied = false;
      if (sharedPreferences.containsKey(kNotificationPermanentlyDenied)) {
        isNotificationPermanentlyDenied =
            sharedPreferences.getBool(kNotificationPermanentlyDenied) ?? false;
      }
      print(status);
      print('kNotificationPermanentlyDenied $isNotificationPermanentlyDenied');
      if (isNotificationPermanentlyDenied) {
        Geolocator.openAppSettings();
        return false;
      } else {
        await init();
        return await NotificationUtil.areNotificationsEnabled();
      }
    }
    return true;
  }

  static Future<void> initLocalNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('ic_notification');

    const InitializationSettings initializationSettings =
        InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: DarwinInitializationSettings(),
        );
    flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(generalChannel);
  }

  static Future<bool> areNotificationsEnabled() async {
    if (Platform.isAndroid) {
      final status = await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.areNotificationsEnabled();
      return status ?? false;
    } else {
      final status = await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.checkPermissions();
      return status?.isEnabled ?? false;
    }
  }

  static Future<void> requestPermission() async {
    try {
      if (Platform.isAndroid) {
        await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
        await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestExactAlarmsPermission();
      } else {
        await flutterLocalNotificationsPlugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } catch (e) {
      print(e);
    }
  }

  static Future<void> requestFCMPermission() async {}

  static Future<void> bypassDND() async {
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationPolicyAccess();
  }

  static void onDidReceiveNotificationResponse(NotificationResponse details) {
    print('onDidReceiveNotificationResponse $details');
    final String? payload = details.payload;
    if (details.payload != null) {
      print('notification payload: $payload');
    }
    didReceiveForegroundNotificationStream.add(details);
  }

  static void testNotification() async {
    print("testNotification");
    NotificationDetails notificationDetails = NotificationDetails(
      android: generalChannelDetail,
    );
    await flutterLocalNotificationsPlugin.show(
      0,
      'Title',
      'Body',
      notificationDetails,
    );
  }

  static void testScheduledNotification() async {
    print("testScheduledNotification");

    final time = tz.TZDateTime.from(
      DateTime.now().add(Duration(seconds: 20)),
      tz.local,
    );

    bool status = await AndroidAlarmManager.oneShotAt(
      time.add(Duration(seconds: 10)),
      100000 + 1,
      callback,
      alarmClock: true,
      allowWhileIdle: true,
      exact: true,
      wakeup: true,
      rescheduleOnReboot: true,
      params: {'silent': 1},
    );

    print('Scheduled enable silent mode $status');

    status = await AndroidAlarmManager.oneShotAt(
      time.add(Duration(minutes: 1)),
      100000 + 2,
      callback,
      alarmClock: true,
      allowWhileIdle: true,
      exact: true,
      wakeup: true,
      rescheduleOnReboot: true,
      params: {'silent': 0},
    );

    print('Scheduled disable silent mode $status');
  }

  // Scheduling Notification

  static scheduleNotification({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime dateTime,
    String? payload,
  }) async {
    try {
      final status = await NotificationUtil.areNotificationsEnabled();
      if (!status) return;

      await cancelNotification(id);
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        dateTime,
        NotificationDetails(android: generalChannelDetail),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
      print('scheduleNotification $id $title $body $dateTime');
    } catch (e) {
      print(e);
    }
  }

  static _scheduleDNDOffNotification({
    required int id,
    required tz.TZDateTime dateTime,
  }) async {
    try {
      final status = await NotificationUtil.areNotificationsEnabled();
      if (!status) return;

      print(
        'scheduleDNDOffNotification ${id + 100000} ${dateTime.add(Duration(minutes: 1))}',
      );
      await cancelNotification(id + 100000);
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id + 100000,
        '',
        '',
        dateTime.add(Duration(minutes: 1)),
        NotificationDetails(android: generalChannelDetail),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: jsonEncode({'dnd_action': 'disable'}),
      );
    } catch (e) {
      print(e);
    }
  }

  static (tz.TZDateTime, bool) getPrayerTZDateTime(
    DateTime today,
    DateTime nextDay,
  ) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      today.hour,
      today.minute,
    );
    if (scheduledDate.isBefore(now)) {
      print("Next Day ${tz.local} $now $scheduledDate");
      scheduledDate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        nextDay.hour,
        nextDay.minute,
      );
      scheduledDate = scheduledDate.add(const Duration(days: 1));
      return (scheduledDate, true);
    }
    return (scheduledDate, false);
  }

  static Future<void> cancelNotification(int id) async {
    try {
      await flutterLocalNotificationsPlugin.cancel(id);
    } catch (_) {}
  }

  static Future<void> cancelAllNotifications() {
    print('cancelAllNotifications');
    return flutterLocalNotificationsPlugin.cancelAll();
  }

  static schedulePeriodicPrayerReminders() async {
    schedulePrayerReminders();
    bool status = await AndroidAlarmManager.periodic(
      Duration(hours: 6),
      99999,
      callback,
      allowWhileIdle: true,
      exact: true,
      wakeup: true,
      rescheduleOnReboot: true,
      params: {'periodic': 1},
    );

    print('Scheduled periodic $status');
  }

  static schedulePrayerReminders() async {
    print('schedulePrayerReminders');

    final now = DateTime.now();
    List<DateTime> times = [
      now.copyWith(hour: 5, minute: 0),
      now.copyWith(hour: 11, minute: 50),
      now.copyWith(hour: 15, minute: 45),
      now.copyWith(hour: 17, minute: 20),
      now.copyWith(hour: 19, minute: 15),
    ];

    for (int i = 0; i < times.length; i++) {
      final time = times[i];
      final (datetime, isNextDay) = getPrayerTZDateTime(time, time);

      bool status = await AndroidAlarmManager.oneShotAt(
        datetime.add(Duration(seconds: 10)),
        i + 100,
        callback,
        alarmClock: true,
        allowWhileIdle: true,
        exact: true,
        wakeup: true,
        rescheduleOnReboot: true,
        params: {'silent': 1},
      );

      print('Scheduled enable silent mode $status');

      status = await AndroidAlarmManager.oneShotAt(
        datetime.add(Duration(minutes: 1)),
        i + 1000,
        callback,
        alarmClock: true,
        allowWhileIdle: true,
        exact: true,
        wakeup: true,
        rescheduleOnReboot: true,
        params: {'silent': 0},
      );

      print('Scheduled disable silent mode $status');
    }
  }
}

@pragma('vm:entry-point')
Future<void> callback(int id, Map<String, dynamic> data) async {
  print('callback $id $data');
  if (data.containsKey('silent')) {
    final needsSilent = data['silent'] == 1;

    try {
      if (needsSilent) {
        await SoundMode.setSoundMode(RingerModeStatus.normal);
        await NotificationUtil.initLocalNotifications();
        NotificationDetails notificationDetails = NotificationDetails(
          android: NotificationUtil.generalChannelDetail,
        );
        await NotificationUtil.flutterLocalNotificationsPlugin.show(
          0,
          'Scheduled Title $id',
          'Scheduled Body $id',
          notificationDetails,
        );
        await Future.delayed(Duration(seconds: 5));
        final status = await SoundMode.setSoundMode(RingerModeStatus.silent);
        print('callback $status');
      } else {
        final status = await SoundMode.setSoundMode(RingerModeStatus.normal);
        print('callback $status');
      }
    } on PlatformException {
      print('Do Not Disturb access permissions required!');
    }
  } else if (data.containsKey('periodic')) {
    await NotificationUtil.initLocalNotifications();
    NotificationDetails _ = NotificationDetails(
      android: NotificationUtil.generalChannelDetail,
    );
    NotificationUtil.schedulePrayerReminders();
  }
}
