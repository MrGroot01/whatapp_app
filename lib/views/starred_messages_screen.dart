import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/app_icons.dart';
import '../core/app_localization.dart';
import '../core/app_theme.dart';
import '../models/starred_message.dart';
import '../providers/starred_provider.dart';
import 'widgets/starred_message_tile.dart';

class StarredMessagesScreen extends StatefulWidget {
  // null = starred messages of ALL chats (Settings)
  // a chat id = only that chat (the chat's three-dot menu)
  final String? chatId;

  // shown under the title when the list is for one chat
  final String? chatTitle;

  // what happens when a starred message is tapped
  final void Function(BuildContext context, StarredMessage message) onOpen;

  const StarredMessagesScreen({
    super.key,
    this.chatId,
    this.chatTitle,
    required this.onOpen,
  });

  @override
  State<StarredMessagesScreen> createState() => _StarredMessagesScreenState();
}

class _StarredMessagesScreenState extends State<StarredMessagesScreen> {
  late final StarredProvider _provider = StarredProvider(
    myUid: FirebaseAuth.instance.currentUser?.uid ?? '',
    chatId: widget.chatId,
  );

  // search (pure screen state)
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _searching = false;
  String _query = '';

  // selection: the ticked rows ('chatId|messageId')
  final Set<String> _selected = {};

  bool get _selecting => _selected.isNotEmpty;

  static String _keyOf(StarredMessage s) => '${s.chatId}|${s.messageId}';

  @override
  void initState() {
    super.initState();
    _provider.start();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _provider.dispose();
    super.dispose();
  }

  // ---------- SEARCH ----------
  void _startSearch() {
    setState(() => _searching = true);
  }

  void _stopSearch() {
    _searchController.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  // the rows that match the search text (all rows when it is empty)
  List<StarredMessage> _visible() {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _provider.items;

    return _provider.items.where((s) {
      return s.chatName.toLowerCase().contains(q) ||
          s.senderName.toLowerCase().contains(q) ||
          s.text.toLowerCase().contains(q);
    }).toList();
  }

  // ---------- SELECTION + MANUAL DELETE ----------
  void _toggle(StarredMessage s) {
    setState(() {
      final key = _keyOf(s);
      if (!_selected.remove(key)) _selected.add(key);
    });
  }

  void _selectAll() {
    setState(() {
      _selected
        ..clear()
        ..addAll(_visible().map(_keyOf));
    });
  }

  void _clearSelection() {
    setState(_selected.clear);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // the gold star on one row: remove it at once
  Future<void> _unstarOne(StarredMessage s) async {
    final text = context.l10n.messageUnstarred;
    await _provider.unstar(s.chatId, s.messageId);
    _snack(text);
  }

  // the delete icon in selection mode: ask, then remove all ticked rows
  Future<void> _deleteSelected() async {
    final l = context.l10n;
    final p = context.palette;

    final chosen = _provider.items
        .where((s) => _selected.contains(_keyOf(s)))
        .toList();
    if (chosen.isEmpty) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          l.deleteStarredTitle(chosen.length),
          style: GoogleFonts.poppins(
            color: p.textDark,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          l.deleteStarredBody,
          style: GoogleFonts.poppins(color: p.textSoft, fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              l.cancel,
              style: GoogleFonts.poppins(color: p.textSoft, fontSize: 16),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l.removeAction,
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

    if (ok != true || !mounted) return;

    await _provider.unstarMany(chosen);
    if (!mounted) return;
    _clearSelection();
    _snack(l.messageUnstarred);
  }

  // ---------- TOP BARS ----------
  AppBar _normalBar() {
    final l = context.l10n;
    final title = widget.chatTitle;

    return AppBar(
      backgroundColor: AppColors.emerald,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.starredMessages,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (title != null && title.isNotEmpty)
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                color: AppColors.onEmeraldSoft,
                fontSize: 12,
              ),
            ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(AppIcons.search),
          onPressed: _startSearch,
        ),
      ],
    );
  }

  AppBar _searchBar() {
    final l = context.l10n;

    return AppBar(
      backgroundColor: AppColors.emerald,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(AppIcons.back),
        onPressed: _stopSearch,
      ),
      title: TextField(
        controller: _searchController,
        focusNode: _searchFocus,
        autofocus: true,
        cursorColor: Colors.white,
        textInputAction: TextInputAction.search,
        style: GoogleFonts.poppins(color: Colors.white, fontSize: 17),
        onChanged: (value) => setState(() => _query = value),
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
        if (_query.isNotEmpty)
          IconButton(
            icon: const Icon(AppIcons.close),
            onPressed: () {
              _searchController.clear();
              setState(() => _query = '');
            },
          ),
      ],
    );
  }

  AppBar _selectionBar() {
    final l = context.l10n;

    return AppBar(
      backgroundColor: AppColors.emerald,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(AppIcons.close),
        onPressed: _clearSelection,
      ),
      title: Text(
        l.starredSelectedCount(_selected.length),
        style: GoogleFonts.poppins(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.select_all),
          onPressed: _selectAll,
        ),
        IconButton(
          icon: const Icon(AppIcons.deleteMessage),
          onPressed: _deleteSelected,
        ),
      ],
    );
  }

  // ---------- BODY ----------
  Widget _empty() {
    final l = context.l10n;
    final p = context.palette;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.starredMessages, size: 64, color: p.emptyIcon),
            const SizedBox(height: 16),
            Text(
              l.noStarredMessages,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: p.textDark,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l.noStarredMessagesHelp,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: p.textSoft,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;

    return PopScope(
      // the phone's back button closes selection / search first
      canPop: !_selecting && !_searching,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_selecting) {
          _clearSelection();
        } else if (_searching) {
          _stopSearch();
        }
      },
      child: Scaffold(
        backgroundColor: p.background,
        appBar: _selecting
            ? _selectionBar()
            : (_searching ? _searchBar() : _normalBar()),
        body: ListenableBuilder(
          listenable: _provider,
          builder: (context, _) {
            if (_provider.loading) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.emerald),
              );
            }

            if (_provider.items.isEmpty) return _empty();

            final items = _visible();

            if (items.isEmpty) {
              return Center(
                child: Text(
                  l.noResults,
                  style: GoogleFonts.poppins(
                    color: p.textSoft,
                    fontSize: 16,
                  ),
                ),
              );
            }

            return ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                indent: 70,
                color: p.softDivider,
              ),
              itemBuilder: (context, index) {
                final s = items[index];
                return StarredMessageTile(
                  key: ValueKey(_keyOf(s)),
                  message: s,
                  selecting: _selecting,
                  selected: _selected.contains(_keyOf(s)),
                  onTap: () =>
                  _selecting ? _toggle(s) : widget.onOpen(context, s),
                  onLongPress: () => _toggle(s),
                  onUnstar: () => _unstarOne(s),
                );
              },
            );
          },
        ),
      ),
    );
  }
}