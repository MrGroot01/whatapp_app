import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../core/app_text.dart';
import '../services/message_sync_service.dart';
import '../models/message.dart';
import '../services/push_queue.dart';

class ComposerProvider extends ChangeNotifier {
  ComposerProvider({
    required this.chatId,
    required this.myUid,
    required this.getDisappearMs,
  });

  final String chatId;
  final String myUid;
  final int Function() getDisappearMs;

  late final DatabaseReference _messagesRef =
  FirebaseDatabase.instance.ref('chats/$chatId/messages');

  Message? _replyingTo; // null = not replying
  File? _draftImageFile;
  String _draftImageName = '';
  bool _hasText = false;
  bool _showEmoji = false;
  bool _uploading = false;
  bool _disposed = false;

  Message? get replyingTo => _replyingTo;
  File? get draftImageFile => _draftImageFile;
  bool get hasText => _hasText;
  bool get showEmoji => _showEmoji;
  bool get uploading => _uploading;

  // ---------- SMALL STATE ----------
  void setHasText(bool value) {
    if (_hasText == value) return;
    _hasText = value;
    _notify();
  }

  void setShowEmoji(bool value) {
    if (_showEmoji == value) return;
    _showEmoji = value;
    _notify();
  }

  void startReply(Message msg) {
    _replyingTo = msg;
    _showEmoji = false;
    _notify();
  }

  void clearReply() {
    if (_replyingTo == null) return;
    _replyingTo = null;
    _notify();
  }

  void setDraftImage(File file, String name) {
    _draftImageFile = file;
    _draftImageName = name;
    _notify();
  }

  void clearDraftImage() {
    _draftImageFile = null;
    _draftImageName = '';
    _notify();
  }

  // The reply preview texts stay in English on purpose: they are saved
  // into Firebase and the other person reads them too.
  static String previewOf(Message m) {
    String t;
    switch (m.type) {
      case 'image':
        t = '📷 Photo';
        break;
      case 'file':
        t = '📄 ${m.fileName.isNotEmpty ? m.fileName : m.text}';
        break;
      case 'contact':
        t = '👤 ${m.contactName}';
        break;
      default:
        t = m.text;
    }
    return t.length > 100 ? '${t.substring(0, 100)}…' : t;
  }

  Map<String, dynamic> _withReply(Map<String, dynamic> data) {
    final r = _replyingTo;
    if (r != null) {
      data['replyToId'] = r.id;
      data['replyText'] = previewOf(r);
      data['replySenderId'] = r.senderId;
    }
    final disappearMs = getDisappearMs();
    if (disappearMs > 0) data['expireAfterMs'] = disappearMs;
    return data;
  }

  String _chatIdWith(String otherUid) {
    final parts = [myUid, otherUid]..sort();
    return parts.join('_');
  }

  void _resetAfterSend() {
    _hasText = false;
    _replyingTo = null;
    _draftImageFile = null;
    _draftImageName = '';
    _notify();
  }

  // ---------- SEND TEXT / PHOTO ----------
  Future<String?> sendMessage(String text) {
    return _enqueueDraft(
      text,
      failText: AppText.l.couldNotSendMessage,
    );
  }

  // ---------- SEND LATER ----------
  Future<String?> scheduleMessage(String text, DateTime when) {
    return _enqueueDraft(
      text,
      sendAt: when,
      failText: AppText.l.couldNotScheduleMessage,
    );
  }

  // ---------- SCHEDULE A CUSTOM MESSAGE (text + photo + document) ----------
  // text only        -> one text message
  // photo (+ text)   -> one photo message, the text is its caption
  // document         -> one extra message with the file
  Future<String?> scheduleCustom({
    required String text,
    File? imageFile,
    String imageName = '',
    File? docFile,
    String docName = '',
    required DateTime when,
  }) async {
    if (myUid.isEmpty) return AppText.l.pleaseLogInAgain;
    if (text.isEmpty && imageFile == null && docFile == null) {
      return AppText.l.nothingToSend;
    }

    try {
      // check the sizes first, so nothing is half scheduled
      String? imageBase64;
      if (imageFile != null) {
        imageBase64 = base64Encode(await imageFile.readAsBytes());
        if (imageBase64.length > 5 * 1024 * 1024) {
          return AppText.l.imageTooLarge;
        }
      }
      String? docBase64;
      if (docFile != null) {
        final bytes = await docFile.readAsBytes();
        if (bytes.length > maxDocBytes) {
          return 'File is too large (maximum 3 MB)';
        }
        docBase64 = base64Encode(bytes);
      }

      if (imageBase64 != null) {
        await MessageSyncService.enqueue(
          chatId: chatId,
          data: _withReply({
            'text': text,
            'type': 'image',
            'imageBase64': imageBase64,
            'fileName': imageName,
          }),
          sendAt: when,
        );
      } else if (text.isNotEmpty) {
        await MessageSyncService.enqueue(
          chatId: chatId,
          data: _withReply({'text': text, 'type': 'text'}),
          sendAt: when,
        );
      }

      if (docBase64 != null) {
        await MessageSyncService.enqueue(
          chatId: chatId,
          data: _withReply({
            'text': docName,
            'type': 'file',
            'fileName': docName,
            'imageBase64': docBase64,
          }),
          sendAt: when,
        );
      }

      clearReply();
      return null;
    } catch (e) {
      debugPrint('Schedule custom failed: $e');
      return AppText.l.couldNotScheduleMessage;
    }
  }

