import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/app_icons.dart';
import '../core/app_localization.dart';
import '../core/app_strings.dart';
import '../core/app_theme.dart';
import '../services/group_service.dart';
import '../services/incoming_message_notifier.dart';
import '../services/message_sync_service.dart';
import '../models/chat_row.dart';
import '../models/contact.dart';
import '../providers/chat_list_provider.dart';
import '../providers/updates_provider.dart';
import '../providers/chat_selection_provider.dart';
import '../providers/contacts_provider.dart';
import '../providers/groups_provider.dart';
import '../providers/profile_provider.dart';
import '../services/push_service.dart';
import '../providers/search_provider.dart';
import '../services/session_helper.dart';
import '../services/status_service.dart'; // StatusContact
import '../services/task_service.dart';
import 'add_contact_action.dart'; // shared "New contact" code (also used by Settings)
import 'chat_screen.dart';
import 'archived_chats_screen.dart';
import 'group_member_picker.dart';
import 'my_tasks_screen.dart';
import 'settings_screen.dart';
import 'updates_screen.dart'; // the Updates tab
import 'widgets/connection_banner.dart';

export '../models/contact.dart';

class HomeScreen extends StatefulWidget {
  final String email;

  const HomeScreen({super.key, required this.email});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final searchController = TextEditingController();

  // 0 = Chats, 1 = Updates (status)
  int _tab = 0;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseDatabase _database = FirebaseDatabase.instance;

  String? get _currentUid => _auth.currentUser?.uid;

  final ChatSelectionProvider _selection = ChatSelectionProvider();
  final ContactsProvider _contactsProvider = ContactsProvider();
  final GroupsProvider _groupsProvider = GroupsProvider();
  final ChatListProvider _chatList = ChatListProvider();
  final ProfileProvider _profile = ProfileProvider();
  final UpdatesProvider _updates = UpdatesProvider(contacts: const []);

  @override
  void initState() {
    super.initState();
    context.read<SearchProvider>().reset();

    _chatList.start();
    _profile.start();

    _contactsProvider.addListener(_watchContactChats);
    _contactsProvider.start();

    _groupsProvider.onGroupAdded = _chatList.watchChat;

    _groupsProvider.onGroupRemoved = (groupId) {
      _chatList.forgetChat(groupId);
      _selection.remove(groupId);
    };

    _groupsProvider.start();

    SessionHelper.saveSession(widget.email);
    IncomingMessageNotifier.start();
    TaskService.startListening();
    MessageSyncService.start(); // watches the internet + sends waiting messages

    //this is schedules pending-chat navigation after the first frame has neem rendered
    WidgetsBinding.instance.addPostFrameCallback(
          (_) => PushService.openPendingChat(),
    );
  }

  //dispose all the content means we can remove the data  permanently widget tree
  @override
  void dispose() {
    MessageSyncService.stop();
    IncomingMessageNotifier.stop();
    TaskService.stopListening();
    searchController.dispose();
    _contactsProvider.removeListener(_watchContactChats);
    _groupsProvider.dispose(); // also stops every group listener
    _contactsProvider.dispose(); // also stops the Firebase listener
    _selection.dispose();
    _chatList.dispose(); // also stops every last-message listener
    _profile.dispose(); // also stops the profile photo listener
    _updates.dispose(); // also stops the status listeners
    super.dispose();
  }

  void _watchContactChats() {
    for (final c in _contactsProvider.contacts) {
      _chatList.watchChat(_chatList.chatIdWith(c.id));
    }
  }

  // Displays a readable timestamp beside each chat
  // (3:05 pm in English; the language's own style in the others)
  String _formatListTime(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(t.year, t.month, t.day);
    final diff = today.difference(day).inDays;
    final code = Localizations.localeOf(context).languageCode;

    if (diff <= 0) {
      if (code != 'en') {
        try {
          return DateFormat.jm(code).format(t);
        } catch (_) {
          // fall through to the English style below
        }
      }
      final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
      final minute = t.minute.toString().padLeft(2, '0');
      return '$hour:$minute ${t.hour >= 12 ? 'pm' : 'am'}';
    }
    if (diff == 1) return context.l10n.yesterday;

    if (code != 'en') {
      try {
        return DateFormat.yMd(code).format(t);
      } catch (_) {
        // fall through to the English style below
      }
    }
    return '${t.day}/${t.month}/${t.year}';
  }

