import 'package:flutter/foundation.dart';
import 'dart:async';
import '../models/starred_message.dart';
import '../services/starred_service.dart';

class StarredProvider extends ChangeNotifier {
  StarredProvider({required this.myUid, this.chatId});

  final String myUid;
  final String? chatId;

  List<StarredMessage> _items = [];
  final Set<String> _keys = {};
  bool _loading = true;
  bool _started = false;
  bool _disposed = false;
  int _loadId = 0; // ignores an older load that finishes late

  List<StarredMessage> get items => _items;
  bool get loading => _loading;

  static String _key(String chatId, String messageId) => '$chatId|$messageId';

  // is this message starred? (used by the long-press menu)
  bool isStarred(String chatId, String messageId) =>
      _keys.contains(_key(chatId, messageId));

  // called once when the screen opens
  void start() {
    if (_started) return;
    _started = true;

    StarredService.startSync();
    StarredService.version.addListener(_reload);
    _reload();
    // remove the stars whose 30 days are over
    unawaited(StarredService.purgeExpired(myUid));
  }

  Future<void> _reload() async {
    if (_disposed) return;

    if (myUid.isEmpty) {
      _loading = false;
      notifyListeners();
      return;
    }

    final id = ++_loadId;
    final list = await StarredService.load(myUid, chatId: chatId);
    if (_disposed || id != _loadId) return;

    _items = list;
    _keys
      ..clear()
      ..addAll(list.map((s) => _key(s.chatId, s.messageId)));
    _loading = false;
    notifyListeners();
  }

  Future<void> star(StarredMessage s) => StarredService.star(s);

  Future<void> unstar(String chatId, String messageId) =>
      StarredService.unstar(myUid, chatId, messageId);

  // remove several stars (the delete icon in selection mode)
  Future<void> unstarMany(List<StarredMessage> list) async {
    for (final s in list) {
      await StarredService.unstar(myUid, s.chatId, s.messageId);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    StarredService.version.removeListener(_reload);
    super.dispose();
  }
}