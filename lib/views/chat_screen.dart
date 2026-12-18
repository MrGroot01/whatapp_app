import 'dart:convert';
import 'dart:io';
import 'create_task_screen.dart';
import 'call_screen.dart';
import 'contact_info_screen.dart';
import 'group_info_screen.dart';
import 'chat_media_screen.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../services/chat_export_service.dart';
import '../core/app_icons.dart';
import '../core/app_localization.dart';
import '../core/app_theme.dart';
import '../services/incoming_message_notifier.dart';
import 'widgets/connection_banner.dart';
import '../services/message_sync_service.dart';
import '../models/message.dart';
import '../models/starred_message.dart';
import '../providers/starred_provider.dart';
import '../services/starred_service.dart';
import '../providers/chat_search_provider.dart';
import '../providers/composer_provider.dart';
import '../providers/group_chat_provider.dart';
import '../providers/messages_provider.dart';
import '../providers/voice_input_provider.dart';
import 'document_preview_screen.dart';
import 'schedule_message_screen.dart';
import 'starred_messages_screen.dart';
import '../services/presence_service.dart';

export '../models/message.dart';

class _SavedContact {
  final String id;
  final String name;
  final String phone;
  final String countryCode;

  const _SavedContact({
    required this.id,
    required this.name,
    required this.phone,
    required this.countryCode,
  });
}

class _ExportOptions {
  final DateTime? from;
  final DateTime? to;
  final bool withMedia;

  const _ExportOptions({this.from, this.to, required this.withMedia});
}

class ChatScreen extends StatefulWidget {
  final String name;
  final Color color;
  final String chatKey;
  final String phone;
  final String countryCode;
  final bool isGroup;

  final String jumpToMessageId;

