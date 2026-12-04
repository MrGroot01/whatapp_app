import 'package:flutter/material.dart';

// The icons used by the screens, in one place.
// To change an icon, change it here and every screen updates.
class AppIcons {
  AppIcons._();

  // ---------- FORM FIELDS ----------
  static const IconData email = Icons.email_outlined;
  static const IconData password = Icons.lock_outline;
  static const IconData confirmPassword = Icons.lock_reset;
  static const IconData person = Icons.person_outline;
  static const IconData phone = Icons.phone_outlined;
  static const IconData showPassword = Icons.visibility;
  static const IconData hidePassword = Icons.visibility_off;

  // ---------- START FLOW ----------
  static const IconData logo = Icons.chat_bubble_rounded;
  static const IconData perkPrivate = Icons.lock_rounded;
  static const IconData perkFast = Icons.bolt_rounded;
  static const IconData perkGroups = Icons.groups_rounded;
  static const IconData loginHeader = Icons.lock_rounded;
  static const IconData signupHeader = Icons.person_add_alt_1_rounded;
  static const IconData otpHeader = Icons.mark_email_read_rounded;
  static const IconData forgotHeader = Icons.lock_reset;
  static const IconData inboxHeader = Icons.mark_email_read_outlined;
  static const IconData sms = Icons.sms_rounded;

  // ---------- STATUS ----------
  static const IconData error = Icons.error_outline;
  static const IconData ruleDone = Icons.check_circle;
  static const IconData ruleTodo = Icons.radio_button_unchecked;

  // ---------- HOME ----------
  static const IconData back = Icons.arrow_back;
  static const IconData search = Icons.search;
  static const IconData close = Icons.close;
  static const IconData tasks = Icons.task_alt;
  static const IconData deleteChat = Icons.delete_outline;
  static const IconData archive = Icons.archive_outlined;
  static const IconData unarchive = Icons.unarchive_outlined;
  static const IconData newChat = Icons.add_comment;
  static const IconData group = Icons.group;
  static const IconData addGroup = Icons.group_add;
  static const IconData addContact = Icons.person_add_alt_1;
  static const IconData chatsTab = Icons.chat_bubble_outline;
  static const IconData chatsTabSelected = Icons.chat_bubble;
  static const IconData updatesTab = Icons.donut_large_outlined;
  static const IconData updatesTabSelected = Icons.donut_large;

  // message ticks and call lines in the chat list
  static const IconData tickSent = Icons.done;
  static const IconData tickDelivered = Icons.done_all;
  static const IconData videoCall = Icons.videocam;
  static const IconData missedCall = Icons.videocam_off;

  // ---------- SETTINGS ----------
  static const IconData camera = Icons.camera_alt;
  static const IconData logout = Icons.logout_rounded;
  static const IconData settingsAccount = Icons.vpn_key_outlined;
  static const IconData settingsPrivacy = Icons.lock_outline;
  static const IconData settingsChats = Icons.chat_outlined;
  static const IconData settingsNotifications = Icons.notifications_none;
  static const IconData settingsStorage = Icons.storage_outlined;
  static const IconData settingsLanguage = Icons.language;
  static const IconData settingsHelp = Icons.help_outline;

  // ---------- CHAT ----------
  // top bar
  static const IconData call = Icons.call;
  static const IconData more = Icons.more_vert;
  static const IconData groupInfo = Icons.group_outlined;
  static const IconData media = Icons.photo_library_outlined;
  static const IconData clearChat = Icons.delete_sweep;
  static const IconData arrowUp = Icons.keyboard_arrow_up;
  static const IconData arrowDown = Icons.keyboard_arrow_down;

  // input bar
  static const IconData emoji = Icons.emoji_emotions_outlined;
  static const IconData keyboard = Icons.keyboard_alt_outlined;
  static const IconData attach = Icons.attach_file;
  static const IconData mic = Icons.mic;
  static const IconData stop = Icons.stop;
  static const IconData send = Icons.send_rounded;
  static const IconData addEmoji = Icons.add;

  // attach menu
  static const IconData attachDocument = Icons.insert_drive_file;
  static const IconData attachGallery = Icons.photo;
  static const IconData attachContact = Icons.person;
  static const IconData attachLocation = Icons.location_on;

