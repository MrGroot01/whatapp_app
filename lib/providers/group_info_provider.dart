import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../core/app_text.dart';
import '../models/media_entry.dart';
import '../services/chat_media.dart';
import '../services/group_service.dart';

class DisappearOption {
  final String label;
  final int ms; // 0 = off

  const DisappearOption(this.label, this.ms);
}

List<DisappearOption> get disappearOptions {
  final l = AppText.l;
  return [
    DisappearOption(l.disappearOff, 0),
    DisappearOption(l.disappear5Min, 300000),
    DisappearOption(l.disappear1Day, 86400000),
    DisappearOption(l.disappear7Days, 604800000),
  ];
}

String disappearLabel(int ms) {
  for (final o in disappearOptions) {
    if (o.ms == ms) return o.label;
  }
  return AppText.l.disappearOff;
}

class GroupInfoProvider extends ChangeNotifier {
  GroupInfoProvider({required this.groupId}) {
    _start();
  }

  final String groupId;

  VoidCallback? onGroupGone;
  VoidCallback? onExited;

  final FirebaseDatabase _db = FirebaseDatabase.instance;

  StreamSubscription<DatabaseEvent>? _groupSub;
  StreamSubscription<DatabaseEvent>? _disappearSub;
  StreamSubscription<List<MediaEntry>>? _mediaSub;

  GroupItem? _group;
  final Map<String, MemberInfo> _infos = {};
  final Set<String> _resolving = {};
  int _disappearMs = 0; // 0 = off
  int _mediaCount = 0;
  bool _busy = false;
  bool _leaving = false;
  bool _disposed = false;

  String get me => FirebaseAuth.instance.currentUser?.uid ?? '';

  GroupItem? get group => _group;
  bool get busy => _busy;
  int get disappearMs => _disappearMs;
  int get mediaCount => _mediaCount;
  bool get isAdmin => _group?.admins.contains(me) ?? false;

  MemberInfo? infoOf(String uid) => _infos[uid];

  String nameOf(String uid) => uid == me
      ? AppText.l.you
      : (_infos[uid]?.name ?? AppText.l.member);

  List<String> get orderedMembers {
    final g = _group;
    if (g == null) return const [];

    final others = g.members.where((m) => m != me).toList()
      ..sort(
            (a, b) => nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase()),
      );
    return [if (g.members.contains(me)) me, ...others];
  }

  void _start() {
    // the group itself (name, members, admins)
    _groupSub = _db.ref('groups/$groupId').onValue.listen(
          (event) {
        final v = event.snapshot.value;
        if (v is! Map) {
          _closeIfNeeded();
          return;
        }

        final g = GroupItem.fromMap(groupId, Map<dynamic, dynamic>.from(v));
        _group = g;
        _safeNotify();
        _resolve(g.members);
      },
      onError: (Object e) {
        debugPrint('Group info listener error: $e');
        _closeIfNeeded();
      },
    );

    _disappearSub = _db
        .ref('chats/$groupId/settings/disappearAfterMs')
        .onValue
        .listen(
          (event) {
        final v = event.snapshot.value;
        _disappearMs = v is num ? v.toInt() : 0;
        _safeNotify();
      },
      onError: (Object e) => debugPrint('Disappear setting error: $e'),
    );

    _mediaSub = mediaStream(groupId).listen(
          (list) {
        _mediaCount = list.length;
        _safeNotify();
      },
      onError: (Object e) => debugPrint('Media count error: $e'),
    );
  }

  void _closeIfNeeded() {
    if (_leaving || _disposed) return;
    onGroupGone?.call();
  }

  Future<void> _resolve(Iterable<String> ids) async {
    final todo = ids
        .where(
          (id) =>
      id != me && !_infos.containsKey(id) && !_resolving.contains(id),
    )
        .toList();
    if (todo.isEmpty) return;

    _resolving.addAll(todo);
    final found = await GroupService.resolveMembers(todo);
    _resolving.removeAll(todo);

    if (_disposed) return;
    _infos.addAll(found);
    _safeNotify();
  }

  Future<String?> rename(String newName) {
    return _run(
          () => GroupService.renameGroup(groupId, newName),
      AppText.l.couldNotRenameGroup,
    );
  }

  Future<String?> addMembers(List<String> ids) {
    return _run(
          () => GroupService.addMembers(groupId, ids),
      AppText.l.couldNotAddMembers,
    );
  }

  Future<String?> removeMember(String uid) {
    return _run(
          () => GroupService.removeMember(groupId, uid),
      AppText.l.couldNotRemoveMember,
    );
  }

  Future<String?> exitGroup() async {
    final g = _group;
    if (g == null) return null;

    _leaving = true;
    _busy = true;
    _safeNotify();

    try {
      await GroupService.leaveGroup(g);
      onExited?.call();
      return null;
    } catch (e) {
      _leaving = false;
      debugPrint('Exit group failed: $e');
      return _errorText(e, AppText.l.couldNotExitGroup);
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<String?> setDisappear(int ms) async {
    try {
      final ref = _db.ref('chats/$groupId/settings/disappearAfterMs');
      if (ms == 0) {
        await ref.remove();
      } else {
        await ref.set(ms);
      }
      return null;
    } catch (e) {
      debugPrint('Disappear setting failed: $e');
      return AppText.l.couldNotChangeSetting;
    }
  }

  Future<String?> _run(
      Future<void> Function() action,
      String failMessage,
      ) async {
    if (_busy) return null;

    _busy = true;
    _safeNotify();

    try {
      await action();
      return null;
    } catch (e) {
      debugPrint('Group action failed: $e');
      return _errorText(e, failMessage);
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  String _errorText(Object e, String failMessage) {
    final text = e.toString().replaceFirst('Exception: ', '');
    return text == AppText.l.youAreOfflineTryAgain ? text : failMessage;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _groupSub?.cancel();
    _disappearSub?.cancel();
    _mediaSub?.cancel();
    super.dispose();
  }
}