  Widget _buildLastLine(
      String chatId,
      String fallback, {
        bool isGroup = false,
      }) {
    final l = context.l10n;
    final p = context.palette;
    final baseStyle = TextStyle(color: p.textSoft, fontSize: 15);

    final last = _chatList.visibleLast(chatId);
    if (last == null || (last.preview.isEmpty && last.type != 'call')) {
      return Text(
        fallback,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }

    final mine = last.senderId == _currentUid;
    final isCall = last.type == 'call';

    Widget? tick;
    if (mine && !isCall) {
      final status = isGroup && last.status > 0 ? 0 : last.status;
      tick = Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Icon(
          status == 0 ? AppIcons.tickSent : AppIcons.tickDelivered,
          size: 17,
          color: status >= 2 ? AppColors.tickRead : AppColors.tickGrey,
        ),
      );
    }

    String text = last.preview;
    if (isCall) {
      text = mine ? l.videoCallNoAnswer : l.missedVideoCall;
    } else if (isGroup && mine) {
      text = l.youPrefix(text);
    }

    return Row(
      children: [
        if (isCall)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(
              mine ? AppIcons.videoCall : AppIcons.missedCall,
              size: 16,
              color: mine ? p.textSoft : AppColors.error,
            ),
          ),
        ?tick,
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: baseStyle.copyWith(
              color: isCall && !mine ? AppColors.error : p.textSoft,
            ),
          ),
        ),
      ],
    );
  }

  Widget? _buildTimeText(String chatId, {String fallback = ''}) {
    final last = _chatList.visibleLast(chatId);
    final text = last != null ? _formatListTime(last.timeMs) : fallback;
    if (text.isEmpty) return null;
    return Text(
      text,
      style: TextStyle(color: context.palette.textSoft, fontSize: 13),
    );
  }

  // the time on top, and a small dot below it when the chat has an
  // unread message (like WhatsApp's green count, but a dot, no number)
  Widget? _buildTrailing(
      String chatId, {
        required bool isGroup,
        String fallback = '',
      }) {
    final p = context.palette;
    final time = _buildTimeText(chatId, fallback: fallback);
    final unread = _chatList.isUnread(chatId, isGroup: isGroup);
    if (time == null && !unread) return null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ?time,
        if (unread)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SizedBox(
              width: 12,
              height: 20, // same height as the last message line
              child: Center(
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: p.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _deleteSelected() async {
    final ids = _selection.selectedIds; // a copy of the selected chat ids
    if (_currentUid == null || ids.isEmpty) return;

    final l = context.l10n;
    final p = context.palette;
    final count = ids.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          count == 1 ? l.deleteChatTitle : l.deleteChatsTitle(count),
          style: TextStyle(
            color: p.textDark,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          l.deleteChatBody,
          style: TextStyle(color: p.textSoft, fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              l.cancel,
              style: TextStyle(color: p.textSoft, fontSize: 16),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l.delete,
              style: const TextStyle(
                color: AppColors.error,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    try {
      await _chatList.deleteChatsForMe(ids);

      if (!mounted) return;
      _selection.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 1 ? l.chatDeleted : l.chatsDeleted(count),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[HomeScreen] Delete chats failed: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.couldNotDelete),
        ),
      );
    }
  }

  // Archive the selected chats: only a flag is saved, no message is touched
  Future<void> _archiveSelected() async {
    final ids = _selection.selectedIds; // a copy of the selected chat ids
    if (_currentUid == null || ids.isEmpty) return;

    final l = context.l10n;
    final count = ids.length;

    try {
      await _chatList.archiveChats(ids);

      if (!mounted) return;
      _selection.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 1 ? l.chatArchived : l.chatsArchived(count),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[HomeScreen] Archive chats failed: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.couldNotArchive),
        ),
      );
    }
  }

  // New group: pick members -> type the name -> open the new group chat
  Future<void> openNewGroup() async {
    final result = await Navigator.push<Object>(
      context,
      MaterialPageRoute(builder: (_) => const GroupMemberPickerScreen()),
    );
    if (!mounted || result is! GroupRef) return;

    openGroupChat(result.id, result.name);
  }

  void openGroupChat(String id, String name) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          name: name,
          color: GroupService.colorFor(id),
          chatKey: id,
          isGroup: true,
        ),
      ),
    );
  }

  // the "+" button: New group / New contact (like WhatsApp's "New chat")
  Future<void> _openNewChatSheet() async {
    final l = context.l10n;
    final p = context.palette;

    Widget option(IconData icon, String label, String value, BuildContext c) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: AppColors.emerald,
          child: Icon(icon, color: Colors.white),
        ),
        title: Text(
          label,
          style: TextStyle(
            color: p.textDark,
            fontSize: 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        onTap: () => Navigator.pop(c, value),
      );
    }

    final choice = await showModalBottomSheet<String>(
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
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Text(
                l.newChat,
                style: TextStyle(
                  color: p.textDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            option(
              AppIcons.addGroup,
              l.newGroup,
              'group',
              sheetContext,
            ),
            option(
              AppIcons.addContact,
              l.newContact,
              'contact',
              sheetContext,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );

    if (!mounted || choice == null) return;
    if (choice == 'group') {
      openNewGroup();
    } else {
      openAddContact(context);
    }
  }

  // one group row in the list
  Widget _buildGroupTile(GroupItem group) {
    final p = context.palette;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      tileColor: _selection.isSelected(group.id) ? p.selectedTile : null,
      leading: CircleAvatar(
        radius: 26,
        backgroundColor: GroupService.colorFor(group.id),
        child: const Icon(AppIcons.group, color: Colors.white, size: 28),
      ),
      title: Text(
        group.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: p.textDark,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      // the last message (or the member count when there is none)
      subtitle: _buildLastLine(
        group.id,
        context.l10n.membersCount(group.members.length),
        isGroup: true,
      ),
      // the time + a small dot when there is an unread message
      trailing: _buildTrailing(group.id, isGroup: true),
      onLongPress: () => _selection.toggle(group.id),
      onTap: _selection.isSelecting
          ? () => _selection.toggle(group.id)
          : () => openGroupChat(group.id, group.name),
    );
  }

  // one contact row in the list
  Widget _buildContactTile(Contact contact) {
    final p = context.palette;
    final chatId = _chatList.chatIdWith(contact.id);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      tileColor: _selection.isSelected(chatId) ? p.selectedTile : null,
      leading: StreamBuilder<DatabaseEvent>(
        // This listener receives DP changes from the contact's public profile.
        stream:
        _database.ref('publicProfiles/${contact.id}/photoBase64').onValue,
        builder: (context, snapshot) {
          final value = snapshot.data?.snapshot.value;
          final encoded = value is String ? value : '';
          final initial =
          contact.name.isNotEmpty ? contact.name[0].toUpperCase() : '?';

          MemoryImage? photo;
          if (encoded.isNotEmpty) {
            try {
              photo = MemoryImage(base64Decode(encoded));
            } catch (e) {
              debugPrint('Invalid DP data for ${contact.id}: $e');
            }
          }

          return CircleAvatar(
            radius: 26,
            backgroundColor: contact.color,
            backgroundImage: photo,
            child: photo == null
                ? Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            )
                : null,
          );
        },
      ),
      title: Text(
        contact.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: p.textDark,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      // the last message (the phone number is no longer shown here)
      subtitle: _buildLastLine(chatId, context.l10n.tapToStartChatting),
      // the time + a small dot when there is an unread message
      trailing: _buildTrailing(
        chatId,
        isGroup: false,
        fallback: contact.time,
      ),
      onLongPress: () => _selection.toggle(chatId),
      onTap: () {
        // in delete mode a tap selects / unselects the chat
        if (_selection.isSelecting) {
          _selection.toggle(chatId);
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              name: contact.name,
              color: contact.color,
              chatKey: '${_currentUid}_${contact.id}',
              phone: contact.phone,
              countryCode: contact.countryCode,
            ),
          ),
        );
      },
    );
  }

  // one row of the list, group or contact (also used by the Archived screen)
  Widget _buildRowTile(ChatRow row) {
    if (row.group != null) return _buildGroupTile(row.group!);
    return _buildContactTile(row.contact!);
  }

  void _openArchived() {
    _selection.clear();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ArchivedChatsScreen(
          chatList: _chatList,
          contactsProvider: _contactsProvider,
          groupsProvider: _groupsProvider,
          selection: _selection,
          rowBuilder: _buildRowTile,
        ),
      ),
    );
  }

  // the "Archived" row at the top of the chat list
  Widget _buildArchivedRow() {
    final p = context.palette;
    final l = context.l10n;
    final hasUnread = _chatList.hasUnreadArchived(
      contacts: _contactsProvider.contacts,
      groups: _groupsProvider.groups,
    );

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: SizedBox(
        width: 52,
        child: Center(
          child: Icon(AppIcons.archive, color: p.accent, size: 26),
        ),
      ),
      title: Text(
        l.archived,
        style: TextStyle(
          color: p.textDark,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      // small "New" label on the right, no number
      trailing: hasUnread
          ? Semantics(
        label: l.archivedUnreadLabel,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: p.softGreen,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            l.newBadge,
            style: TextStyle(
              color: p.accent,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      )
          : null,
      onTap: _openArchived,
    );
  }

  // the Archived row (only when something is archived) + the main list
  Widget _buildChatList(String searchText) {
    final showArchived = searchText.isEmpty &&
        _chatList
            .buildRows(
          contacts: _contactsProvider.contacts,
          groups: _groupsProvider.groups,
          query: '',
          archived: true,
        )
            .isNotEmpty;

    return Column(
      children: [
        if (showArchived) _buildArchivedRow(),
        Expanded(child: _buildMainChatList(searchText)),
      ],
    );
  }

  Widget _buildMainChatList(String searchText) {
    final p = context.palette;

    // the provider decides which rows to show and in which order
    final rows = _chatList.buildRows(
      contacts: _contactsProvider.contacts,
      groups: _groupsProvider.groups,
      query: searchText,
    );

    if (rows.isEmpty) {
      return ValueListenableBuilder<ConnState>(
        valueListenable: MessageSyncService.connection,
        builder: (context, state, _) {
          final message = state == ConnState.offline
              ? context.l10n.offlineNoContacts
              : context.l10n.noChatsYet;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.textSoft,
                  fontSize: 17,
                  height: 1.4,
                ),
              ),
            ),
          );
        },
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(top: 8, bottom: 90),
      itemCount: rows.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        indent: 88,
        endIndent: 16,
        color: p.divider,
      ),
      itemBuilder: (context, index) => _buildRowTile(rows[index]),
    );
  }

  // the round picture in the top right corner (opens Settings)
  Widget _buildProfileButton() {
    return GestureDetector(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SettingsScreen(email: widget.email),
          ),
        );
        // Settings may have saved a new picture
        _profile.reload();
      },
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        // only this small avatar rebuilds when the picture changes
        child: Consumer<ProfileProvider>(
          builder: (_, profile, _) {
            final initial =
            widget.email.isNotEmpty ? widget.email[0].toUpperCase() : '?';
            final image = profile.avatar;

            return CircleAvatar(
              radius: 17,
              backgroundColor: AppColors.gold,
              backgroundImage: image,
              child: image == null
                  ? Text(
                initial,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              )
                  : null,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ChatSelectionProvider>.value(value: _selection),
        ChangeNotifierProvider<ContactsProvider>.value(
          value: _contactsProvider,
        ),
        ChangeNotifierProvider<GroupsProvider>.value(value: _groupsProvider),
        ChangeNotifierProvider<ChatListProvider>.value(value: _chatList),
        ChangeNotifierProvider<ProfileProvider>.value(value: _profile),
      ],
      child: Consumer4<ChatSelectionProvider, ContactsProvider,
          GroupsProvider, ChatListProvider>(
        builder: (
            context,
            selection,
            contactsState,
            groupsState,
            chatListState,
            _,
            ) =>
            _buildScaffold(selection, contactsState, groupsState),
      ),
    );
  }

  Widget _buildScaffold(
      ChatSelectionProvider selection,
      ContactsProvider contactsState,
      GroupsProvider groupsState,
      ) {
    final l = context.l10n;
    final p = context.palette;
    final uid = _currentUid;
    final selecting = selection.isSelecting;
    final contacts = contactsState.contacts;
    final statusContacts = contacts
        .map((c) => StatusContact(id: c.id, name: c.name, color: c.color))
        .toList();
    _updates.setContacts(statusContacts); // does nothing if unchanged

    return PopScope(
      // the phone's back button leaves delete mode first
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && selecting) _selection.clear();
      },
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          backgroundColor: AppColors.emerald,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: selecting
              ? IconButton(
            icon: const Icon(AppIcons.back),
            onPressed: _selection.clear,
          )
              : null,
          title: selecting
              ? Text(
            '${selection.count}',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          )
              : Text(
            _tab == 0 ? AppStrings.homeTitle : l.updates,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          actions: selecting
              ? [
            IconButton(
              tooltip: l.archive,
              icon: const Icon(AppIcons.archive, color: Colors.white),
              onPressed: _archiveSelected,
            ),
            IconButton(
              tooltip: l.delete,
              icon: const Icon(AppIcons.deleteChat, color: Colors.white),
              onPressed: _deleteSelected,
            ),
            const SizedBox(width: 8),
          ]
              : [
            if (_tab == 0)
              Consumer<SearchProvider>(
                builder: (_, search, _) => IconButton(
                  tooltip: search.isSearching ? l.closeSearch : l.search,
                  icon: Icon(
                    search.isSearching ? AppIcons.close : AppIcons.search,
                    color: Colors.white,
                  ),
                  onPressed: () {
                    searchController.clear();
                    context.read<SearchProvider>().toggle();
                  },
                ),
              ),

            IconButton(
              tooltip: l.myTasks,
              icon: const Icon(AppIcons.tasks, color: Colors.white),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MyTasksScreen()),
              ),
            ),

            _buildProfileButton(),
            const SizedBox(width: 16),
          ],
        ),

        // only the Chats tab has the "New chat" button
        // (the Updates tab has its own pencil and camera buttons)
        floatingActionButton: _tab != 0
            ? null
            : FloatingActionButton(
          onPressed: _openNewChatSheet,
          backgroundColor: AppColors.emerald,
          foregroundColor: Colors.white,
          tooltip: l.newChat,
          child: const Icon(AppIcons.newChat),
        ),

        // bottom bar to switch between Chats and Updates
        bottomNavigationBar: NavigationBar(
          backgroundColor: p.card,
          indicatorColor: p.softGreen,
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            _selection.clear(); // leaving the tab leaves delete mode
            setState(() => _tab = i);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(AppIcons.chatsTab),
              selectedIcon: Icon(
                AppIcons.chatsTabSelected,
                color: p.accent,
              ),
              label: l.chats,
            ),
            NavigationDestination(
              icon: ListenableBuilder(
                listenable: _updates,
                builder: (_, _) => Badge(
                  smallSize: 12,
                  alignment: AlignmentDirectional.topEnd,
                  offset: const Offset(2, -2),
                  backgroundColor: AppColors.emerald,
                  isLabelVisible: _updates.recent.isNotEmpty,
                  child: const Icon(AppIcons.updatesTab),
                ),
              ),
              selectedIcon: ListenableBuilder(
                listenable: _updates,
                builder: (_, _) => Badge(
                  smallSize: 10,
                  backgroundColor: AppColors.emerald,
                  isLabelVisible: _updates.recent.isNotEmpty,
                  child: Icon(
                    AppIcons.updatesTabSelected,
                    color: p.accent,
                  ),
                ),
              ),
              label: l.updates,
            ),
          ],
        ),

        // Updates tab shows the status screen
        body: _tab == 1
            ? UpdatesScreen(provider: _updates)
            : Column(
          children: [
            Consumer<SearchProvider>(
              builder: (_, search, _) {
                if (!search.isSearching) return const SizedBox.shrink();
                return Container(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  decoration: const BoxDecoration(
                    color: AppColors.emerald,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(28),
                      bottomRight: Radius.circular(28),
                    ),
                  ),
                  child: TextField(
                    controller: searchController,
                    autofocus: true,
                    style: TextStyle(
                      color: p.textDark,
                      fontSize: 16,
                    ),
                    cursorColor: p.accent,
                    onChanged: (value) =>
                        context.read<SearchProvider>().setQuery(value),
                    decoration: InputDecoration(
                      hintText: l.search,
                      hintStyle: TextStyle(
                        color: p.textSoft,
                        fontSize: 16,
                      ),
                      prefixIcon: Icon(
                        AppIcons.search,
                        color: p.textSoft,
                      ),
                      filled: true,
                      fillColor: p.card,
                      contentPadding:
                      const EdgeInsets.symmetric(vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                );
              },
            ),

            // offline / connecting / back online message
            const ConnectionBanner(),

            Expanded(
              child: uid == null
                  ? Center(
                child: Text(
                  l.pleaseLogIn,
                  style: TextStyle(
                    color: p.textSoft,
                    fontSize: 17,
                  ),
                ),
              )
                  : contactsState.isLoading &&
                  contacts.isEmpty &&
                  groupsState.isEmpty
                  ? Center(
                child: CircularProgressIndicator(
                  color: p.accent,
                ),
              )
                  : Consumer<SearchProvider>(
                builder: (_, search, _) =>
                    _buildChatList(search.query),
              ),
            ),
          ],
        ),
      ),
    );
  }
}