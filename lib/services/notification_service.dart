import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/app_text.dart';

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static final GlobalKey<NavigatorState> navigatorKey =
  GlobalKey<NavigatorState>();

  static void Function(String payload)? onNotificationTap;

  static void Function(String payload)? onChatNotificationTap;

  static String? launchPayload;

  static AndroidNotificationDetails get _androidDetails {
    final l = AppText.l;
    return AndroidNotificationDetails(
      'task_reminders',
      l.notifTaskChannel,
      channelDescription: l.notifTaskChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
    );
  }

  static int idFor(String chatId, String messageId) {
    var h = 0x811c9dc5; // FNV-1a
    for (final unit in '$chatId/$messageId'.codeUnits) {
      h ^= unit;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    final id = h & 0x3fffffff;
    return id == 0 ? 1 : id;
  }

  static const InitializationSettings _settings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(),
  );

  static void _onResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;

    if (payload.startsWith('chat|')) {
      onChatNotificationTap?.call(payload);
      return;
    }
    onNotificationTap?.call(payload);
  }


  static Future<void> init() async {
    if (_ready) return;

    try {
      tzdata.initializeTimeZones();

      await _plugin.initialize(
        settings: _settings,
        onDidReceiveNotificationResponse: _onResponse,
      );

      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        launchPayload = launch.notificationResponse?.payload;
      }

      final android = _plugin
          .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

      final granted =
      await android?.requestNotificationsPermission();

      debugPrint('Notification permission granted: $granted');

      _ready = true;
      debugPrint('Notification service initialized');
    } catch (e, stackTrace) {
      debugPrint('Notification initialization failed: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static Future<void> initQuiet() async {
    if (_ready) return;

    try {
      await _plugin.initialize(
        settings: _settings,
        onDidReceiveNotificationResponse: _onResponse,
      );
      _ready = true;
    } catch (e) {
      debugPrint('Quiet notification init failed: $e');
    }
  }


  static Future<bool> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
  }) async {
    if (!_ready) await init();
    if (!_ready) return false;

    if (!when.isAfter(DateTime.now())) return false;

    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: NotificationDetails(
          android: _androidDetails,
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return true;
    } catch (e) {
      debugPrint('Could not schedule the reminder: $e');
      return false;
    }
  }

  static Future<void> cancel(int id) async {
    if (!_ready || id == 0) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Could not cancel the reminder: $e');
    }
  }

  static Future<void> showIncomingMessage({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (!_ready) await init();
    if (!_ready) return;

    final l = AppText.l;

    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'incoming_messages',
            l.notifMessagesChannel,
            channelDescription: l.notifMessagesChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
            onlyAlertOnce: true,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('Could not show the message notification: $e');
    }
  }

  static Future<void> showMessageSent({
    required String messageType,
  }) async {
    if (!_ready) await init();
    if (!_ready) return;

    final l = AppText.l;

    final String body = switch (messageType) {
      'image' => l.sentPhoto,
      'file' => l.sentDocument,
      'contact' => l.sentContact,
      _ => l.sentMessage,
    };

    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: 'WhatsApp',
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'message_status',
            l.notifStatusChannel,
            channelDescription: l.notifStatusChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('Could not show sent notification: $e');
    }
  }
}