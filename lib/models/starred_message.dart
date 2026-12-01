import 'message.dart';

// One starred message, saved privately for one user.
// It keeps a small copy of the message (no image data) plus what is
// needed to show the chat name and open the chat later.
class StarredMessage {
  // how long a star is kept after its original message was deleted
  static const int holdDays = 30;

  final String ownerUid;
  final String chatId; // Firebase chat id (sorted uids, or the group id)
  final String messageId;

  // what ChatScreen needs to open this chat
  final String chatKey;
  final bool isGroup;
  final String chatName;
  final int chatColor; // Color as an int
  final String phone;
  final String countryCode;

  // the message itself
  final String senderId;
  final String senderName; // name to show when the sender is not me
  final String type; // text, image, file, contact
  final String text; // text, image caption, file name or contact name
  final int timeMs; // when the message was sent
  final int starredAtMs; // when I starred it

  // when the original message was found deleted (0 = it still exists)
  final int originalDeletedAtMs;

  const StarredMessage({
    required this.ownerUid,
    required this.chatId,
    required this.messageId,
    required this.chatKey,
    required this.isGroup,
    required this.chatName,
    required this.chatColor,
    required this.phone,
    required this.countryCode,
    required this.senderId,
    required this.senderName,
    required this.type,
    required this.text,
    required this.timeMs,
    required this.starredAtMs,
    this.originalDeletedAtMs = 0,
  });

  bool get isMe => senderId == ownerUid;

  bool get originalDeleted => originalDeletedAtMs > 0;

  // days left before this star is removed (1 to 30)
  int get daysLeft {
    const dayMs = 24 * 60 * 60 * 1000;
    final endMs = originalDeletedAtMs + holdDays * dayMs;
    final left = endMs - DateTime.now().millisecondsSinceEpoch;
    final days = (left / dayMs).ceil();
    return days < 1 ? 1 : (days > holdDays ? holdDays : days);
  }

  // the text that is saved for each kind of message
  static String previewOf(Message m) {
    String t;
    if (m.type == 'file') {
      t = m.fileName.isNotEmpty ? m.fileName : m.text;
    } else if (m.type == 'contact') {
      t = m.contactName;
    } else {
      t = m.text; // text, or an image caption
    }
    return t.length > 300 ? t.substring(0, 300) : t;
  }

  factory StarredMessage.fromMessage({
    required Message msg,
    required String ownerUid,
    required String chatId,
    required String chatKey,
    required bool isGroup,
    required String chatName,
    required int chatColor,
    required String phone,
    required String countryCode,
    required String senderName,
  }) {
    return StarredMessage(
      ownerUid: ownerUid,
      chatId: chatId,
      messageId: msg.id,
      chatKey: chatKey,
      isGroup: isGroup,
      chatName: chatName,
      chatColor: chatColor,
      phone: phone,
      countryCode: countryCode,
      senderId: msg.senderId,
      senderName: senderName,
      type: msg.type,
      text: previewOf(msg),
      timeMs: msg.time.millisecondsSinceEpoch,
      starredAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  // ---------- Firebase (chatId and messageId are in the path) ----------
  Map<String, Object?> toFirebase() => {
    'chatKey': chatKey,
    'isGroup': isGroup,
    'chatName': chatName,
    'chatColor': chatColor,
    'phone': phone,
    'countryCode': countryCode,
    'senderId': senderId,
    'senderName': senderName,
    'type': type,
    'text': text,
    'timeMs': timeMs,
    'starredAt': starredAtMs,
    'originalDeletedAt': originalDeletedAtMs,
  };

  factory StarredMessage.fromFirebase(
      String ownerUid,
      String chatId,
      String messageId,
      Map<dynamic, dynamic> d,
      ) {
    int num0(dynamic v) => v is num ? v.toInt() : 0;
    return StarredMessage(
      ownerUid: ownerUid,
      chatId: chatId,
      messageId: messageId,
      chatKey: (d['chatKey'] ?? '').toString(),
      isGroup: d['isGroup'] == true,
      chatName: (d['chatName'] ?? '').toString(),
      chatColor: num0(d['chatColor']),
      phone: (d['phone'] ?? '').toString(),
      countryCode: (d['countryCode'] ?? '+91').toString(),
      senderId: (d['senderId'] ?? '').toString(),
      senderName: (d['senderName'] ?? '').toString(),
      type: (d['type'] ?? 'text').toString(),
      text: (d['text'] ?? '').toString(),
      timeMs: num0(d['timeMs']),
      starredAtMs: num0(d['starredAt']),
      originalDeletedAtMs: num0(d['originalDeletedAt']),
    );
  }

  // ---------- SQLite ----------
  Map<String, Object?> toDb() => {
    'owner': ownerUid,
    'chat_id': chatId,
    'message_id': messageId,
    'chat_key': chatKey,
    'is_group': isGroup ? 1 : 0,
    'chat_name': chatName,
    'chat_color': chatColor,
    'phone': phone,
    'country_code': countryCode,
    'sender_id': senderId,
    'sender_name': senderName,
    'type': type,
    'text': text,
    'time_ms': timeMs,
    'starred_at': starredAtMs,
    'original_deleted_at': originalDeletedAtMs,
  };

  factory StarredMessage.fromDb(Map<String, Object?> r) {
    int i(Object? v) => v is int ? v : 0;
    String s(Object? v) => (v ?? '').toString();
    return StarredMessage(
      ownerUid: s(r['owner']),
      chatId: s(r['chat_id']),
      messageId: s(r['message_id']),
      chatKey: s(r['chat_key']),
      isGroup: i(r['is_group']) == 1,
      chatName: s(r['chat_name']),
      chatColor: i(r['chat_color']),
      phone: s(r['phone']),
      countryCode: s(r['country_code']),
      senderId: s(r['sender_id']),
      senderName: s(r['sender_name']),
      type: s(r['type']),
      text: s(r['text']),
      timeMs: i(r['time_ms']),
      starredAtMs: i(r['starred_at']),
      originalDeletedAtMs: i(r['original_deleted_at']),
    );
  }
}