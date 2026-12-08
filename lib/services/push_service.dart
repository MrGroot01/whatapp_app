import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../views/chat_screen.dart';
import 'group_service.dart';
import '../core/app_text.dart';
import 'incoming_message_notifier.dart';
import 'notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await PushService.showFromMessage(message);
}

class PushService {
  PushService._();

  static bool _started = false;
  static String? _pendingPayload;

  static void init() {
    if (_started) return;
    _started = true;

    NotificationService.onChatNotificationTap = (payload) {
      unawaited(openChat(payload));
    };

    FirebaseMessaging.onMessage.listen((message) {
      final chatId = (message.data['chatId'] ?? '').toString();
      if (chatId.isNotEmpty && IncomingMessageNotifier.activeChatId == chatId) {
        return;
      }
      unawaited(showFromMessage(message));
    });

    final launch = NotificationService.launchPayload;
    if (launch != null && launch.startsWith('chat|')) {
      _pendingPayload = launch;
    }
  }

  static Future<void> showFromMessage(RemoteMessage message) async {
    await AppText.loadSaved();

    final d = message.data;
    final chatId = (d['chatId'] ?? '').toString();
    if (chatId.isEmpty) return;

    final messageId = (d['messageId'] ?? '').toString();
    final title = (d['title'] ?? '').toString();
    final body = (d['body'] ?? '').toString();
    final isGroup = (d['isGroup'] ?? '0').toString() == '1' ? '1' : '0';
    final senderId = (d['senderId'] ?? '').toString();

    await NotificationService.initQuiet();
    await NotificationService.showIncomingMessage(
      id: NotificationService.idFor(chatId, messageId),
      title: title.isEmpty ? AppText.l.newMessage : title,
      body: body,
      payload: 'chat|$chatId|$isGroup|$senderId',
    );
  }

  static void openPendingChat() {
    final payload = _pendingPayload;
    if (payload == null) return;
    _pendingPayload = null;
    unawaited(openChat(payload));
  }

  static Future<void> openChat(String payload) async {
    final nav = NotificationService.navigatorKey.currentState;
    final me = FirebaseAuth.instance.currentUser?.uid;

    if (nav == null || me == null) {
      _pendingPayload = payload;
      return;
    }

    final parts = payload.split('|');
    if (parts.length < 4) return;

    final chatId = parts[1];
    final isGroup = parts[2] == '1';
    final senderId = parts[3];

    if (IncomingMessageNotifier.activeChatId == chatId) return;

    final db = FirebaseDatabase.instance;

    try {
      if (isGroup) {
        final snap = await db.ref('groups/$chatId').get();
        final v = snap.value;
        if (v is! Map) return;
        final g = GroupItem.fromMap(chatId, Map<dynamic, dynamic>.from(v));

        nav.push(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              name: g.name,
              color: GroupService.colorFor(chatId),
              chatKey: chatId,
              isGroup: true,
            ),
          ),
        );
        return;
      }

      if (senderId.isEmpty) return;

      var name = '';
      var phone = '';
      var code = '+91';

      final saved = await db.ref('users/$me/contacts/$senderId').get();
      final sv = saved.value;
      if (sv is Map) {
        name = (sv['name'] ?? '').toString();
        phone = (sv['phone'] ?? '').toString();
        code = (sv['countryCode'] ?? '+91').toString();
      } else {
        final profile = await db.ref('publicProfiles/$senderId').get();
        final pv = profile.value;
        if (pv is Map) {
          name = (pv['name'] ?? '').toString();
          phone = (pv['phone'] ?? '').toString();
          code = (pv['countryCode'] ?? '+91').toString();
        }
      }

      nav.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            name: name.isEmpty ? AppText.l.chatWord : name,
            color: GroupService.colorFor(senderId),
            chatKey: '${me}_$senderId',
            phone: phone,
            countryCode: code,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Could not open the chat from the notification: $e');
    }
  }
}