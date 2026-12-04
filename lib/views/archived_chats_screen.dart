import 'package:flutter/material.dart';

import '../core/app_icons.dart';
import '../core/app_localization.dart';
import '../core/app_theme.dart';
import '../models/chat_row.dart';
import '../providers/chat_list_provider.dart';
import '../providers/chat_selection_provider.dart';
import '../providers/contacts_provider.dart';
import '../providers/groups_provider.dart';

// Shows the archived chats. The rows are drawn by the Home screen
// (rowBuilder), so they look and behave exactly like the main list.
class ArchivedChatsScreen extends StatelessWidget {
  final ChatListProvider chatList;
  final ContactsProvider contactsProvider;
  final GroupsProvider groupsProvider;
  final ChatSelectionProvider selection;
  final Widget Function(ChatRow row) rowBuilder;

  const ArchivedChatsScreen({
    super.key,
    required this.chatList,
    required this.contactsProvider,
    required this.groupsProvider,
    required this.selection,
    required this.rowBuilder,
  });

  Future<void> _unarchiveSelected(BuildContext context) async {
    final ids = selection.selectedIds; // a copy of the selected chat ids
    if (ids.isEmpty) return;

    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final count = ids.length;

    try {
      await chatList.unarchiveChats(ids);
      selection.clear();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            count == 1 ? l.chatUnarchived : l.chatsUnarchived(count),
          ),
        ),
      );
    } catch (e) {
      debugPrint('[ArchivedChatsScreen] Unarchive failed: $e');
      messenger.showSnackBar(
        SnackBar(content: Text(l.couldNotUnarchive)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;

    return ListenableBuilder(
      listenable: Listenable.merge([
        chatList,
        contactsProvider,
        groupsProvider,
        selection,
      ]),
      builder: (context, _) {
        final selecting = selection.isSelecting;

        final rows = chatList.buildRows(
          contacts: contactsProvider.contacts,
          groups: groupsProvider.groups,
          query: '',
          archived: true,
        );

        return PopScope(
          // the back button leaves selection mode first
          canPop: !selecting,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && selecting) selection.clear();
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
                onPressed: selection.clear,
              )
                  : null,
              title: Text(
                selecting ? '${selection.count}' : l.archived,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
              actions: selecting
                  ? [
                IconButton(
                  tooltip: l.unarchive,
                  icon: const Icon(
                    AppIcons.unarchive,
                    color: Colors.white,
                  ),
                  onPressed: () => _unarchiveSelected(context),
                ),
                const SizedBox(width: 8),
              ]
                  : null,
            ),
            body: rows.isEmpty
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.noArchivedChats,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textDark,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l.noArchivedChatsHelp,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: p.textSoft,
                        fontSize: 15,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            )
                : ListView.separated(
              padding: const EdgeInsets.only(top: 8, bottom: 24),
              itemCount: rows.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: 88,
                endIndent: 16,
                color: p.divider,
              ),
              itemBuilder: (context, index) => rowBuilder(rows[index]),
            ),
          ),
        );
      },
    );
  }
}