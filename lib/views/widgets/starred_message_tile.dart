import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/app_icons.dart';
import '../../core/app_localization.dart';
import '../../core/app_theme.dart';
import '../../models/starred_message.dart';

// One row of the Starred Messages list:
// chat or group name, who wrote it, the message, the date, and unstar.
// In selection mode the gold star becomes a tick circle.
class StarredMessageTile extends StatelessWidget {
  final StarredMessage message;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onUnstar;

  // selecting = the list is in selection mode (some rows are ticked)
  // selected  = this row is ticked
  final bool selecting;
  final bool selected;

  const StarredMessageTile({
    super.key,
    required this.message,
    required this.onTap,
    required this.onLongPress,
    required this.onUnstar,
    this.selecting = false,
    this.selected = false,
  });

  String _date(BuildContext context) {
    final t = DateTime.fromMillisecondsSinceEpoch(message.timeMs);
    try {
      return DateFormat(
        'd MMM y',
        Localizations.localeOf(context).toString(),
      ).format(t);
    } catch (_) {
      return '${t.day}/${t.month}/${t.year}';
    }
  }

  // who wrote the message
  String _sender(BuildContext context) {
    final l = context.l10n;
    if (message.isMe) return l.you;
    if (message.senderName.isNotEmpty) return message.senderName;
    return message.isGroup ? l.member : message.chatName;
  }

  // the small icon for each kind of message
  IconData? _typeIcon() {
    switch (message.type) {
      case 'image':
        return AppIcons.attachGallery;
      case 'file':
        return AppIcons.file;
      case 'contact':
        return AppIcons.attachContact;
      default:
        return null;
    }
  }

  String _body(BuildContext context) {
    if (message.type == 'image' && message.text.trim().isEmpty) {
      return context.l10n.photoWord;
    }
    return message.text;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final icon = _typeIcon();
    final avatarColor =
    message.chatColor == 0 ? p.accent : Color(message.chatColor);

    return Material(
      color: selected ? p.selectedTile : p.card,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: avatarColor,
                child: message.isGroup
                    ? const Icon(AppIcons.group, color: Colors.white)
                    : Text(
                  message.chatName.isNotEmpty
                      ? message.chatName[0].toUpperCase()
                      : '?',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // chat / group name + date
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            message.chatName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: p.textDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _date(context),
                          style: GoogleFonts.poppins(
                            color: p.textSoft,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    // who wrote it
                    Text(
                      _sender(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        color: p.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // the original was deleted: how long this star stays
                    if (message.originalDeleted) ...[
                      Text(
                        context.l10n.originalDeletedDaysLeft(message.daysLeft),
                        style: GoogleFonts.poppins(
                          color: AppColors.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    // the message
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (icon != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(icon, size: 16, color: p.textSoft),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            _body(context),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              color: p.bodyText,
                              fontSize: 14,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // selection mode: a tick circle. Otherwise: unstar button.
              SizedBox(
                width: 48,
                height: 48,
                child: selecting
                    ? Center(
                  child: Icon(
                    selected ? AppIcons.pickerOn : AppIcons.pickerOff,
                    color: selected ? p.accent : p.textSoft,
                  ),
                )
                    : IconButton(
                  tooltip: context.l10n.unstarMessage,
                  onPressed: onUnstar,
                  icon: const Icon(
                    AppIcons.unstarMessage,
                    color: AppColors.gold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}