  const ChatScreen({
    super.key,
    required this.name,
    required this.color,
    required this.chatKey,
    this.phone = '',
    this.countryCode = '+91',
    this.isGroup = false,
    this.jumpToMessageId = '',
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const List<String> _quickReactions = [
    '👍',
    '❤️',
    '😂',
    '😮',
    '😢',
    '🙏',
  ];

  static const List<String> _emojis = [
    '😀', '😁', '😂', '🤣', '😊', '😍', '😘', '😎',
    '🤔', '😅', '😢', '😭', '😡', '🥳', '😴', '🤗',
    '👍', '👎', '👏', '🙏', '💪', '🙌', '👋', '🤝',
    '❤️', '💔', '🔥', '✨', '🎉', '🎂', '🌹', '⭐',
    '🍕', '🍔', '☕', '🍎', '⚽', '🏏', '🎵', '📚',
    '💻', '📱', '🚗', '🏠', '🌞', '🌙', '🌧️', '✅',
  ];

  final messageController = TextEditingController();
  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener =
  ItemPositionsListener.create();
  final searchController = TextEditingController();
  final searchFocus = FocusNode();
  final focusNode = FocusNode();
  final ImagePicker _picker = ImagePicker();
  bool showScrollDown = false;
  String _flashId = '';
  String _pendingJumpId = '';

  AppPalette get _p => context.palette;

  String get _myUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  late final String _chatId = _makeChatId();

  String _makeChatId() {
    if (widget.isGroup) return widget.chatKey;
    final parts = widget.chatKey.split('_');
    if (parts.length != 2) return widget.chatKey;
    parts.sort();
    return parts.join('_');
  }

  String get _otherUid {
    final parts = widget.chatKey.split('_');
    if (parts.length != 2) return '';
    return parts[0] == _myUid ? parts[1] : parts[0];
  }

  // the other person's online / last seen (1-to-1 chats only)
  late final Stream<Presence>? _presenceStream =
  widget.isGroup || _otherUid.isEmpty
      ? null
      : PresenceService.watch(_otherUid);

  late final ChatSearchProvider _search = ChatSearchProvider();
  late final GroupChatProvider _group = GroupChatProvider(
    groupId: widget.chatKey,
    myUid: _myUid,
  );
  late final VoiceInputProvider _voice = VoiceInputProvider();
  late final MessagesProvider _messages = MessagesProvider(
    chatId: _chatId,
    myUid: _myUid,
    isGroup: widget.isGroup,
  );
  late final ComposerProvider _composer = ComposerProvider(
    chatId: _chatId,
    myUid: _myUid,
    getDisappearMs: () => _messages.disappearMs,
  );

  late final StarredProvider _starred = StarredProvider(
    myUid: _myUid,
    chatId: _chatId,
  );

  String get _title => widget.isGroup && _group.groupName.isNotEmpty
      ? _group.groupName
      : widget.name;

  String _senderLabel(String senderId) {
    final l = context.l10n;
    if (senderId == _myUid) return l.you;
    if (!widget.isGroup) return widget.name;
    return _group.nameOf(senderId) ?? l.member;
  }

  bool get _hasDraftContent =>
      messageController.text.trim().isNotEmpty ||
          _composer.draftImageFile != null;

  String _disappearLabel(int ms) {
    final l = context.l10n;
    if (ms == 300000) return l.disappear5Min;
    if (ms == 86400000) return l.disappear1Day;
    if (ms == 604800000) return l.disappear7Days;
    return l.disappearOff;
  }

  @override
  void initState() {
    super.initState();
    IncomingMessageNotifier.activeChatId = _chatId;

    _voice.onText = _setComposerText;
    _voice.onMessage = snack;

    _messages.onSenderIds = (ids) => _group.resolveNames(ids);
    _messages.start();

    _starred.addListener(() {
      if (mounted) setState(() {});
    });
    _starred.start();
    _messages.addListener(_reconcileStars);

    if (widget.jumpToMessageId.isNotEmpty) {
      _pendingJumpId = widget.jumpToMessageId;
      _messages.addListener(_tryPendingJump);
      Future.delayed(const Duration(seconds: 6), () {
        if (mounted && _pendingJumpId.isNotEmpty) {
          _pendingJumpId = '';
          _messages.removeListener(_tryPendingJump);
          _messages.removeListener(_reconcileStars);
          snack(context.l10n.originalMessageNotFound);
        }
      });
    }

    if (widget.isGroup) {
      _group.onLeft = _leaveScreen;
      _group.start();
    }

    itemPositionsListener.itemPositions.addListener(_onPositionsChanged);

    focusNode.addListener(() {
      if (focusNode.hasFocus && _composer.showEmoji) {
        _composer.setShowEmoji(false);
      }
    });
  }

  @override
  void dispose() {
    itemPositionsListener.itemPositions.removeListener(_onPositionsChanged);
    _messages.removeListener(_tryPendingJump);
    messageController.dispose();
    searchController.dispose();
    searchFocus.dispose();
    focusNode.dispose();
    _search.dispose();
    _group.dispose();
    _voice.dispose();
    _messages.dispose();
    _composer.dispose();
    _starred.dispose();
    if (IncomingMessageNotifier.activeChatId == _chatId) {
      IncomingMessageNotifier.activeChatId = '';
    }
    super.dispose();
  }

  void _leaveScreen() {
    if (!mounted) return;
    snack(context.l10n.noLongerInGroup);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  void _setComposerText(String text) {
    messageController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _composer.setHasText(text.trim().isNotEmpty);
  }

  void startReply(Message msg) {
    _composer.startReply(msg);
    focusNode.requestFocus();
  }

  Future<void> sendMessage() async {
    await _voice.stop();

    final text = messageController.text.trim();
    if (text.isEmpty && _composer.draftImageFile == null) return;

    final error = await _composer.sendMessage(text);
    if (!mounted) return;
    if (error != null) {
      snack(error);
      return;
    }
    messageController.clear();
    scrollToBottom();
  }

  int _daysFromToday(DateTime when) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(when.year, when.month, when.day);
    return day.difference(today).inDays;
  }

  String _scheduleLabel(DateTime when) {
    final l = context.l10n;
    final diff = _daysFromToday(when);
    final time = formatTime(when);
    if (diff == 0) return l.scheduleToday(time);
    if (diff == 1) return l.scheduleTomorrow(time);
    return l.scheduleOn(dayLabel(when), time);
  }

  Future<void> showScheduleSheet() async {
    final l = context.l10n;
    final p = _p;
    final text = messageController.text.trim();

    if (text.isEmpty && _composer.draftImageFile == null) {
      snack(l.scheduleTypeFirst);
      return;
    }
    if (_myUid.isEmpty) {
      snack(l.pleaseLogInAgain);
      return;
    }
    closePanels();

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    var when = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 0);

    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: p.card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final valid = when.isAfter(
              DateTime.now().add(const Duration(minutes: 1)),
            );
            final dateText = _daysFromToday(when) == 1
                ? l.tomorrowDay(dayLabel(when))
                : dayLabel(when);

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.sheetHandle,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l.scheduleTitle,
                      style: GoogleFonts.poppins(
                        color: p.textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final now = DateTime.now();
                              final d = await showDatePicker(
                                context: context,
                                initialDate: when,
                                firstDate: DateTime(now.year, now.month, now.day),
                                lastDate: now.add(const Duration(days: 365)),
                              );
                              if (d != null) {
                                setSheetState(() {
                                  when = DateTime(
                                    d.year, d.month, d.day,
                                    when.hour, when.minute,
                                  );
                                });
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                dateText,
                                style: GoogleFonts.poppins(
                                  color: p.textDark,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () async {
                            final t = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay.fromDateTime(when),
                            );
                            if (t != null) {
                              setSheetState(() {
                                when = DateTime(
                                  when.year, when.month, when.day,
                                  t.hour, t.minute,
                                );
                              });
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 14,
                            ),
                            child: Text(
                              formatTime(when),
                              style: GoogleFonts.poppins(
                                color: p.accent,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: valid
                            ? () => Navigator.pop(sheetContext, when)
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.emerald,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: p.buttonDisabled,
                          disabledForegroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          valid
                              ? l.sendAt(_scheduleLabel(when))
                              : l.scheduleInvalid,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: TextButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: Text(
                          l.cancel,
                          style: GoogleFonts.poppins(
                            color: p.accent,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked == null || !mounted) return;

    final error = await _composer.scheduleMessage(text, picked);
    if (!mounted) return;
    if (error != null) {
      snack(error);
      return;
    }
    messageController.clear();
    snack(l.scheduledFor(_scheduleLabel(picked)));
  }

  Future<void> openScheduleComposer() async {
    final l = context.l10n;
    if (_myUid.isEmpty) {
      snack(l.pleaseLogInAgain);
      return;
    }
    closePanels();

    final result = await Navigator.push<ScheduleResult>(
      context,
      MaterialPageRoute(builder: (_) => const ScheduleMessageScreen()),
    );
    if (result == null || !mounted) return;

    final error = await _composer.scheduleCustom(
      text: result.text,
      imageFile: result.imageFile,
      imageName: result.imageName,
      docFile: result.docFile,
      docName: result.docName,
      when: result.when,
    );
    if (!mounted) return;
    if (error != null) {
      snack(error);
      return;
    }
    snack(l.scheduledFor(_scheduleLabel(result.when)));
  }

  void openCallScreen({required bool video}) {
    final l = context.l10n;
    closePanels();

    if (widget.isGroup) {
      snack(l.callsNotInGroups);
      return;
    }

    if (!video) {
      dialNumber();
      return;
    }

    final otherUid = _otherUid;

    if (_myUid.isEmpty || otherUid.isEmpty) {
      snack(l.couldNotIdentifyContact);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          name: widget.name,
          color: widget.color,
          phone: widget.phone,
          countryCode: widget.countryCode,
          video: true,
          myUid: _myUid,
          otherUid: otherUid,
        ),
      ),
    );
  }

  Future<void> dialNumber() async {
    final l = context.l10n;

    var number = widget.phone.replaceAll(RegExp(r'[\s\-()]'), '');

    if (number.isEmpty) {
      snack(l.noPhoneSaved(widget.name));
      return;
    }

    if (!number.startsWith('+')) {
      number =
      '${widget.countryCode}${number.replaceFirst(RegExp(r'^0+'), '')}';
    }

    try {
      final opened = await launchUrl(Uri(scheme: 'tel', path: number));
      if (!opened) snack(l.couldNotOpenDialer);
    } catch (e) {
      debugPrint('Dialer failed: $e');
      snack(l.couldNotOpenDialer);
    }
  }

  Future<void> pickFromCamera() async {
    final l = context.l10n;
    try {
      final x = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 35,
        maxWidth: 700,
        maxHeight: 700,
      );
      if (x == null || !mounted) return;
      _composer.setDraftImage(File(x.path), x.name);
    } catch (e) {
      snack(l.couldNotOpenCamera);
    }
  }

  Future<void> pickFromGallery() async {
    final l = context.l10n;
    try {
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 35,
        maxWidth: 700,
        maxHeight: 700,
      );
      if (x == null || !mounted) return;
      _composer.setDraftImage(File(x.path), x.name);
    } catch (e) {
      snack(l.couldNotOpenGallery);
    }
  }

  Future<void> pickDocument() async {
    final l = context.l10n;
    final docs = <PickedDoc>[];
    try {
      final res = await FilePicker.platform.pickFiles(allowMultiple: true);
      if (res == null || res.files.isEmpty) return;
      for (final f in res.files) {
        final path = f.path;
        if (path == null) continue;
        docs.add(
          PickedDoc(name: f.name, path: path, size: await File(path).length()),
        );
      }
    } catch (e) {
      snack(l.couldNotPickDocument);
      return;
    }
    if (docs.isEmpty || !mounted) return;

    final result = await Navigator.push<DocumentPreviewResult>(
      context,
      MaterialPageRoute(
        builder: (_) => DocumentPreviewScreen(
          files: docs,
          maxBytes: ComposerProvider.maxDocBytes,
        ),
      ),
    );
    if (result == null || !mounted) return;

    for (final d in result.files) {
      final error = await _composer.sendDocument(d.file, d.name);
      if (!mounted) return;
      if (error != null) {
        snack(error);
        return;
      }
    }

    final caption = result.caption.trim();
    if (caption.isNotEmpty) {
      final error = await _composer.sendMessage(caption);
      if (!mounted) return;
      if (error != null) {
        snack(error);
        return;
      }
    }

    scrollToBottom();
  }

  Future<void> openUrl(String url) async {
    if (url.isEmpty) return;
    final l = context.l10n;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      snack(l.couldNotOpenFile);
    }
  }

  Future<void> openFileMessage(Message msg) async {
    final l = context.l10n;
    if (msg.imageBase64.isEmpty) {
      await openUrl(msg.url);
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final rawName = msg.fileName.isNotEmpty ? msg.fileName : msg.text;
      final safeName = rawName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final file = File('${dir.path}/${msg.id}_$safeName');
      if (!await file.exists()) {
        await file.writeAsBytes(base64Decode(msg.imageBase64));
      }
      final result = await OpenFilex.open(file.path);
      debugPrint('Open file result: ${result.type} ${result.message}');
      if (result.type != ResultType.done) {
        snack('${l.couldNotOpenFile} (${result.type.name})');
      }
    } catch (e) {
      debugPrint('Open file failed: $e');
      snack(l.couldNotOpenFile);
    }
  }

  Color _colorFor(String key) {
    const colors = [
      Color(0xFFE91E63),
      Color(0xFF3F51B5),
      Color(0xFF009688),
      Color(0xFFFF9800),
      Color(0xFF9C27B0),
      Color(0xFF795548),
      Color(0xFF607D8B),
      Color(0xFFF44336),
      Color(0xFF4CAF50),
      Color(0xFF2196F3),
    ];
    return colors[key.hashCode.abs() % colors.length];
  }

  Future<List<_SavedContact>> _loadSavedContacts() async {
    final list = <_SavedContact>[];
    if (_myUid.isEmpty) return list;

    try {
      final snap = await FirebaseDatabase.instance
          .ref('users/$_myUid/contacts')
          .get();
      final value = snap.value;
      if (value is Map) {
        value.forEach((key, data) {
          if (data is Map) {
            list.add(
              _SavedContact(
                id: key.toString(),
                name: (data['name'] ?? 'Contact').toString(),
                phone: (data['phone'] ?? '').toString(),
                countryCode: (data['countryCode'] ?? '+91').toString(),
              ),
            );
          }
        });
      }
    } catch (e) {
      debugPrint('Could not load contacts: $e');
    }

    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<List<_SavedContact>?> _pickContacts({
    required String title,
    required bool multi,
  }) async {
    closePanels();

    final all = await _loadSavedContacts();
    if (!mounted) return null;

    final l = context.l10n;
    final p = _p;

    if (all.isEmpty) {
      snack(l.noSavedContacts);
      return null;
    }

    final selected = <String>{};
    String query = '';

    return showModalBottomSheet<List<_SavedContact>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final q = query.trim().toLowerCase();
            final shown = all.where((c) {
              if (q.isEmpty) return true;
              return c.name.toLowerCase().contains(q) ||
                  '${c.countryCode}${c.phone}'.contains(q);
            }).toList();

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.6,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 8, 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: GoogleFonts.poppins(
                                color: p.textDark,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(AppIcons.close),
                            onPressed: () => Navigator.pop(sheetContext),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        cursorColor: p.accent,
                        onChanged: (v) => setSheetState(() => query = v),
                        style: GoogleFonts.poppins(
                          color: p.textDark,
                          fontSize: 16,
                        ),
                        decoration: InputDecoration(
                          hintText: l.searchNameOrNumber,
                          hintStyle: GoogleFonts.poppins(
                            color: p.textSoft,
                            fontSize: 15,
                          ),
                          prefixIcon: Icon(
                            AppIcons.search,
                            color: p.textSoft,
                          ),
                          filled: true,
                          fillColor: p.searchFill,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(30),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: shown.isEmpty
                          ? Center(
                        child: Text(
                          l.noContactFound,
                          style: GoogleFonts.poppins(
                            color: p.textSoft,
                            fontSize: 16,
                          ),
                        ),
                      )
                          : ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final c = shown[index];

                          final avatar = CircleAvatar(
                            backgroundColor: _colorFor(c.id),
                            child: Text(
                              c.name.isNotEmpty
                                  ? c.name[0].toUpperCase()
                                  : '?',
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          );

                          final nameText = Text(
                            c.name,
                            style: GoogleFonts.poppins(
                              color: p.textDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          );

                          final phoneText = Text(
                            '${c.countryCode} ${c.phone}',
                            style: GoogleFonts.poppins(
                              color: p.textSoft,
                              fontSize: 13,
                            ),
                          );

                          if (!multi) {
                            return ListTile(
                              leading: avatar,
                              title: nameText,
                              subtitle: phoneText,
                              onTap: () =>
                                  Navigator.pop(sheetContext, [c]),
                            );
                          }

                          return CheckboxListTile(
                            secondary: avatar,
                            title: nameText,
                            subtitle: phoneText,
                            activeColor: AppColors.emerald,
                            value: selected.contains(c.id),
                            onChanged: (checked) {
                              setSheetState(() {
                                if (checked == true) {
                                  selected.add(c.id);
                                } else {
                                  selected.remove(c.id);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                    if (multi)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: selected.isEmpty
                                ? null
                                : () => Navigator.pop(
                              sheetContext,
                              all
                                  .where((c) => selected.contains(c.id))
                                  .toList(),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.emerald,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              selected.isEmpty
                                  ? l.selectContacts
                                  : l.sendToCount(selected.length),
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> shareContact() async {
    final picked = await _pickContacts(
      title: context.l10n.shareContactTitle,
      multi: false,
    );
    if (picked == null || picked.isEmpty) return;

    final c = picked.first;
    final error = await _composer.sendSharedContact(
      uid: c.id,
      name: c.name,
      phone: c.phone,
      countryCode: c.countryCode,
    );
    if (!mounted) return;
    if (error != null) {
      snack(error);
      return;
    }
    scrollToBottom();
  }

  Future<void> showContactCard(Message msg) async {
    final uid = msg.contactUid;
    final canUse = uid.isNotEmpty && uid != _myUid;

    bool alreadySaved = false;
    if (canUse) {
      try {
        final snap = await FirebaseDatabase.instance
            .ref('users/$_myUid/contacts/$uid')
            .get();
        alreadySaved = snap.exists;
      } catch (e) {
        debugPrint('Contact check failed: $e');
      }
    }
    if (!mounted) return;

    final l = context.l10n;
    final p = _p;

    showModalBottomSheet(
      context: context,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: _colorFor(uid.isEmpty ? msg.contactName : uid),
                child: Text(
                  msg.contactName.isNotEmpty
                      ? msg.contactName[0].toUpperCase()
                      : '?',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                msg.contactName,
                style: GoogleFonts.poppins(
                  color: p.textDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${msg.contactCountryCode} ${msg.contactPhone}',
                style: GoogleFonts.poppins(
                  color: p.textSoft,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 20),
              if (canUse)
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      openChatWith(msg);
                    },
                    icon: const Icon(AppIcons.chatMessage),
                    label: Text(
                      l.cardMessage,
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.emerald,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              if (canUse && !alreadySaved) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      saveSharedContact(msg);
                    },
                    icon: const Icon(AppIcons.addContact),
                    label: Text(
                      l.saveContact,
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.accent,
                      side: BorderSide(color: p.accent),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
              if (canUse && alreadySaved)
                Text(
                  l.alreadyInContacts,
                  style: GoogleFonts.poppins(
                    color: p.textSoft,
                    fontSize: 14,
                  ),
                ),
              if (!canUse)
                Text(
                  uid == _myUid ? l.ownNumber : '',
                  style: GoogleFonts.poppins(
                    color: p.textSoft,
                    fontSize: 14,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void openChatWith(Message msg) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          name: msg.contactName,
          color: _colorFor(msg.contactUid),
          chatKey: '${_myUid}_${msg.contactUid}',
          phone: msg.contactPhone,
          countryCode: msg.contactCountryCode,
        ),
      ),
    );
  }

  Future<void> saveSharedContact(Message msg) async {
    final l = context.l10n;
    final uid = msg.contactUid;
    if (uid.isEmpty || uid == _myUid) return;

    try {
      await FirebaseDatabase.instance.ref('users/$_myUid/contacts/$uid').set({
        'uid': uid,
        'name': msg.contactName,
        'phone': msg.contactPhone,
        'countryCode': msg.contactCountryCode,
        'addedAt': ServerValue.timestamp,
        'lastMessage': 'Tap to start chatting',
        'time': '',
      });
      snack(l.contactSavedShort);
    } catch (e) {
      debugPrint('Save contact failed: $e');
      snack(l.couldNotSaveContact);
    }
  }

  Future<void> reactTo(Message msg, String emoji) async {
    final error = await _messages.reactTo(msg, emoji);
    if (error != null) snack(error);
  }

  void pickAnyEmoji(Message msg) {
    showModalBottomSheet(
      context: context,
      backgroundColor: _p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SizedBox(
        height: 300,
        child: GridView.count(
          crossAxisCount: 8,
          padding: const EdgeInsets.all(12),
          children: _emojis
              .map(
                (e) => InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                Navigator.pop(sheetContext);
                reactTo(msg, e);
              },
              child: Center(
                child: Text(e, style: const TextStyle(fontSize: 26)),
              ),
            ),
          )
              .toList(),
        ),
      ),
    );
  }

  Future<void> forwardMessage(Message msg) async {
    final l = context.l10n;

    if (msg.status < 0) {
      snack(l.waitUntilSent);
      return;
    }

    final picked = await _pickContacts(
      title: l.forwardToTitle,
      multi: true,
    );
    if (picked == null || picked.isEmpty) return;
    if (_myUid.isEmpty) {
      snack(l.pleaseLogInAgain);
      return;
    }

    final done = await _composer.forwardMessage(
      msg,
      picked.map((c) => c.id).toList(),
    );

    snack(
      done == picked.length
          ? l.messageForwarded
          : l.forwardedToCount(done, picked.length),
    );
  }
  void createTaskFromMessage(Message msg) {
    final text = msg.type == 'text' ? msg.text : ComposerProvider.previewOf(msg);
    final firstLine = text.split('\n').first.trim();
    final title =
    firstLine.length > 80 ? '${firstLine.substring(0, 80)}...' : firstLine;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateTaskScreen(
          initialTitle: title,
          sourceText: text,
          fromName: msg.isMe ? context.l10n.you : widget.name,
          sourceTime: msg.time,
          chatId: _chatId,
          messageId: msg.id,
          // the chat contact can get this task
          assigneeUid: _otherUid,
          assigneeName: widget.name,
          // my own message -> start with the contact selected
          assignByDefault: msg.isMe,
        ),
      ),
    );
  }

  Future<void> toggleListening() async {
    closePanels();
    await _voice.start(messageController.text);
  }

  void showVoiceLanguageSheet() {
    closePanels();
    final l = context.l10n;
    final p = _p;
    final current = _voice.localeId;

    showModalBottomSheet(
      context: context,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(
                l.voiceLanguageTitle,
                style: GoogleFonts.poppins(
                  color: p.textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                l.voiceLanguageHelp,
                style: GoogleFonts.poppins(
                  color: p.textSoft,
                  fontSize: 13,
                ),
              ),
            ),
            for (final lang in VoiceInputProvider.languages)
              ListTile(
                title: Text(
                  lang.name,
                  style: GoogleFonts.poppins(
                    color: p.textDark,
                    fontSize: 16,
                  ),
                ),
                subtitle: Text(
                  lang.nativeName,
                  style: GoogleFonts.poppins(
                    color: p.textSoft,
                    fontSize: 13,
                  ),
                ),
                trailing: current == lang.id
                    ? Icon(AppIcons.selected, color: p.accent)
                    : Icon(
                  AppIcons.notSelected,
                  color: p.textSoft,
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _voice.changeLanguage(lang.id, messageController.text);
                  snack(l.voiceLanguageChosen(lang.name));
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget buildListeningBar() {
    final l = context.l10n;
    final p = _p;

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(AppIcons.mic, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l.listeningIn(_voice.language.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: p.textDark,
                fontSize: 15,
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: showVoiceLanguageSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: p.softGreen,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    AppIcons.language,
                    size: 16,
                    color: p.accent,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _voice.language.short,
                    style: GoogleFonts.poppins(
                      color: p.accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: _voice.cancel,
            child: Text(
              l.cancel,
              style: GoogleFonts.poppins(
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (itemScrollController.isAttached) {
        itemScrollController.scrollTo(
          index: 0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onPositionsChanged() {
    final positions = itemPositionsListener.itemPositions.value;
    if (positions.isEmpty || !mounted) return;
    final atBottom = positions.any((p) => p.index == 0);
    if (showScrollDown == atBottom) {
      setState(() => showScrollDown = !atBottom);
    }
  }

  void startSearch() {
    searchController.clear();
    _search.start();
    _composer.setShowEmoji(false);
    _composer.clearReply();
  }

  void stopSearch() {
    searchController.clear();
    FocusScope.of(context).unfocus();
    _search.stop();
  }

  void onSearchChanged(String value) {
    _search.setQuery(value);
    WidgetsBinding.instance.addPostFrameCallback(
          (_) => _jumpToCurrentMatch(animate: false),
    );
  }

  void goToMatch(int delta) {
    final items = _messages.buildItems().reversed.toList();
    if (_search.move(delta, items)) _jumpToCurrentMatch(animate: true);
  }

  void _jumpToCurrentMatch({required bool animate}) {
    if (!mounted || !itemScrollController.isAttached) return;
    final items = _messages.buildItems().reversed.toList();
    final index = _search.currentIndex(items);
    if (index == null) return;

    if (animate) {
      itemScrollController.scrollTo(
        index: index,
        alignment: 0.5,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      itemScrollController.jumpTo(index: index, alignment: 0.5);
    }
  }

  Widget _highlightedText(String text, String messageId, {double fontSize = 17}) {
    final style = GoogleFonts.poppins(
      color: _p.textDark,
      fontSize: fontSize,
      height: 1.3,
    );

    final q = _search.searching ? _search.query.trim() : '';
    if (q.isEmpty) return Text(text, style: style);

    final lower = text.toLowerCase();
    final needle = q.toLowerCase();
    if (lower.length != text.length) return Text(text, style: style);

    final color = messageId == _search.currentMatchId
        ? AppColors.highlightCurrent
        : AppColors.highlight;

    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final i = lower.indexOf(needle, start);
      if (i < 0) {
        spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (i > start) spans.add(TextSpan(text: text.substring(start, i)));
      spans.add(
        TextSpan(
          text: text.substring(i, i + needle.length),
          style: TextStyle(
            backgroundColor: color,
            color: AppColors.textDark,
          ),
        ),
      );
      start = i + needle.length;
    }

    return Text.rich(TextSpan(style: style, children: spans));
  }


  void _reconcileStars() {
    if (!_messages.hasServerData || _myUid.isEmpty) return;

    StarredService.reconcileChat(
      owner: _myUid,
      chatId: _chatId,
      existingIds: _messages.messages.map((m) => m.id).toSet(),
    );
  }

  Future<void> openStarred() async {
    closePanels();

    final messageId = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => StarredMessagesScreen(
          chatId: _chatId,
          chatTitle: _title,
          onOpen: (ctx, s) => Navigator.pop(ctx, s.messageId),
        ),
      ),
    );

    if (messageId != null && mounted) jumpToMessage(messageId);
  }

  bool jumpToMessage(String messageId, {bool silent = false}) {
    final items = _messages.buildItems().reversed.toList();
    final index = items.indexWhere((i) => i is Message && i.id == messageId);

    if (index < 0) {
      if (!silent) snack(context.l10n.originalMessageNotFound);
      return false;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !itemScrollController.isAttached) return;

      itemScrollController.scrollTo(
        index: index,
        alignment: 0.5,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );

      setState(() => _flashId = messageId);
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted && _flashId == messageId) {
          setState(() => _flashId = '');
        }
      });
    });
    return true;
  }

  void _tryPendingJump() {
    if (_pendingJumpId.isEmpty || _messages.loading) return;

    if (jumpToMessage(_pendingJumpId, silent: true)) {
      _pendingJumpId = '';
      _messages.removeListener(_tryPendingJump);
    }
  }

  void closePanels() {
    FocusScope.of(context).unfocus();
    if (_composer.showEmoji) _composer.setShowEmoji(false);
  }

  void toggleEmoji() {
    if (_composer.showEmoji) {
      _composer.setShowEmoji(false);
      focusNode.requestFocus();
    } else {
      focusNode.unfocus();
      _composer.setShowEmoji(true);
    }
  }

  void insertEmoji(String emoji) {
    final text = messageController.text;
    final sel = messageController.selection;
    final start = sel.start < 0 ? text.length : sel.start;
    final end = sel.end < 0 ? text.length : sel.end;
    final newText = text.replaceRange(start, end, emoji);

    messageController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    _composer.setHasText(newText.trim().isNotEmpty);
  }

  void snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: GoogleFonts.poppins(fontSize: 15, color: Colors.white),
          ),
          backgroundColor: AppColors.textDark,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> toggleStar(Message msg) async {
    final l = context.l10n;

    if (msg.status < 0) {
      snack(l.waitUntilSent);
      return;
    }
    if (_myUid.isEmpty) {
      snack(l.pleaseLogInAgain);
      return;
    }

    if (_starred.isStarred(_chatId, msg.id)) {
      await _starred.unstar(_chatId, msg.id);
      snack(l.messageUnstarred);
      return;
    }

    final senderName = msg.isMe
        ? ''
        : (widget.isGroup
        ? (_group.nameOf(msg.senderId) ?? '')
        : widget.name);

    await _starred.star(
      StarredMessage.fromMessage(
        msg: msg,
        ownerUid: _myUid,
        chatId: _chatId,
        chatKey: widget.chatKey,
        isGroup: widget.isGroup,
        chatName: _title,
        chatColor: widget.color.toARGB32(),
        phone: widget.phone,
        countryCode: widget.countryCode,
        senderName: senderName,
      ),
    );
    snack(l.messageStarred);
  }

  Future<void> deleteMessage(Message msg) async {
    final l = context.l10n;
    final error = await _messages.deleteMessage(msg);
    snack(error ?? l.messageDeleted);
  }

  Future<void> clearChat() async {
    final l = context.l10n;
    final p = _p;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l.clearChatTitle,
          style: GoogleFonts.poppins(
            color: p.textDark,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          widget.isGroup
              ? l.clearGroupBody(_title)
              : l.clearChatBody(widget.name),
          style: GoogleFonts.poppins(color: p.textSoft, fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              l.cancel,
              style: GoogleFonts.poppins(
                color: p.textSoft,
                fontSize: 16,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l.clear,
              style: GoogleFonts.poppins(
                color: AppColors.error,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (ok == true) {
      final error = await _messages.clearChat();
      if (error != null) snack(error);
    }
  }

  Future<_ExportOptions?> _askExportOptions() {
    final p = _p;
    final l = context.l10n;
    final fmt = DateFormat('d MMM y');
    bool allMessages = true;
    bool withMedia = false;
    DateTime? from;
    DateTime? to;

    return showDialog<_ExportOptions>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Widget choice(bool selected, String label, VoidCallback onTap) {
            return InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: selected ? AppColors.emerald : p.textSoft,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        style: GoogleFonts.poppins(
                          color: p.textDark,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          Future<void> pickDate(bool isFrom) async {
            final now = DateTime.now();
            final d = await showDatePicker(
              context: context,
              initialDate: (isFrom ? from : to) ?? now,
              firstDate: DateTime(2020),
              lastDate: now,
            );
            if (d == null) return;
            setDialogState(() {
              if (isFrom) {
                from = d;
              } else {
                to = d;
              }
            });
          }

          Widget dateButton(String label, DateTime? value, bool isFrom) {
            return Expanded(
              child: OutlinedButton(
                onPressed: () => pickDate(isFrom),
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.textDark,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(
                  value == null ? label : fmt.format(value),
                  style: GoogleFonts.poppins(fontSize: 13),
                ),
              ),
            );
          }

          final canExport = allMessages ||
              (from != null && to != null && !from!.isAfter(to!));

          return AlertDialog(
            backgroundColor: p.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              l.exportChat,
              style: GoogleFonts.poppins(color: p.textDark, fontSize: 22),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.exportDateRange,
                    style: GoogleFonts.poppins(
                      color: p.textSoft,
                      fontSize: 14,
                    ),
                  ),
                  choice(allMessages, l.exportAllMessages,
                          () => setDialogState(() => allMessages = true)),
                  choice(!allMessages, l.exportCustomRange,
                          () => setDialogState(() => allMessages = false)),
                  if (!allMessages)
                    Row(
                      children: [
                        dateButton(l.exportFrom, from, true),
                        const SizedBox(width: 8),
                        dateButton(l.exportTo, to, false),
                      ],
                    ),
                  const Divider(height: 28),
                  Text(
                    l.exportMedia,
                    style: GoogleFonts.poppins(
                      color: p.textSoft,
                      fontSize: 14,
                    ),
                  ),
                  choice(!withMedia, l.exportWithoutMedia,
                          () => setDialogState(() => withMedia = false)),
                  choice(withMedia, l.exportIncludeMedia,
                          () => setDialogState(() => withMedia = true)),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(
                  l.cancel,
                  style: GoogleFonts.poppins(
                    color: p.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: canExport
                    ? () => Navigator.pop(
                  dialogContext,
                  _ExportOptions(
                    from: allMessages ? null : from,
                    to: allMessages
                        ? null
                        : DateTime(
                        to!.year, to!.month, to!.day, 23, 59, 59),
                    withMedia: withMedia,
                  ),
                )
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.emerald,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: Text(
                  l.exportButton,
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Message> _messagesForExport(_ExportOptions options) {
    final list = _messages.messages.where((m) {
      if (options.from != null) {
        final start = DateTime(
          options.from!.year,
          options.from!.month,
          options.from!.day,
        );
        if (m.time.isBefore(start)) return false;
      }
      if (options.to != null && m.time.isAfter(options.to!)) return false;
      return true;
    }).toList();

    list.sort((a, b) => a.time.compareTo(b.time));
    return list;
  }

  Future<void> exportChat() async {
    final l = context.l10n;
    closePanels();
    final options = await _askExportOptions();
    if (options == null || !mounted) return;

    final list = _messagesForExport(options);
    if (list.isEmpty) {
      snack(l.exportNoMessages);
      return;
    }

    final fmt = DateFormat('d MMM y');
    final rangeLabel = options.from == null
        ? l.exportAllMessages
        : '${fmt.format(options.from!)} to ${fmt.format(options.to!)}';

    snack(l.exportCreating);
    try {
      final file = await ChatExportService.buildTextPdf(
        title: 'Chat with $_title',
        rangeLabel: rangeLabel,
        messages: list,
        senderOf: (m) => _senderLabel(m.senderId),
        withMedia: options.withMedia,
      );
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'Chat with $_title'),
      );
    } catch (e) {
      debugPrint('Export failed: $e');
      snack(l.exportFailed);
    }
  }



  void showMessageOptions(Message msg) {
    closePanels();
    final l = context.l10n;
    final p = _p;
    final mine = msg.reactions[_myUid];

    showModalBottomSheet(
      context: context,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),

            // EMOJI REACTIONS
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final e in _quickReactions)
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(sheetContext);
                        reactTo(msg, e);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color:
                          mine == e ? p.bubbleMine : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 28)),
                      ),
                    ),
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(sheetContext);
                      pickAnyEmoji(msg);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: p.wallpaper,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        AppIcons.addEmoji,
                        color: p.textSoft,
                        size: 28,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 24),

            ListTile(
              leading: Icon(AppIcons.reply, color: p.accent),
              title: Text(
                l.reply,
                style: GoogleFonts.poppins(
                  color: p.textDark,
                  fontSize: 17,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                startReply(msg);
              },
            ),
            ListTile(
              leading: Icon(AppIcons.forward, color: p.accent),
              title: Text(
                l.forward,
                style: GoogleFonts.poppins(
                  color: p.textDark,
                  fontSize: 17,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                forwardMessage(msg);
              },
            ),

            if (msg.status == -2)
              ListTile(
                leading: Icon(AppIcons.retry, color: p.accent),
                title: Text(
                  l.tryAgain,
                  style: GoogleFonts.poppins(
                    color: p.textDark,
                    fontSize: 17,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  MessageSyncService.retry(msg.id);
                },
              ),

            if (msg.type == 'text')
              ListTile(
                leading: Icon(
                  AppIcons.copy,
                  color: p.accent,
                ),
                title: Text(
                  l.copy,
                  style: GoogleFonts.poppins(
                    color: p.textDark,
                    fontSize: 17,
                  ),
                ),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: msg.text));
                  Navigator.pop(sheetContext);
                  snack(l.copied);
                },
              ),
            ListTile(
              leading: Icon(
                _starred.isStarred(_chatId, msg.id)
                    ? AppIcons.unstarMessage
                    : AppIcons.starMessage,
                color: p.accent,
              ),
              title: Text(
                _starred.isStarred(_chatId, msg.id)
                    ? l.unstarMessage
                    : l.starMessage,
                style: GoogleFonts.poppins(
                  color: p.textDark,
                  fontSize: 17,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                toggleStar(msg);
              },
            ),

            if (msg.isMe)
              ListTile(
                leading:
                const Icon(AppIcons.deleteMessage, color: AppColors.error),
                title: Text(
                  l.delete,
                  style: GoogleFonts.poppins(
                    color: AppColors.error,
                    fontSize: 17,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  deleteMessage(msg);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void showAttachMenu() {
    closePanels();
    final l = context.l10n;
    final p = _p;

    Widget item(
        BuildContext sheetContext,
        IconData icon,
        String label,
        Color color,
        VoidCallback action,
        ) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.pop(sheetContext);
          action();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: color,
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: p.textSoft,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: Colors.black26,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 72),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.shadow,
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.3,
                  children: [
                    item(
                      sheetContext,
                      AppIcons.attachDocument,
                      l.attachDocument,
                      AppColors.attachDocument,
                      pickDocument,
                    ),
                    item(
                      sheetContext,
                      AppIcons.camera,
                      l.attachCamera,
                      AppColors.attachCamera,
                      pickFromCamera,
                    ),
                    item(
                      sheetContext,
                      AppIcons.attachGallery,
                      l.attachGallery,
                      AppColors.attachGallery,
                      pickFromGallery,
                    ),
                    item(
                      sheetContext,
                      AppIcons.attachContact,
                      l.attachContact,
                      AppColors.attachContact,
                      shareContact,
                    ),
                    item(
                      sheetContext,
                      AppIcons.attachLocation,
                      l.attachLocation,
                      AppColors.attachLocation,
                          () => snack(l.locationComingSoon),
                    ),
                    item(
                      sheetContext,
                      Icons.schedule_send,
                      l.attachSchedule,
                      const Color(0xFFFF9800),
                      openScheduleComposer,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String formatTime(DateTime t) {
    final locale = Localizations.localeOf(context);
    if (locale.languageCode != 'en') {
      try {
        return DateFormat.jm(locale.toString()).format(t);
      } catch (_) {
      }
    }
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final minute = t.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${t.hour >= 12 ? 'pm' : 'am'}';
  }

  String dayLabel(DateTime day) {
    final l = context.l10n;
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final that = DateTime.utc(day.year, day.month, day.day);
    final diff = today.difference(that).inDays;

    if (diff == 0) return l.today;
    if (diff == 1) return l.yesterday;

    try {
      return DateFormat(
        'd MMM y',
        Localizations.localeOf(context).toString(),
      ).format(day);
    } catch (_) {
      return '${day.day}/${day.month}/${day.year}';
    }
  }

  Widget buildDateChip(DateTime day) {
    final p = _p;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          dayLabel(day),
          style: GoogleFonts.poppins(color: p.textSoft, fontSize: 13),
        ),
      ),
    );
  }

  Widget buildTick(int status) {
    if (status == -1) {
      return const Icon(AppIcons.pending, size: 16, color: AppColors.tickGrey);
    }

    if (status == -2) {
      return const Icon(AppIcons.error, size: 17, color: AppColors.error);
    }

    if (status == 0) {
      return const Icon(AppIcons.tickSent, size: 17, color: AppColors.tickGrey);
    }

    if (status == 1) {
      return const Icon(
        AppIcons.tickDelivered,
        size: 17,
        color: AppColors.tickGrey,
      );
    }

    return const Icon(
      AppIcons.tickDelivered,
      size: 17,
      color: AppColors.tickRead,
    );
  }

  Widget buildReplyQuote(Message msg) {
    final p = _p;
    final fromMe = msg.replySenderId == _myUid;
    final barColor = fromMe ? p.accent : AppColors.quoteOther;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          color: p.quoteBackground,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: barColor),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _senderLabel(msg.replySenderId),
                          style: GoogleFonts.poppins(
                            color: barColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          msg.replyText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: p.textSoft,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget buildReactions(Message msg) {
    final p = _p;
    final emojis = msg.reactions.values.toSet().take(3).join(' ');
    final total = msg.reactions.length;

    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emojis, style: const TextStyle(fontSize: 15)),
          if (total > 1)
            Text(
              ' $total',
              style: GoogleFonts.poppins(
                color: p.textSoft,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }

  Widget buildContent(Message msg) {
    final p = _p;

    if (msg.type == 'contact') {
      return InkWell(
        onTap: () => showContactCard(msg),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _colorFor(
                msg.contactUid.isEmpty ? msg.contactName : msg.contactUid,
              ),
              child: Text(
                msg.contactName.isNotEmpty
                    ? msg.contactName[0].toUpperCase()
                    : '?',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    msg.contactName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: p.textDark,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${msg.contactCountryCode} ${msg.contactPhone}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: p.textSoft,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (msg.type == 'image' && msg.imageBase64.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    backgroundColor: Colors.black,
                    appBar: AppBar(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                    ),
                    body: Center(
                      child: InteractiveViewer(
                        child: Image.memory(
                          base64Decode(msg.imageBase64),
                          errorBuilder: (_, _, _) => const Icon(
                            AppIcons.brokenImage,
                            color: Colors.white,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                base64Decode(msg.imageBase64),
                width: 220,
                height: 260,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => const SizedBox(
                  width: 220,
                  height: 120,
                  child: Icon(AppIcons.brokenImage, size: 48),
                ),
              ),
            ),
          ),
          if (msg.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2, right: 2),
              child: _highlightedText(msg.text, msg.id),
            ),
        ],
      );
    }

    if (msg.type == 'image' && msg.url.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => openUrl(msg.url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                msg.url,
                width: 220,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const SizedBox(
                    width: 220,
                    height: 160,
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.emerald),
                    ),
                  );
                },
                errorBuilder: (context, error, stack) => const SizedBox(
                  width: 220,
                  height: 120,
                  child: Icon(AppIcons.brokenImage, size: 48),
                ),
              ),
            ),
          ),
          if (msg.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 2, right: 2),
              child: _highlightedText(msg.text, msg.id),
            ),
        ],
      );
    }

    if (msg.type == 'file') {
      return InkWell(
        onTap: () => openFileMessage(msg),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppIcons.file,
              color: p.accent,
              size: 32,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: _highlightedText(
                msg.fileName.isNotEmpty ? msg.fileName : msg.text,
                msg.id,
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    return _highlightedText(msg.text, msg.id);
  }

  Widget buildBubble(Message msg) {
    final l = context.l10n;
    final p = _p;

    final bubble = GestureDetector(
      onLongPress: () => showMessageOptions(msg),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 5),
        decoration: BoxDecoration(
          color: msg.isMe ? p.bubbleMine : p.bubbleTheirs,
          border: _flashId == msg.id
              ? Border.all(color: p.accent, width: 2)
              : null,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(msg.isMe ? 16 : 4),
            bottomRight: Radius.circular(msg.isMe ? 4 : 16),
          ),
          boxShadow: const [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.isGroup && !msg.isMe)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    _senderLabel(msg.senderId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: _colorFor(msg.senderId),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (msg.forwarded)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.forward,
                        size: 14,
                        color: p.textSoft,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l.forwarded,
                        style: GoogleFonts.poppins(
                          color: p.textSoft,
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
              if (msg.replyToId.isNotEmpty) buildReplyQuote(msg),
              buildContent(msg),
              const SizedBox(height: 3),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (msg.expireAtMs > 0) ...[
                      Icon(
                        AppIcons.disappearing,
                        size: 12,
                        color: p.textSoft,
                      ),
                      const SizedBox(width: 3),
                    ],

                    if (_starred.isStarred(_chatId, msg.id)) ...[
                      Icon(
                        AppIcons.starredBadge,
                        size: 12,
                        color: p.textSoft,
                      ),
                      const SizedBox(width: 3),
                    ],

                    Text(
                      formatTime(msg.time),
                      style: GoogleFonts.poppins(
                        color: p.textSoft,
                        fontSize: 12,
                      ),
                    ),
                    if (msg.isMe) ...[
                      const SizedBox(width: 4),
                      buildTick(widget.isGroup && msg.status > 0 ? 0 : msg.status),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: msg.isMe
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [bubble, if (msg.reactions.isNotEmpty) buildReactions(msg)],
    );
  }

  Widget buildMessageList(List<Object> items) {
    final l = context.l10n;
    final p = _p;

    if (_messages.loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.emerald),
      );
    }

    if (_messages.loadError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l.couldNotLoadMessages,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(color: p.textSoft, fontSize: 16),
          ),
        ),
      );
    }

    if (_messages.messages.isEmpty) {
      return Center(
        child: Text(
          l.noMessagesYet,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: p.textSoft,
            fontSize: 18,
            height: 1.5,
          ),
        ),
      );
    }

    return ScrollablePositionedList.builder(
      itemScrollController: itemScrollController,
      itemPositionsListener: itemPositionsListener,
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];

        if (item is DateTime) {
          return buildDateChip(item);
        }

        final msg = item as Message;

        return Dismissible(
          key: ValueKey(msg.id),
          direction: DismissDirection.startToEnd,
          dismissThresholds: const {DismissDirection.startToEnd: 0.2},
          confirmDismiss: (_) async {
            startReply(msg);
            return false;
          },
          background: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Icon(AppIcons.reply, color: p.textSoft),
            ),
          ),
          child: SizedBox(
            width: double.infinity,
            child: Align(
              alignment:
              msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
              child: buildBubble(msg),
            ),
          ),
        );
      },
    );
  }

  Widget buildEmojiPanel() {
    return Container(
      height: 240,
      color: _p.card,
      child: GridView.count(
        crossAxisCount: 8,
        padding: const EdgeInsets.all(8),
        children: _emojis
            .map(
              (e) => InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => insertEmoji(e),
            child: Center(
              child: Text(e, style: const TextStyle(fontSize: 26)),
            ),
          ),
        )
            .toList(),
      ),
    );
  }

  Widget buildReplyBar() {
    final p = _p;
    final r = _composer.replyingTo!;
    final fromMe = r.isMe;
    final barColor = fromMe ? p.accent : AppColors.quoteOther;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          color: p.card,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: barColor),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _senderLabel(r.senderId),
                          style: GoogleFonts.poppins(
                            color: barColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          ComposerProvider.previewOf(r),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: p.textSoft,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(AppIcons.close, color: p.textSoft),
                  onPressed: _composer.clearReply,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget buildInputBar() {
    final l = context.l10n;
    final p = _p;
    final draft = _composer.draftImageFile;
    final listening = _voice.listening;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (draft != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.shadow,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      draft,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l.photoAttached,
                      style: TextStyle(color: p.textDark),
                    ),
                  ),
                  IconButton(
                    tooltip: l.removePhoto,
                    onPressed: _composer.clearDraftImage,
                    icon: Icon(AppIcons.close, color: p.textSoft),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.shadow,
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        onPressed: toggleEmoji,
                        icon: Icon(
                          _composer.showEmoji
                              ? AppIcons.keyboard
                              : AppIcons.emoji,
                          color: p.textSoft,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: messageController,
                          focusNode: focusNode,
                          minLines: 1,
                          maxLines: 5,
                          textCapitalization: TextCapitalization.sentences,
                          cursorColor: p.accent,
                          style: GoogleFonts.poppins(
                            color: p.textDark,
                            fontSize: 17,
                          ),
                          onChanged: (value) {
                            _composer.setHasText(value.trim().isNotEmpty);
                          },
                          decoration: InputDecoration(
                            hintText:
                            listening ? l.listening : l.messageHint,
                            hintStyle: GoogleFonts.poppins(
                              color: p.textSoft,
                              fontSize: 17,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: showAttachMenu,
                        icon: Icon(
                          AppIcons.attach,
                          color: p.textSoft,
                        ),
                      ),
                      if (!_composer.hasText)
                        IconButton(
                          onPressed: pickFromCamera,
                          icon: Icon(
                            AppIcons.camera,
                            color: p.textSoft,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onLongPress: listening
                    ? null
                    : (_hasDraftContent
                    ? showScheduleSheet
                    : showVoiceLanguageSheet),
                child: CircleAvatar(
                  radius: 26,
                  backgroundColor: AppColors.emerald,
                  child: IconButton(
                    onPressed: listening
                        ? _voice.stop
                        : (_hasDraftContent ? sendMessage : toggleListening),
                    icon: Icon(
                      listening
                          ? AppIcons.stop
                          : (_hasDraftContent ? AppIcons.send : AppIcons.mic),
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void openContactInfo() {
    if (widget.isGroup) {
      openGroupInfo();
      return;
    }
    closePanels();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContactInfoScreen(
          name: widget.name,
          phone: widget.phone,
          countryCode: widget.countryCode,
          color: widget.color,
          chatId: _chatId,

          onAudioCall: () => openCallScreen(video: false),
          onVideoCall: () => openCallScreen(video: true),
          onSearch: startSearch,
          onClearChat: clearChat,
        ),
      ),
    );
  }

  void openGroupInfo() {
    closePanels();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GroupInfoScreen(
          groupId: widget.chatKey,
          groupName: _title,
        ),
      ),
    );
  }

  void openMedia() {
    closePanels();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatMediaScreen(chatId: _chatId, name: _title),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
      String value,
      IconData icon,
      String label, {
        bool danger = false,
      }) {
    final p = _p;
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, color: danger ? AppColors.error : p.textSoft),
          const SizedBox(width: 12),
          Text(
            label,
            style: GoogleFonts.poppins(
              color: danger ? AppColors.error : p.textDark,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  // "online", or "last seen today at 11:20 pm"
  String _presenceText(Presence? p) {
    final l = context.l10n;
    if (p == null) return '';
    if (p.online) return l.presenceOnline;
    if (p.lastSeenMs <= 0) return '';

    final t = DateTime.fromMillisecondsSinceEpoch(p.lastSeenMs);
    final time = formatTime(t);
    final daysAgo = -_daysFromToday(t);

    if (daysAgo <= 0) return l.lastSeenToday(time);
    if (daysAgo == 1) return l.lastSeenYesterday(time);
    return l.lastSeenOn(dayLabel(t), time);
  }

  // the small line under the contact name in the top bar
  Widget _buildPresenceLine() {
    return ValueListenableBuilder<ConnState>(
      valueListenable: MessageSyncService.connection,
      builder: (context, conn, _) {
        // my phone is offline: an old saved "online" would be wrong, hide it
        if (conn != ConnState.online || _presenceStream == null) {
          return const SizedBox.shrink();
        }
        return StreamBuilder<Presence>(
          stream: _presenceStream,
          builder: (context, snapshot) {
            final text = _presenceText(snapshot.data);
            if (text.isEmpty) return const SizedBox.shrink();
            return Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: AppColors.onEmeraldSoft,
                fontSize: 12,
              ),
            );
          },
        );
      },
    );
  }

  AppBar buildNormalAppBar() {
    final l = context.l10n;

    return AppBar(
      backgroundColor: AppColors.emerald,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      title: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: openContactInfo,
        child: Row(
          children: [
            StreamBuilder<DatabaseEvent>(
              stream: widget.isGroup || _otherUid.isEmpty
                  ? null
                  : FirebaseDatabase.instance
                  .ref('publicProfiles/$_otherUid/photoBase64')
                  .onValue,
              builder: (context, snapshot) {
                final value = snapshot.data?.snapshot.value;

                ImageProvider? profilePhoto;

                if (value is String && value.isNotEmpty) {
                  try {
                    profilePhoto = MemoryImage(base64Decode(value));
                  } catch (e) {
                    debugPrint('Error loading contact DP: $e');
                  }
                }

                return CircleAvatar(
                  radius: 19,
                  backgroundColor: widget.color,
                  backgroundImage: profilePhoto,
                  child: profilePhoto != null
                      ? null
                      : widget.isGroup
                      ? const Icon(
                    AppIcons.group,
                    color: Colors.white,
                    size: 22,
                  )
                      : Text(
                    widget.name.isNotEmpty
                        ? widget.name[0].toUpperCase()
                        : '?',
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (widget.isGroup && _group.memberIds.isNotEmpty)
                    Text(
                      _group.membersLine,
                      // ... keep as it is
                    ),

                  // NEW: online / last seen (1-to-1 chats only)
                  if (!widget.isGroup && _otherUid.isNotEmpty)
                    _buildPresenceLine(),
                    Text(
                      _group.membersLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: AppColors.onEmeraldSoft,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (!widget.isGroup) ...[
          IconButton(
            icon: const Icon(AppIcons.videoCall),
            onPressed: () => openCallScreen(video: true),
          ),
          IconButton(
            icon: const Icon(AppIcons.call),
            onPressed: () => openCallScreen(video: false),
          ),
        ],
        PopupMenuButton<String>(
          color: _p.card,
          icon: const Icon(AppIcons.more),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onSelected: (value) {
            switch (value) {
              case 'info':
                openContactInfo();
                break;
              case 'search':
                startSearch();
                break;
              case 'media':
                openMedia();
                break;
              case 'starred':
                openStarred();
                break;

              case 'export':
                exportChat();
                break;
              case 'clear':
                clearChat();
                break;
            }
          },
          itemBuilder: (context) => [
            _menuItem(
              'info',
              widget.isGroup ? AppIcons.groupInfo : AppIcons.person,
              widget.isGroup ? l.groupInfo : l.viewProfile,
            ),
            _menuItem('search', AppIcons.search, l.search),
            _menuItem(
              'media',
              AppIcons.media,
              l.mediaLinksDocs,
            ),
            _menuItem(
              'starred',
              AppIcons.starredMessages,
              l.starredMessages,
            ),
            _menuItem(
              'export',
              Icons.picture_as_pdf_outlined,
              l.exportChat,
            ),
            if (!widget.isGroup || _group.isAdmin) ...[
              const PopupMenuDivider(),
              _menuItem(
                'clear',
                AppIcons.clearChat,
                l.clearChat,
                danger: true,
              ),
            ],
          ],
        ),
      ],
    );
  }

  AppBar buildSearchAppBar(int total) {
    final l = context.l10n;

    return AppBar(
      backgroundColor: AppColors.emerald,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(AppIcons.back),
        onPressed: stopSearch,
      ),
      title: TextField(
        controller: searchController,
        focusNode: searchFocus,
        autofocus: true,
        cursorColor: Colors.white,
        textInputAction: TextInputAction.search,
        style: GoogleFonts.poppins(color: Colors.white, fontSize: 17),
        onChanged: onSearchChanged,
        onSubmitted: (_) => goToMatch(1),
        decoration: InputDecoration(
          hintText: l.searchHint,
          hintStyle: GoogleFonts.poppins(
            color: AppColors.onEmeraldHint,
            fontSize: 17,
          ),
          border: InputBorder.none,
        ),
      ),
      actions: [
        if (_search.query.isNotEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(
                total == 0
                    ? l.noResults
                    : l.matchOf(_search.currentMatch + 1, total),
                style: GoogleFonts.poppins(color: Colors.white, fontSize: 13),
              ),
            ),
          ),
        IconButton(
          icon: const Icon(AppIcons.arrowUp),
          onPressed: total == 0 ? null : () => goToMatch(1),
        ),
        IconButton(
          icon: const Icon(AppIcons.arrowDown),
          onPressed: total == 0 ? null : () => goToMatch(-1),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ChatSearchProvider>.value(value: _search),
        ChangeNotifierProvider<GroupChatProvider>.value(value: _group),
        ChangeNotifierProvider<VoiceInputProvider>.value(value: _voice),
        ChangeNotifierProvider<MessagesProvider>.value(value: _messages),
        ChangeNotifierProvider<ComposerProvider>.value(value: _composer),
      ],
      child: Consumer5<ChatSearchProvider, GroupChatProvider,
          VoiceInputProvider, MessagesProvider, ComposerProvider>(
        builder: (context, search, group, voice, messages, composer, _) =>
            _buildScaffold(),
      ),
    );
  }

  Widget _buildScaffold() {
    final p = _p;

    final items = _messages.buildItems().reversed.toList();

    final searching = _search.searching;
    final matches = searching ? _search.refresh(items) : <int>[];

    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && searching) stopSearch();
      },
      child: Scaffold(
        backgroundColor: p.wallpaper,
        appBar: searching
            ? buildSearchAppBar(matches.length)
            : buildNormalAppBar(),
        body: Column(
          children: [
            const ConnectionBanner(),

            if (_messages.disappearMs > 0)
              Container(
                width: double.infinity,
                color: p.noticeYellow,
                padding: const EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 12,
                ),
                child: Text(
                  context.l10n.disappearingNotice(
                    _disappearLabel(_messages.disappearMs),
                  ),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: p.textDark,
                    fontSize: 12,
                  ),
                ),
              ),

            Expanded(
              child: Stack(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: closePanels,
                    child: buildMessageList(items),
                  ),
                  if (showScrollDown && !searching)
                    Positioned(
                      right: 14,
                      bottom: 12,
                      child: FloatingActionButton.small(
                        heroTag: null,
                        backgroundColor: p.card,
                        onPressed: scrollToBottom,
                        child: Icon(
                          AppIcons.arrowDown,
                          color: p.accent,
                          size: 30,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            if (_composer.uploading)
              const LinearProgressIndicator(color: AppColors.emerald),

            if (!searching)
              SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_composer.replyingTo != null) buildReplyBar(),
                    if (_voice.listening) buildListeningBar(),
                    buildInputBar(),
                    if (_composer.showEmoji) buildEmojiPanel(),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}