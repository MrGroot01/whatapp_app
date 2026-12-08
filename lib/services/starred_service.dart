import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/starred_message.dart';
import 'database_helper.dart';
import 'message_sync_service.dart';

class StarredService {
  StarredService._();

  static const int _dayMs = 24 * 60 * 60 * 1000;

  static final ValueNotifier<int> version = ValueNotifier<int>(0);

  static StreamSubscription<DatabaseEvent>? _sub;
  static String _syncUid = '';

  static String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  static DatabaseReference _ref(String uid) =>
      FirebaseDatabase.instance.ref('users/$uid/starred');

  static void _bump() => version.value++;

  static Future<List<StarredMessage>> load(
      String owner, {
        String? chatId,
      }) async {
    final db = await DatabaseHelper.getDatabase();

    final rows = await db.query(
      'starred_messages',
      where: chatId == null ? 'owner = ?' : 'owner = ? AND chat_id = ?',
      whereArgs: chatId == null ? [owner] : [owner, chatId],
      orderBy: 'starred_at DESC',
    );

    return rows.map(StarredMessage.fromDb).toList();
  }

  static Future<void> star(StarredMessage s) async {
    final db = await DatabaseHelper.getDatabase();

    await db.insert(
      'starred_messages',
      s.toDb(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _bump();

    unawaited(
      _ref(s.ownerUid)
          .child(s.chatId)
          .child(s.messageId)
          .set(s.toFirebase())
          .catchError((Object e) {
        debugPrint('Star save failed: $e');
      }),
    );
  }

  static Future<void> unstar(
      String owner,
      String chatId,
      String messageId,
      ) async {
    final db = await DatabaseHelper.getDatabase();

    await db.delete(
      'starred_messages',
      where: 'owner = ? AND chat_id = ? AND message_id = ?',
      whereArgs: [owner, chatId, messageId],
    );
    _bump();

    unawaited(
      _ref(owner).child(chatId).child(messageId).remove().catchError(
            (Object e) {
          debugPrint('Unstar failed: $e');
        },
      ),
    );
  }

  static Future<void> reconcileChat({
    required String owner,
    required String chatId,
    required Set<String> existingIds,
  }) async {
    final db = await DatabaseHelper.getDatabase();

    final rows = await db.query(
      'starred_messages',
      columns: ['message_id', 'original_deleted_at'],
      where: 'owner = ? AND chat_id = ?',
      whereArgs: [owner, chatId],
    );
    if (rows.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    var changed = false;

    for (final r in rows) {
      final id = r['message_id'] as String;
      final deletedAt = (r['original_deleted_at'] as int?) ?? 0;
      final exists = existingIds.contains(id);

      if (!exists && deletedAt == 0) {
        await _setDeletedAt(db, owner, chatId, id, now);
        changed = true;
      } else if (exists && deletedAt > 0) {
        await _setDeletedAt(db, owner, chatId, id, 0);
        changed = true;
      }
    }

    if (changed) _bump();
  }

  static Future<void> _setDeletedAt(
      Database db,
      String owner,
      String chatId,
      String messageId,
      int value,
      ) async {
    await db.update(
      'starred_messages',
      {'original_deleted_at': value},
      where: 'owner = ? AND chat_id = ? AND message_id = ?',
      whereArgs: [owner, chatId, messageId],
    );

    unawaited(
      _ref(owner)
          .child(chatId)
          .child(messageId)
          .update({'originalDeletedAt': value}).catchError((Object e) {
        debugPrint('Star update failed: $e');
      }),
    );
  }

  static Future<void> purgeExpired(String owner) async {
    final db = await DatabaseHelper.getDatabase();

    final limit = DateTime.now().millisecondsSinceEpoch -
        StarredMessage.holdDays * _dayMs;

    final rows = await db.query(
      'starred_messages',
      columns: ['chat_id', 'message_id'],
      where: 'owner = ? AND original_deleted_at > 0 '
          'AND original_deleted_at < ?',
      whereArgs: [owner, limit],
    );
    if (rows.isEmpty) return;

    for (final r in rows) {
      final chatId = r['chat_id'] as String;
      final messageId = r['message_id'] as String;

      await db.delete(
        'starred_messages',
        where: 'owner = ? AND chat_id = ? AND message_id = ?',
        whereArgs: [owner, chatId, messageId],
      );

      unawaited(
        _ref(owner).child(chatId).child(messageId).remove().catchError(
              (Object e) {
            debugPrint('Star purge failed: $e');
          },
        ),
      );
    }
    _bump();
  }

  static void startSync() {
    final uid = _uid;
    if (uid == null) return;
    if (_sub != null && _syncUid == uid) return;

    _sub?.cancel();
    _syncUid = uid;

    _sub = _ref(uid).onValue.listen(
          (event) => _applySnapshot(uid, event.snapshot.value),
      onError: (Object e) {
        debugPrint('Starred sync error: $e');
        _sub?.cancel();
        _sub = null;
        _syncUid = '';
      },
    );
  }

  static void stopSync() {
    _sub?.cancel();
    _sub = null;
    _syncUid = '';
  }

  static Future<void> _applySnapshot(String uid, Object? value) async {
    final list = <StarredMessage>[];

    if (value is Map) {
      value.forEach((chatId, messages) {
        if (messages is! Map) return;
        messages.forEach((messageId, data) {
          if (data is! Map) return;
          list.add(
            StarredMessage.fromFirebase(
              uid,
              chatId.toString(),
              messageId.toString(),
              data,
            ),
          );
        });
      });
    }

    if (list.isEmpty &&
        MessageSyncService.connection.value != ConnState.online) {
      return;
    }

    try {
      final db = await DatabaseHelper.getDatabase();

      await db.transaction((txn) async {
        await txn.delete(
          'starred_messages',
          where: 'owner = ?',
          whereArgs: [uid],
        );
        for (final s in list) {
          await txn.insert(
            'starred_messages',
            s.toDb(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
      _bump();
    } catch (e) {
      debugPrint('Starred sync save failed: $e');
    }
  }
}