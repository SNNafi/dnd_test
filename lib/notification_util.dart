import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
      );

  static AndroidNotificationDetails generalChannelDetail =
      const AndroidNotificationDetails(
        '110',
        'General',
        channelDescription: 'General Notification',
        importance: Importance.max,
        priority: Priority.high,
        ticker: 'general-notification',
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

  static void onDidReceiveNotificationResponse(NotificationResponse details) {
    print('onDidReceiveNotificationResponse $details');
    final String? payload = details.payload;
    if (details.payload != null) {
      print('notification payload: $payload');
    }
    didReceiveForegroundNotificationStream.add(details);
  }

  static void testNotification() async {
    print("testNotification=");
    NotificationDetails notificationDetails = NotificationDetails(
      android: generalChannelDetail,
    );
    await flutterLocalNotificationsPlugin.show(
      0,
      'Title',
      'Body',
      notificationDetails,
    );

    await scheduleNotification(
      id: 1,
      title: 'Scheduled Title',
      body: 'Scheduled Body',
      dateTime: tz.TZDateTime.from(
        DateTime.now().add(Duration(seconds: 20)),
        tz.local,
      ),
      payload: jsonEncode({'dnd_action': 'enable'}),
    );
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

      print('scheduleNotification $id $title $body $dateTime');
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

      if (payload != null && payload.contains('dnd_action')) {
        _scheduleDNDOffNotification(id: id, dateTime: dateTime);
      }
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

  static schedulePrayerReminders() async {
    print('schedulePrayerReminders');

    final now = DateTime.now();
    List<DateTime> times = [
      now.copyWith(hour: 5, minute: 0),
      now.copyWith(hour: 11, minute: 50),
      now.copyWith(hour: 16, minute: 05),
      now.copyWith(hour: 17, minute: 52),
      now.copyWith(hour: 19, minute: 03),
    ];

    for (int i = 0; i < times.length; i++) {
      final time = times[i];
      final (datetime, isNextDay) = getPrayerTZDateTime(time, time);

      scheduleNotification(
        id: i,
        title: 'Test Prayer ${i + 1}',
        body: 'Test Prayer Body',
        dateTime: datetime,
        payload: jsonEncode({'dnd_action': 'enable'}),
      );
    }
  }
}