  Future<String?> _enqueueDraft(
      String text, {
        DateTime? sendAt,
        required String failText,
      }) async {
    final imageFile = _draftImageFile;
    final imageName = _draftImageName;

    if (text.isEmpty && imageFile == null) return AppText.l.nothingToSend;
    if (myUid.isEmpty) return AppText.l.pleaseLogInAgain;

    try {
      final data = <String, dynamic>{
        'text': text,
        'type': imageFile != null ? 'image' : 'text',
      };

      if (imageFile != null) {
        final imageBase64 = base64Encode(await imageFile.readAsBytes());
        if (imageBase64.length > 5 * 1024 * 1024) {
          return AppText.l.imageTooLarge;
        }
        data['imageBase64'] = imageBase64;
        data['fileName'] = imageName;
      }

      if (sendAt == null) {
        await MessageSyncService.enqueue(
          chatId: chatId,
          data: _withReply(data),
        );
      } else {
        await MessageSyncService.enqueue(
          chatId: chatId,
          data: _withReply(data),
          sendAt: sendAt,
        );
      }

      _resetAfterSend();
      return null;
    } catch (e) {
      debugPrint('Send failed: $e');
      return failText;
    }
  }

  // ---------- SHARE A CONTACT ----------
  Future<String?> sendSharedContact({
    required String uid,
    required String name,
    required String phone,
    required String countryCode,
  }) async {
    if (myUid.isEmpty) return AppText.l.pleaseLogInAgain;

    try {
      await MessageSyncService.enqueue(
        chatId: chatId,
        data: _withReply({
          'text': name,
          'type': 'contact',
          'contactUid': uid,
          'contactName': name,
          'contactPhone': phone,
          'contactCountryCode': countryCode,
        }),
      );
      clearReply();
      return null;
    } catch (e) {
      debugPrint('Share contact failed: $e');
      return AppText.l.couldNotShareContact;
    }
  }

  // documents are saved inside Realtime Database as Base64 (free plan,
  // no Firebase Storage). Limit: 3 MB.
  static const int maxDocBytes = 3 * 1024 * 1024;

  Future<String?> sendDocument(File file, String name) async {
    if (myUid.isEmpty) return AppText.l.pleaseLogInAgain;
    if (MessageSyncService.connection.value != ConnState.online) {
      return AppText.l.documentsOnlineOnly;
    }

    _uploading = true;
    _notify();

    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > maxDocBytes) {
        // TODO: move this text into the ARB files
        return 'File is too large (maximum 3 MB)';
      }

      final message = <String, dynamic>{
        ..._withReply(<String, dynamic>{
          'text': name,
          'type': 'file',
          'fileName': name,
          'imageBase64': base64Encode(bytes),
        }),
        'senderId': myUid,
        'timeMs': ServerValue.timestamp,
        'status': 0,
      };

      final after = message.remove('expireAfterMs');
      if (after is num && after > 0) {
        message['expireAtMs'] = MessageSyncService.nowMs() + after.toInt();
      }

      final newMessageRef = _messagesRef.push();
      await newMessageRef.set(message);
      unawaited(
        PushQueue.add(
          chatId: chatId,
          messageId: newMessageRef.key ?? '',
          data: {'type': 'file', 'fileName': name, 'text': name},
        ),
      );

      clearReply();
      return null;
    } catch (e, stackTrace) {
      debugPrint('Attachment save failed: $e');
      debugPrintStack(stackTrace: stackTrace);
      return AppText.l.couldNotSaveAttachment;
    } finally {
      _uploading = false;
      _notify();
    }
  }

  Future<int> forwardMessage(Message msg, List<String> otherUids) async {
    int done = 0;

    for (final uid in otherUids) {
      try {
        final data = <String, dynamic>{
          'text': msg.text,
          'type': msg.type,
          'forwarded': true,
        };
        if (msg.url.isNotEmpty) data['url'] = msg.url;
        if (msg.imageBase64.isNotEmpty) data['imageBase64'] = msg.imageBase64;
        if (msg.fileName.isNotEmpty) data['fileName'] = msg.fileName;
        if (msg.type == 'contact') {
          data['contactUid'] = msg.contactUid;
          data['contactName'] = msg.contactName;
          data['contactPhone'] = msg.contactPhone;
          data['contactCountryCode'] = msg.contactCountryCode;
        }

        if (msg.type == 'text' || msg.type == 'contact') {
          // small: saved on the phone first, works offline
          await MessageSyncService.enqueue(
            chatId: _chatIdWith(uid),
            data: data,
          );
        } else {
          // photos and documents are big: they need the internet right now
          data['senderId'] = myUid;
          data['timeMs'] = ServerValue.timestamp;
          data['status'] = 0;
          final forwardRef = FirebaseDatabase.instance
              .ref('chats/${_chatIdWith(uid)}/messages')
              .push();
          await forwardRef.set(data);
          unawaited(
            PushQueue.add(
              chatId: _chatIdWith(uid),
              messageId: forwardRef.key ?? '',
              data: data,
            ),
          );
        }
        done++;
      } catch (e) {
        debugPrint('Forward to $uid failed: $e');
      }
    }
    return done;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}