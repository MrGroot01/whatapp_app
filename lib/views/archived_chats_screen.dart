import 'package:flutter/material.dart';

import '../core/app_icons.dart';
import '../core/app_localization.dart';
import '../core/app_theme.dart';
import '../models/chat_row.dart';
import '../providers/chat_list_provider.dart';
import '../providers/chat_selection_provider.dart';
import '../providers/contacts_provider.dart';
import '../providers/groups_provider.dart';

class ArchivedChatsScreen extends StatefulWidget {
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

  @override
  State<ArchivedChatsScreen> createState() => _ArchivedChatsScreenState();
}

class _ArchivedChatsScreenState extends State<ArchivedChatsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openSearch() => setState(() => _searching = true);

  void _closeSearch() {
    _searchController.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  void _clearText() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Future<void> _unarchiveSelected() async {
    final ids = widget.selection.selectedIds; // a copy of the selected ids
    if (ids.isEmpty) return;

    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final count = ids.length;

    try {
      await widget.chatList.unarchiveChats(ids);
      widget.selection.clear();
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
        widget.chatList,
        widget.contactsProvider,
        widget.groupsProvider,
        widget.selection,
      ]),
      builder: (context, _) {
        final selection = widget.selection;
        final selecting = selection.isSelecting;

        final rows = widget.chatList.buildRows(
          contacts: widget.contactsProvider.contacts,
          groups: widget.groupsProvider.groups,
          query: _query,
          archived: true,
        );

        return PopScope(
          canPop: !selecting && !_searching,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            if (selecting) {
              selection.clear();
            } else if (_searching) {
              _closeSearch();
            }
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
                  : (_searching
                  ? IconButton(
                icon: const Icon(AppIcons.back),
                onPressed: _closeSearch,
              )
                  : null),
              title: selecting
                  ? Text(
                '${selection.count}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              )
                  : (_searching
                  ? TextField(
                controller: _searchController,
                autofocus: true,
                cursorColor: Colors.white,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                ),
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: l.searchHint,
                  hintStyle: const TextStyle(
                    color: AppColors.onEmeraldHint,
                    fontSize: 17,
                  ),
                  border: InputBorder.none,
                ),
              )
                  : Text(
                l.archived,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              )),
              actions: selecting
                  ? [
                IconButton(
                  tooltip: l.unarchive,
                  icon: const Icon(
                    AppIcons.unarchive,
                    color: Colors.white,
                  ),
                  onPressed: _unarchiveSelected,
                ),
                const SizedBox(width: 8),
              ]
                  : [
                if (!_searching)
                  IconButton(
                    tooltip: l.search,
                    icon: const Icon(AppIcons.search, color: Colors.white),
                    onPressed: _openSearch,
                  )
                else if (_query.isNotEmpty)
                  IconButton(
                    icon: const Icon(AppIcons.close, color: Colors.white),
                    onPressed: _clearText,
                  ),
              ],
            ),
            body: rows.isEmpty
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _query.isNotEmpty
                // searching, but nothing matches
                    ? Text(
                  l.noResults,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.textSoft, fontSize: 17),
                )
                // nothing is archived
                    : Column(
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
              itemBuilder: (context, index) =>
                  widget.rowBuilder(rows[index]),
            ),
          ),
        );
      },
    );
  }
}