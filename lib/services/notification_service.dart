import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'dart:typed_data';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  
  // Callback for when notification is tapped
  static Function(String?)? onNotificationTapped;

  Future<void> init() async {
    if (_initialized) return;

    print('NotificationService: Initializing...');

    // Timezone setup
    tz.initializeTimeZones();
    // Use default local timezone as provided by the OS without extra plugins
    // tz.setLocalLocation(tz.local); // tz.local is set by the engine on Android/iOS

    const AndroidInitializationSettings androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosInit = DarwinInitializationSettings();
    const InitializationSettings initSettings = InitializationSettings(android: androidInit, iOS: iosInit);
    
    final bool? initialized = await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        print('NotificationService: Notification tapped: ${response.payload}');
        // Handle notification tap
        if (onNotificationTapped != null) {
          onNotificationTapped!(response.payload);
        }
      },
    );

    print('NotificationService: Plugin initialized: $initialized');

    // Request permissions where needed
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final bool? notificationPermission = await androidImpl.requestNotificationsPermission();
        print('NotificationService: Notification permission: $notificationPermission');
        
        final bool? exactAlarmPermission = await androidImpl.requestExactAlarmsPermission();
        print('NotificationService: Exact alarm permission: $exactAlarmPermission');
      }
    } catch (e) {
      print('NotificationService: Error requesting Android permissions: $e');
    }
    
    try {
      final iosImpl = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final bool? iosPermission = await iosImpl.requestPermissions(alert: true, badge: true, sound: true);
        print('NotificationService: iOS permission: $iosPermission');
      }
    } catch (e) {
      print('NotificationService: Error requesting iOS permissions: $e');
    }

    _initialized = true;
  }

  Future<void> schedule(int id, String title, String body, DateTime when) async {
    if (!_initialized) await init();
    
    print('NotificationService: Scheduling notification');
    print('  ID: $id');
    print('  Title: $title');
    print('  Body: $body');
    print('  When: $when');
    print('  Current time: ${DateTime.now()}');
    print('  Time until notification: ${when.difference(DateTime.now())}');
    
    final tz.TZDateTime tzWhen = tz.TZDateTime.from(when, tz.local);
    print('  TZ When: $tzWhen');
    
    final vibrationPattern = Int64List.fromList([0, 1000, 500, 1000]);
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'task_reminders',
      'Task Reminders',
      channelDescription: 'Notifications for task reminders and alerts',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'Task Reminder',
      enableVibration: true,
      vibrationPattern: vibrationPattern,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      playSound: true,
    );
    
    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.critical,
    );
    
    final NotificationDetails details = NotificationDetails(
      android: androidDetails, 
      iOS: iosDetails,
    );
    
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tzWhen,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'task:$id',
      );
      print('NotificationService: Notification scheduled successfully');
    } catch (e) {
      print('NotificationService: Error scheduling notification: $e');
    }
  }

  Future<void> showImmediateReminder(int id, String title, String body) async {
    if (!_initialized) await init();
    
    print('NotificationService: Showing immediate notification');
    print('  ID: $id');
    print('  Title: $title');
    print('  Body: $body');
    
    final vibrationPattern = Int64List.fromList([0, 1000, 500, 1000, 500, 1000]);
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'task_alerts',
      'Task Alerts',
      channelDescription: 'Immediate task reminder alerts',
      importance: Importance.max,
      priority: Priority.high,
      ticker: 'Task Alert',
      enableVibration: true,
      vibrationPattern: vibrationPattern,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      autoCancel: false,
      ongoing: true,
      playSound: true,
    );
    
    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.critical,
    );
    
    final NotificationDetails details = NotificationDetails(
      android: androidDetails, 
      iOS: iosDetails,
    );
    
    try {
      await _plugin.show(
        id,
        title,
        body,
        details,
        payload: 'task:$id',
      );
      print('NotificationService: Immediate notification shown successfully');
    } catch (e) {
      print('NotificationService: Error showing immediate notification: $e');
    }
  }

  // Test method to trigger immediate notification
  Future<void> testNotification() async {
    await showImmediateReminder(999, 'Test Notification', 'This is a test notification to verify the system works');
  }

  Future<void> cancel(int id) async {
    if (!_initialized) await init();
    await _plugin.cancel(id);
  }
  
  Future<void> cancelAll() async {
    if (!_initialized) await init();
    await _plugin.cancelAll();
  }
  
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    if (!_initialized) await init();
    return await _plugin.pendingNotificationRequests();
  }
}
