
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

// What we know about one person: are they online, and when were they last seen
class Presence {
  final bool online;
  final int lastSeenMs; // 0 = never saved

  const Presence({required this.online, required this.lastSeenMs});

  factory Presence.fromValue(Object? value) {
    if (value is Map) {
      final ls = value['lastSeen'];
      return Presence(
        online: value['online'] == true,
        lastSeenMs: ls is num ? ls.toInt() : 0,
      );
    }
    return const Presence(online: false, lastSeenMs: 0);
  }
}

// Writes MY online / last seen status and lets other screens watch someone else's.
//
// Firebase path: presence/{uid} = { online: true or false, lastSeen: time }
//
//  - app open on screen        -> online: true
//  - app goes to the background -> online: false + lastSeen now
//  - internet lost / app killed -> Firebase itself writes online: false + lastSeen
//    (this is the onDisconnect rule, set again every time we connect)
//  - log out                    -> stop() writes offline BEFORE signing out
class PresenceService {
  PresenceService._();

  static StreamSubscription<DatabaseEvent>? _connSub;
  static StreamSubscription<User?>? _authSub;
  static AppLifecycleListener? _lifecycle;
  static bool _started = false;
  static bool _inForeground = true;
  static String _uid = '';

  static DatabaseReference _ref(String uid) =>
      FirebaseDatabase.instance.ref('presence/$uid');

  // call once after the first frame (see main.dart)
  static void init() {
    if (_started) return;
    _started = true;

    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);

    // starts by itself when a user is signed in
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        _detach();
      } else {
        _attach(user.uid);
      }
    });
  }

  // somebody else's status, live (for the chat header)
  static Stream<Presence> watch(String uid) {
    return _ref(uid).onValue.map((e) => Presence.fromValue(e.snapshot.value));
  }

  // call BEFORE signing out: writes "offline, last seen now"
  static Future<void> stop() async {
    final uid = _uid;
    _detach();
    if (uid.isEmpty) return;

    try {
      await _ref(uid)
          .set({'online': false, 'lastSeen': ServerValue.timestamp})
          .timeout(const Duration(seconds: 5));
      await _ref(uid).onDisconnect().cancel();
    } catch (e) {
      debugPrint('[PresenceService] stop failed: $e');
    }
  }

  // ---------- INSIDE ----------
  static void _attach(String uid) {
    if (_uid == uid && _connSub != null) return;
    _detach();
    _uid = uid;

    final state = WidgetsBinding.instance.lifecycleState;
    _inForeground = state == null || state == AppLifecycleState.resumed;

    // ".info/connected" turns true every time we (re)connect to Firebase
    _connSub = FirebaseDatabase.instance
        .ref('.info/connected')
        .onValue
        .listen((event) async {
      if (event.snapshot.value != true || _uid != uid) return;

      final ref = _ref(uid);
      try {
        // first the safety net, then the "online" mark
        await ref
            .onDisconnect()
            .set({'online': false, 'lastSeen': ServerValue.timestamp});
        if (_inForeground) {
          await ref.set({'online': true, 'lastSeen': ServerValue.timestamp});
        }
      } catch (e) {
        debugPrint('[PresenceService] connect failed: $e');
      }
    });
  }

  static void _detach() {
    _connSub?.cancel();
    _connSub = null;
    _uid = '';
  }

  static void _onLifecycle(AppLifecycleState state) {
    if (_uid.isEmpty) return;

    if (state == AppLifecycleState.resumed) {
      _inForeground = true;
      _write(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // "inactive" is ignored: it also happens for a permission box
      _inForeground = false;
      _write(false);
    }
  }

  static void _write(bool online) {
    final uid = _uid;
    if (uid.isEmpty) return;
    unawaited(
      _ref(uid)
          .set({'online': online, 'lastSeen': ServerValue.timestamp})
          .catchError((Object e) {
        debugPrint('[PresenceService] write failed: $e');
      }),
    );
  }

  // the screen does not need this, but it keeps tests and hot restarts clean
  static Future<void> dispose() async {
    await _authSub?.cancel();
    _authSub = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _detach();
    _started = false;
  }
}