  // message options and bubbles
  static const IconData chatMessage = Icons.chat;
  static const IconData reply = Icons.reply;
  static const IconData forward = Icons.forward;
  static const IconData retry = Icons.refresh;
  static const IconData copy = Icons.copy_rounded;
  static const IconData deleteMessage = Icons.delete_outline;
  static const IconData file = Icons.insert_drive_file;
  static const IconData brokenImage = Icons.broken_image;
  static const IconData pending = Icons.schedule;
  static const IconData disappearing = Icons.timer_outlined;

  // language list
  static const IconData language = Icons.language;
  static const IconData selected = Icons.check_circle;
  static const IconData notSelected = Icons.circle_outlined;

  // starred messages
  static const IconData starMessage = Icons.star_border_rounded;
  static const IconData unstarMessage = Icons.star_rounded;
  static const IconData starredMessages = Icons.star_border_rounded;
  static const IconData starredBadge = Icons.star_rounded;


  // ---------- PROFILE ----------
  static const IconData locked = Icons.lock_outline;


  // ---------- ADD CONTACT ----------
  static const IconData info = Icons.info_outline;
  static const IconData found = Icons.check_circle;


  // ---------- MY TASKS ----------
  static const IconData addTask = Icons.add;
  static const IconData editTask = Icons.edit_outlined;
  static const IconData deleteTask = Icons.delete_outline;
  static const IconData dueDate = Icons.event;
  static const IconData reminder = Icons.notifications_none;
  static const IconData taskDone = Icons.check_circle;
  static const IconData taskDoneOutline = Icons.check_circle_outline;
  static const IconData taskWaiting = Icons.hourglass_empty;
  static const IconData taskWaitingTop = Icons.hourglass_top_rounded;


  // ---------- GROUP INFO ----------
  static const IconData removeMember = Icons.person_remove_outlined;
  static const IconData editGroupName = Icons.edit;
  static const IconData addMember = Icons.person_add;
  static const IconData chevronRight = Icons.chevron_right;
  static const IconData exitGroup = Icons.exit_to_app;


  // ---------- GROUP MEMBER PICKER ----------
  static const IconData pickerOn = Icons.check_circle;
  static const IconData pickerOff = Icons.radio_button_unchecked;
  static const IconData confirm = Icons.check;
  static const IconData next = Icons.arrow_forward;


  // ---------- UPDATES (STATUS) ----------
  static const IconData addStatusText = Icons.edit;
  static const IconData addStatusFab = Icons.add_circle_outline;


  static const IconData statusSend = Icons.send_rounded;
  static const IconData statusChangeColour = Icons.palette_outlined;


  // ---------- STATUS VIEWER ----------
  static const IconData deleteStatus = Icons.delete_outline;
  static const IconData viewedBy = Icons.remove_red_eye_outlined;


  // ---------- CONTACT INFO ----------
  static const IconData infoAudioCall = Icons.call_outlined;
  static const IconData infoVideoCall = Icons.videocam_outlined;
  static const IconData infoNotifications = Icons.notifications_outlined;
  static const IconData infoMediaVisibility = Icons.image_outlined;
  static const IconData infoClearChat = Icons.cleaning_services_outlined;
  static const IconData infoBlock = Icons.block;


  // ---------- CALL ----------
  static const IconData callMinimize = Icons.close_fullscreen;
  static const IconData callSpeaker = Icons.volume_up;
  static const IconData callVideoOn = Icons.videocam;
  static const IconData callVideoOff = Icons.videocam_off;
  static const IconData callMute = Icons.mic_off;
  static const IconData callFlip = Icons.flip_camera_android;
  static const IconData callMore = Icons.more_horiz;
  static const IconData callShare = Icons.ios_share;
  static const IconData callEnd = Icons.call_end;


  // ---------- CHAT MEDIA ----------
  static const IconData emptyDocs = Icons.insert_drive_file_outlined;
  static const IconData link = Icons.link;


  // ---------- CREATE TASK ----------
  static const IconData reminderOff = Icons.notifications_off_outlined;
  static const IconData reminderOn = Icons.notifications_active_outlined;
  static const IconData calendar = Icons.calendar_today_outlined;
}