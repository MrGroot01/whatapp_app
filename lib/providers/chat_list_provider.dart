import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../services/group_service.dart';
import '../services/message_sync_service.dart';
import '../models/chat_row.dart';
import '../models/contact.dart';
import '../models/last_message.dart';


class ChatListProvider extends ChangeNotifier {
  final FirebaseDatabase _database = FirebaseDatabase.instance;

  final Map<String, StreamSubscription<DatabaseEvent>> _lastSubs = {};
  final Map<String, LastMessage> _last = {};

  final Map<String, int> _clearedAt = {};
  StreamSubscription<DatabaseEvent>? _clearedSub;

  // chats I archived (the ids saved in users/{me}/archivedChats)
  final Set<String> _archived = {};
  StreamSubscription<DatabaseEvent>? _archivedSub;

  // group id -> time of the newest message I have seen (users/{me}/lastRead)
  final Map<String, int> _lastRead = {};
  StreamSubscription<DatabaseEvent>? _lastReadSub;

  Timer? _clockTimer;
  bool _started = false;
  bool _disposed = false;

  String get _me => FirebaseAuth.instance.currentUser?.uid ?? '';

  void start() {

    if (_started) return;
    _started = true;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      _listenCleared(uid);
      _listenArchived(uid);
      _listenLastRead(uid);
    }

    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) => _notify());
  }

  String chatIdWith(String contactId) {
    return ([_me, contactId]..sort()).join('_');
  }

  void watchChat(String chatId) {
    if (_disposed || chatId.isEmpty || _lastSubs.containsKey(chatId)) return;

    _lastSubs[chatId] = _database
        .ref('chats/$chatId/messages')
        .limitToLast(1)
        .onValue
        .listen(
          (event) {
        if (_disposed) return;

        LastMessage? newest;
        final v = event.snapshot.value;
        if (v is Map) {
          for (final entry in v.entries) {
            final d = entry.value;
            if (d is Map) {
              newest = LastMessage.fromMap(Map<dynamic, dynamic>.from(d));
            }
          }
        }

        if (newest == null) {
          _last.remove(chatId);
        } else {
          _last[chatId] = newest;
        }
        notifyListeners();
      },
      onError: (Object e) {
        // for example: no permission for this chat
        debugPrint('[ChatListProvider] Last message error ($chatId): $e');
      },
    );
  }

  void forgetChat(String chatId) {
    _lastSubs.remove(chatId)?.cancel();
    _last.remove(chatId);
  }

  LastMessage? visibleLast(String chatId) {
    final m = _last[chatId];
    if (m == null) return null;
    if (m.expireAtMs > 0 && m.expireAtMs <= MessageSyncService.nowMs()) {
      return null;
    }
    final clearedAt = _clearedAt[chatId];
    if (clearedAt != null && m.timeMs <= clearedAt) return null;
    return m;
  }

  bool isHidden(String chatId) {
    return _clearedAt.containsKey(chatId) && visibleLast(chatId) == null;
  }

  // is this chat in the Archived list?
  bool isArchived(String chatId) => _archived.contains(chatId);

  // a copy of all archived chat ids
  Set<String> get archivedIds => Set<String>.of(_archived);

  // does this chat have a message I have not read?
  bool isUnread(String chatId, {required bool isGroup}) {
    final m = visibleLast(chatId);
    if (m == null) return false;
    if (m.senderId == _me) return false; // my own message
    if (isGroup) return m.timeMs > (_lastRead[chatId] ?? 0);
    return m.status < 2; // 2 = read
  }

  // true when any archived chat has an unread message (no count, just yes/no)
  bool hasUnreadArchived({
    required List<Contact> contacts,
    required List<GroupItem> groups,
  }) {
    for (final g in groups) {
      if (isArchived(g.id) && isUnread(g.id, isGroup: true)) return true;
    }
    for (final c in contacts) {
      final chatId = chatIdWith(c.id);
      if (isArchived(chatId) && isUnread(chatId, isGroup: false)) return true;
    }
    return false;
  }

  // archived = false -> the main chat list (archived chats are left out)
  // archived = true  -> only the archived chats (for the Archived screen)
  List<ChatRow> buildRows({
    required List<Contact> contacts,
    required List<GroupItem> groups,
    required String query,
    bool archived = false,
  }) {
    final q = query.toLowerCase();
    final searching = q.isNotEmpty;

    final rows = <ChatRow>[];

    for (final g in groups) {
      if (!g.name.toLowerCase().contains(q)) continue;
      if (isArchived(g.id) != archived) continue;
      if (!searching && isHidden(g.id)) continue;
      rows.add(ChatRow(group: g, timeMs: visibleLast(g.id)?.timeMs ?? 0));
    }

    for (final c in contacts) {
      // search finds a contact by name or phone number
      final matches = c.name.toLowerCase().contains(q) || c.phone.contains(q);
      if (!matches) continue;
      final chatId = chatIdWith(c.id);
      if (isArchived(chatId) != archived) continue;
      if (!searching && isHidden(chatId)) continue;
      rows.add(ChatRow(contact: c, timeMs: visibleLast(chatId)?.timeMs ?? 0));
    }

    rows.sort((a, b) {
      if (a.timeMs != b.timeMs) return b.timeMs.compareTo(a.timeMs);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return rows;
  }

  void _listenCleared(String uid) {
    _clearedSub = _database.ref('users/$uid/clearedChats').onValue.listen(
          (event) {
        if (_disposed) return;
        final map = <String, int>{};
        final v = event.snapshot.value;
        if (v is Map) {
          v.forEach((key, t) {
            if (t is num) map[key.toString()] = t.toInt();
          });
        }
        _clearedAt
          ..clear()
          ..addAll(map);
        notifyListeners();
      },
      onError: (Object e) =>
          debugPrint('[ChatListProvider] Cleared chats error: $e'),
    );
  }

  void _listenArchived(String uid) {
    _archivedSub = _database.ref('users/$uid/archivedChats').onValue.listen(
          (event) {
        if (_disposed) return;
        final ids = <String>{};
        final v = event.snapshot.value;
        if (v is Map) {
          v.forEach((key, flag) {
            if (flag == true) ids.add(key.toString());
          });
        }
        _archived
          ..clear()
          ..addAll(ids);
        notifyListeners();
      },
      onError: (Object e) =>
          debugPrint('[ChatListProvider] Archived chats error: $e'),
    );
  }

  void _listenLastRead(String uid) {
    _lastReadSub = _database.ref('users/$uid/lastRead').onValue.listen(
          (event) {
        if (_disposed) return;
        final map = <String, int>{};
        final v = event.snapshot.value;
        if (v is Map) {
          v.forEach((key, t) {
            if (t is num) map[key.toString()] = t.toInt();
          });
        }
        _lastRead
          ..clear()
          ..addAll(map);
        notifyListeners();
      },
      onError: (Object e) =>
          debugPrint('[ChatListProvider] Last read error: $e'),
    );
  }

  Future<void> deleteChatsForMe(Set<String> chatIds) async {
    final me = _me;
    if (me.isEmpty || chatIds.isEmpty) return;

    final updates = <String, Object?>{
      for (final id in chatIds)
        'users/$me/clearedChats/$id': ServerValue.timestamp,
    };
    await _database.ref().update(updates).timeout(
      const Duration(seconds: 15),
    );
  }

  // Archive: only a flag is saved. No message or media is touched.
  Future<void> archiveChats(Set<String> chatIds) async {
    final me = _me;
    if (me.isEmpty || chatIds.isEmpty) return;

    final updates = <String, Object?>{
      for (final id in chatIds) 'users/$me/archivedChats/$id': true,
    };
    await _database.ref().update(updates).timeout(
      const Duration(seconds: 15),
    );
  }

  // Unarchive: the flag is removed (null removes a value in Firebase).
  Future<void> unarchiveChats(Set<String> chatIds) async {
    final me = _me;
    if (me.isEmpty || chatIds.isEmpty) return;

    final updates = <String, Object?>{
      for (final id in chatIds) 'users/$me/archivedChats/$id': null,
    };
    await _database.ref().update(updates).timeout(
      const Duration(seconds: 15),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _clockTimer?.cancel();
    _clockTimer = null;
    _clearedSub?.cancel();
    _clearedSub = null;
    _archivedSub?.cancel();
    _archivedSub = null;
    _lastReadSub?.cancel();
    _lastReadSub = null;
    _lastRead.clear();
    for (final s in _lastSubs.values) {
      s.cancel();
    }
    _lastSubs.clear();
    _last.clear();
    _archived.clear();
    super.dispose();
  }
}