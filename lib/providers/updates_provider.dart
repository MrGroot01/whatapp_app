import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/status_entry.dart';
import '../services/status_service.dart';

class UpdatesProvider extends ChangeNotifier {
  UpdatesProvider({required this._contacts}) {
    _start();
  }

  List<StatusContact> _contacts;

  final Map<String, StreamSubscription<List<StatusItem>>> _subs = {};
  final Map<String, List<StatusItem>> _items = {};

  StreamSubscription<List<StatusItem>>? _mineSub;
  List<StatusItem> _mine = [];
  Timer? _tick;
  bool _disposed = false;

  List<StatusItem> get mine => StatusService.active(_mine);

  List<StatusEntry> get recent =>
      _entries().where((e) => e.unseen > 0).toList();

  List<StatusEntry> get viewed =>
      _entries().where((e) => e.unseen == 0).toList();

  int firstUnseenIndex(List<StatusItem> items) {
    final index = items.indexWhere((i) => !i.seenBy(StatusService.myUid));
    return index < 0 ? 0 : index;
  }

  void _start() {
    final me = StatusService.myUid;
    if (me.isNotEmpty) {
      _mineSub = StatusService.watch(me).listen(
            (list) {
          _mine = list;
          _safeNotify();
        },
        onError: (Object e) => debugPrint('My status error: $e'),
      );
    }

    _syncSubscriptions();
    StatusService.cleanupMine();

    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_disposed) return;
      _safeNotify();
      StatusService.cleanupMine();
    });
  }

  void setContacts(List<StatusContact> contacts) {
    if (_sameContacts(_contacts, contacts)) return;

    _contacts = contacts;
    _syncSubscriptions();

    scheduleMicrotask(_safeNotify);
  }

  bool _sameContacts(List<StatusContact> a, List<StatusContact> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].name != b[i].name ||
          a[i].color != b[i].color) {
        return false;
      }
    }
    return true;
  }

  void _syncSubscriptions() {
    final ids = _contacts.map((c) => c.id).toSet();

    for (final id in _subs.keys.toList()) {
      if (!ids.contains(id)) {
        _subs.remove(id)?.cancel();
        _items.remove(id);
      }
    }

    for (final id in ids) {
      if (_subs.containsKey(id)) continue;
      _subs[id] = StatusService.watch(id).listen(
            (list) {
          _items[id] = list;
          _safeNotify();
        },
        onError: (Object e) => debugPrint('Status of $id: $e'),
      );
    }
  }

  List<StatusEntry> _entries() {
    final list = <StatusEntry>[];
    for (final c in _contacts) {
      final items = StatusService.active(_items[c.id] ?? const []);
      if (items.isEmpty) continue;
      list.add(StatusEntry(c, items));
    }
    list.sort((a, b) => b.latest.compareTo(a.latest));
    return list;
  }

  void refresh() => _safeNotify();

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    _mineSub?.cancel();
    for (final s in _subs.values) {
      s.cancel();
    }
    _subs.clear();
    super.dispose();
  }
}