import 'package:background_fetch/background_fetch.dart';
import 'package:dnd_test/notification_util.dart';
import 'package:do_not_disturb/do_not_disturb_plugin.dart';
import 'package:do_not_disturb/types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

String timezone = 'Asia/Dhaka';
final dndPlugin = DoNotDisturbPlugin();

Future<void> initTimezone() async {
  try {
    timezone = (await FlutterTimezone.getLocalTimezone()).identifier;
    print("timezone $timezone");
  } catch (e) {
    print('Could not get the local timezone');
  }
  tz.setLocalLocation(tz.getLocation(timezone));
}

@pragma('vm:entry-point')
void backgroundFetchHeadlessTask(HeadlessTask task) async {
  String taskId = task.taskId;
  bool isTimeout = task.timeout;
  if (isTimeout) {
    BackgroundFetch.finish(taskId);
    return;
  }
  tz.initializeTimeZones();
  await initTimezone();
  NotificationUtil.schedulePrayerReminders();
  BackgroundFetch.finish(taskId);
}

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) {}

Future<void> main() async {
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  bool hasAccess = await dndPlugin.isNotificationPolicyAccessGranted();
  print("isNotificationPolicyAccessGranted $hasAccess");
  if (!hasAccess) {
    dndPlugin.openNotificationPolicyAccessSettings();
  }
  tz.initializeTimeZones();
  await initTimezone();
  NotificationUtil.checkRequestAndInit();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        // This is the theme of your application.
        //
        // TRY THIS: Try running your application with "flutter run". You'll see
        // the application has a purple toolbar. Then, without quitting the app,
        // try changing the seedColor in the colorScheme below to Colors.green
        // and then invoke "hot reload" (save your changes or press the "hot
        // reload" button in a Flutter-supported IDE, or press "r" if you used
        // the command line to start the app).
        //
        // Notice that the counter didn't reset back to zero; the application
        // state is not lost during the reload. To reset the state, use hot
        // restart instead.
        //
        // This works for code too, not just values: Most code changes can be
        // tested with just a hot reload.
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const App(),
    );
  }
}

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  Future<void> _initPlatformState() async {
    // Configure BackgroundFetch.
    await BackgroundFetch.configure(
      BackgroundFetchConfig(
        minimumFetchInterval: 720,
        stopOnTerminate: false,
        enableHeadless: true,
        requiresBatteryNotLow: false,
        requiresCharging: false,
        requiresStorageNotLow: false,
        requiresDeviceIdle: false,
        requiredNetworkType: NetworkType.NONE,
        startOnBoot: true,
      ),
      (String taskId) async {
        tz.initializeTimeZones();
        await initTimezone();
        NotificationUtil.schedulePrayerReminders();
        BackgroundFetch.finish(taskId);
      },
      (String taskId) async {
        BackgroundFetch.finish(taskId);
      },
    );
    int status = await BackgroundFetch.status;
    print('[BackgroundFetch] status: $status');
    if (status == BackgroundFetch.STATUS_AVAILABLE) {
      BackgroundFetch.registerHeadlessTask(backgroundFetchHeadlessTask);
    }
  }

  void _onDidReceiveForegroundNotification() {
    didReceiveForegroundNotificationStream.stream.listen((
      NotificationResponse detail,
    ) async {
      if (!mounted) return;
      print('didReceiveForegroundNotificationStream $detail');
    });
  }

  @override
  void initState() {
    _initPlatformState();
    _onDidReceiveForegroundNotification();
    NotificationUtil.schedulePrayerReminders();
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          TextButton(
            onPressed: () {
              NotificationUtil.testNotification();
            },
            child: Text('Test Notification'),
          ),
          TextButton(
            onPressed: () {
              dndPlugin.setInterruptionFilter(InterruptionFilter.all);
            },
            child: Text('DND OFF'),
          ),

          TextButton(
            onPressed: () {
              dndPlugin.setInterruptionFilter(InterruptionFilter.none);
            },
            child: Text('DND ON'),
          ),
        ],
      ),
    );
  }
}
