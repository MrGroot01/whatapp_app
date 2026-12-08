import 'dart:async';
import 'dart:convert';
import 'push_queue.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import 'database_helper.dart';

enum ConnState { online, connecting, offline }

class MessageSyncService {
  MessageSyncService._();

  static final ValueNotifier<ConnState> connection =
  ValueNotifier<ConnState>(ConnState.online);
  static final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);
  static final ValueNotifier<bool> backOnline = ValueNotifier<bool>(false);

  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static const Duration _timeout = Duration(seconds: 10);

  static StreamSubscription<List<ConnectivityResult>>? _networkSub;
  static StreamSubscription<DatabaseEvent>? _connectedSub;
  static StreamSubscription<DatabaseEvent>? _offsetSub;
  static Timer? _tick;
  static Timer? _downTimer;
  static Timer? _backTimer;

  static bool _started = false;
  static bool _hasNetwork = true;
  static bool _fbConnected = false;
  static bool _fbDownConfirmed = false;
  static bool _wentDown = false;
  static bool _flushing = false;
  static bool _flushAgain = false;
  static int _serverOffsetMs = 0;
  static DateTime _lastKick = DateTime.fromMillisecondsSinceEpoch(0);

  static String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  static int nowMs() =>
      DateTime.now().millisecondsSinceEpoch + _serverOffsetMs;

  static Future<void> start() async {
    if (_started) return;
    _started = true;
    _wentDown = false;

    final first = await Connectivity().checkConnectivity();
    if (!_started) return;
    _hasNetwork = _networkOn(first);
    connection.value = ConnState.online;
    backOnline.value = false;

    _networkSub = Connectivity().onConnectivityChanged.listen((results) {
      final had = _hasNetwork;
      _hasNetwork = _networkOn(results);
      if (_hasNetwork && !had) _networkCameBack();
      _recompute();
    });

    final db = FirebaseDatabase.instance;
    _connectedSub = db.ref('.info/connected').onValue.listen((event) {
      _fbConnected = event.snapshot.value == true;
      _downTimer?.cancel();

      if (_fbConnected) {
        _fbDownConfirmed = false;
      } else {
        _downTimer = Timer(const Duration(seconds: 2), () {
          _fbDownConfirmed = true;
          _recompute();
        });
      }
      _recompute();
    });

    _offsetSub = db.ref('.info/serverTimeOffset').onValue.listen((event) {
      final v = event.snapshot.value;
      if (v is num) _serverOffsetMs = v.toInt();
    });

    _tick = Timer.periodic(const Duration(seconds: 3), (_) => _onTick());

    await _refreshCounts();
    _recompute();
    unawaited(flush());
  }

  static void stop() {
    _started = false;
    _networkSub?.cancel();
    _networkSub = null;
    _connectedSub?.cancel();
    _connectedSub = null;
    _offsetSub?.cancel();
    _offsetSub = null;
    _tick?.cancel();
    _downTimer?.cancel();
    _backTimer?.cancel();
    _fbConnected = false;
    _fbDownConfirmed = false;
    _wentDown = false;
  }

  static bool _networkOn(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  static void _recompute() {
    final ConnState next;
    if (!_hasNetwork) {
      next = ConnState.offline;
    } else if (_fbConnected) {
      next = ConnState.online;
    } else if (_fbDownConfirmed) {
      next = ConnState.connecting;
    } else {
      next = ConnState.online;
    }

    if (next == connection.value) return;
    connection.value = next;

    if (next == ConnState.online) {
      _backTimer?.cancel();
      if (_wentDown) {
        _wentDown = false;
        backOnline.value = true;
        _backTimer = Timer(
          const Duration(seconds: 4),
              () => backOnline.value = false,
        );
      }
      unawaited(flush());
    } else {
      _wentDown = true;
      _backTimer?.cancel();
      backOnline.value = false;
    }
  }

  static void _networkCameBack() {
    Timer(const Duration(seconds: 1), () {
      if (_started && _hasNetwork && !_fbConnected) {
        unawaited(_kickFirebase());
      }
    });
  }

  static Future<void> _kickFirebase() async {
    final now = DateTime.now();
    if (now.difference(_lastKick) < const Duration(seconds: 5)) return;
    _lastKick = now;

    try {
      final db = FirebaseDatabase.instance;
      await db.goOffline();
      await db.goOnline();
    } catch (e) {
      debugPrint('Reconnect failed: $e');
    }
  }

  static void _onTick() {
    if (!_started) return;

    if (_hasNetwork && !_fbConnected && _fbDownConfirmed) {
      unawaited(_kickFirebase());
    }

    if (connection.value == ConnState.online) {
      unawaited(flush());
    }
  }

  static Future<void> enqueue({
    required String chatId,
    required Map<String, dynamic> data,
    DateTime? sendAt,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Not logged in');

    final id =
    FirebaseDatabase.instance.ref('chats/$chatId/messages').push().key!;
    final timeMs = nowMs();

    final payload = Map<String, dynamic>.from(data)
      ..['senderId'] = uid
      ..['timeMs'] = timeMs
      ..['status'] = 0;

    await DatabaseHelper.outboxInsert(
      id: id,
      owner: uid,
      chatId: chatId,
      payload: jsonEncode(payload),
      createdMs: timeMs,
      sendAtMs: sendAt?.millisecondsSinceEpoch ?? 0,
    );
    _bump();

    unawaited(flush());
  }

  static Future<void> retry(String id) async {
    await DatabaseHelper.outboxRetry(id);
    _bump();
    unawaited(flush());
  }

  static Future<void> discard(String id) async {
    await DatabaseHelper.outboxDelete(id);
    _bump();
  }

  static Future<void> flush() async {
    final uid = _uid;
    if (uid == null) return;

    if (_flushing) {
      _flushAgain = true;
      return;
    }

    _flushing = true;
    try {
      while (connection.value == ConnState.online) {
        final rows = await DatabaseHelper.outboxPending(uid);
        if (rows.isEmpty) break;

        final handled = await _sendRow(rows.first);
        if (!handled) break;
      }
    } finally {
      _flushing = false;
      unawaited(_refreshCounts());
      if (_flushAgain) {
        _flushAgain = false;
        unawaited(flush());
      }
    }
  }

  static Future<bool> _sendRow(Map<String, Object?> row) async {
    final id = row['id'] as String;
    final chatId = row['chat_id'] as String;
    final attempts = (row['attempts'] as int?) ?? 0;

    Map<String, dynamic>? parsed;

    try {
      parsed = Map<String, dynamic>.from(
        jsonDecode(row['payload'] as String) as Map,
      );
    } catch (_) {
      parsed = null;
    }

    if (parsed == null) {
      await DatabaseHelper.outboxMarkFailed(id);
      _bump();
      return true;
    }

    final payload = parsed;
    payload['status'] = 0;

    final sendAt = (row['send_at'] as int?) ?? 0;
    if (sendAt > 0) {
      payload['timeMs'] = nowMs();
    }

    final after = payload.remove('expireAfterMs');
    if (after is num && after > 0) {
      payload['expireAtMs'] =
          (payload['timeMs'] as num).toInt() + after.toInt();
    }

    final ref =
    FirebaseDatabase.instance.ref('chats/$chatId/messages/$id');

    try {
      if (attempts > 0) {
        final existing = await ref.get().timeout(_timeout);

        if (existing.exists) {
          await DatabaseHelper.outboxDelete(id);
          _bump();
          return true;
        }
      }

      await DatabaseHelper.outboxMarkAttempt(id);

      await ref.set(payload).timeout(_timeout);

      await DatabaseHelper.outboxDelete(id);
      _bump();

      unawaited(
        PushQueue.add(chatId: chatId, messageId: id, data: payload),
      );

      return true;
    } on FirebaseException catch (e) {
      debugPrint('Send failed: ${e.code} ${e.message}');

      if (e.code == 'permission-denied') {
        await DatabaseHelper.outboxMarkFailed(id);
        _bump();
        return true;
      }

      return false;
    } catch (e) {
      debugPrint('Send failed: $e');
      return false;
    }
  }

  static void _bump() {
    version.value++;
    unawaited(_refreshCounts());
  }

  static Future<void> _refreshCounts() async {
    final uid = _uid;
    pendingCount.value =
    uid == null ? 0 : await DatabaseHelper.outboxPendingCount(uid);
  }
}