import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../core/app_icons.dart';
import '../core/app_theme.dart';
import '../providers/composer_provider.dart';

// what the screen gives back when the user taps Schedule
class ScheduleResult {
  final String text;
  final File? imageFile;
  final String imageName;
  final File? docFile;
  final String docName;
  final DateTime when;

  const ScheduleResult({
    required this.text,
    required this.imageFile,
    required this.imageName,
    required this.docFile,
    required this.docName,
    required this.when,
  });
}

class ScheduleMessageScreen extends StatefulWidget {
  const ScheduleMessageScreen({super.key});

  @override
  State<ScheduleMessageScreen> createState() => _ScheduleMessageScreenState();
}

class _ScheduleMessageScreenState extends State<ScheduleMessageScreen> {
  // TODO: move these texts into the ARB files
  static const List<String> _templates = [
    '🎂 Birthday celebration',
    '🎉 Celebration',
    '💼 Meeting',
    '🙏 Reminder',
  ];

  static const List<String> _emojis = [
    '😀', '😁', '😂', '🤣', '😊', '😍', '😘', '😎',
    '🤔', '😅', '😢', '😭', '😡', '🥳', '😴', '🤗',
    '👍', '👎', '👏', '🙏', '💪', '🙌', '👋', '🤝',
    '❤️', '💔', '🔥', '✨', '🎉', '🎂', '🌹', '⭐',
    '🍕', '🍔', '☕', '🍎', '⚽', '🏏', '🎵', '📚',
    '💻', '📱', '🚗', '🏠', '🌞', '🌙', '🌧️', '✅',
  ];

  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ImagePicker _picker = ImagePicker();

  File? _imageFile;
  String _imageName = '';
  File? _docFile;
  String _docName = '';
  int _docSize = 0;

  bool _showEmoji = false;
  late DateTime _when;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now().add(const Duration(days: 1));
    _when = DateTime(t.year, t.month, t.day, 9, 0);
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _docTooLarge => _docSize > ComposerProvider.maxDocBytes;

  bool get _hasContent =>
      _text.text.trim().isNotEmpty || _imageFile != null || _docFile != null;

  bool get _timeValid =>
      _when.isAfter(DateTime.now().add(const Duration(minutes: 1)));

  bool get _canSchedule => _hasContent && _timeValid && !_docTooLarge;

  void _useTemplate(String t) {
    _text.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }

  void _toggleEmoji() {
    if (_showEmoji) {
      setState(() => _showEmoji = false);
      _focus.requestFocus();
    } else {
      _focus.unfocus();
      setState(() => _showEmoji = true);
    }
  }

  void _insertEmoji(String emoji) {
    final text = _text.text;
    final sel = _text.selection;
    final start = sel.start < 0 ? text.length : sel.start;
    final end = sel.end < 0 ? text.length : sel.end;
    _text.value = TextEditingValue(
      text: text.replaceRange(start, end, emoji),
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  Future<void> _pickImage() async {
    try {
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 35,
        maxWidth: 700,
        maxHeight: 700,
      );
      if (x == null || !mounted) return;
      setState(() {
        _imageFile = File(x.path);
        _imageName = x.name;
      });
    } catch (e) {
      debugPrint('Pick image failed: $e');
    }
  }

  Future<void> _pickDoc() async {
    try {
      final res = await FilePicker.platform.pickFiles();
      if (res == null || res.files.isEmpty) return;
      final f = res.files.single;
      final path = f.path;
      if (path == null) return;
      final size = await File(path).length();
      if (!mounted) return;
      setState(() {
        _docFile = File(path);
        _docName = f.name;
        _docSize = size;
      });
    } catch (e) {
      debugPrint('Pick document failed: $e');
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d == null) return;
    setState(() {
      _when = DateTime(d.year, d.month, d.day, _when.hour, _when.minute);
    });
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (t == null) return;
    setState(() {
      _when = DateTime(_when.year, _when.month, _when.day, t.hour, t.minute);
    });
  }

  void _schedule() {
    Navigator.pop(
      context,
      ScheduleResult(
        text: _text.text.trim(),
        imageFile: _imageFile,
        imageName: _imageName,
        docFile: _docFile,
        docName: _docName,
        when: _when,
      ),
    );
  }

  String _sizeText(int size) {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(0)} kB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _sectionTitle(String text) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          color: p.textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _attachButton(IconData icon, String label, VoidCallback onTap) {
    final p = context.palette;
    return Expanded(
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: p.accent),
        label: Text(
          label,
          style: GoogleFonts.poppins(color: p.accent, fontSize: 14),
        ),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: p.accent),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: AppColors.emerald,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(AppIcons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Schedule message', // TODO: ARB
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('Quick titles'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in _templates)
                        ActionChip(
                          label: Text(
                            t,
                            style: GoogleFonts.poppins(
                              color: p.textDark,
                              fontSize: 13,
                            ),
                          ),
                          backgroundColor: p.softGreen,
                          side: BorderSide.none,
                          onPressed: () => _useTemplate(t),
                        ),
                    ],
                  ),

                  _sectionTitle('Message'),
                  Container(
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _text,
                            focusNode: _focus,
                            minLines: 3,
                            maxLines: 6,
                            maxLength: 2000,
                            textCapitalization: TextCapitalization.sentences,
                            cursorColor: p.accent,
                            onTap: () {
                              if (_showEmoji) {
                                setState(() => _showEmoji = false);
                              }
                            },
                            style: GoogleFonts.poppins(
                              color: p.textDark,
                              fontSize: 16,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Type a title or message',
                              hintStyle: GoogleFonts.poppins(
                                color: p.textSoft,
                                fontSize: 16,
                              ),
                              counterText: '',
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.all(16),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: _toggleEmoji,
                          icon: Icon(
                            _showEmoji ? AppIcons.keyboard : AppIcons.emoji,
                            color: p.textSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_showEmoji)
                    Container(
                      height: 220,
                      margin: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: GridView.count(
                        crossAxisCount: 8,
                        padding: const EdgeInsets.all(8),
                        children: [
                          for (final e in _emojis)
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _insertEmoji(e),
                              child: Center(
                                child: Text(
                                  e,
                                  style: const TextStyle(fontSize: 26),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                  _sectionTitle('Attachments'),
                  Row(
                    children: [
                      _attachButton(Icons.image_outlined, 'Add photo', _pickImage),
                      const SizedBox(width: 12),
                      _attachButton(
                        Icons.insert_drive_file_outlined,
                        'Add document',
                        _pickDoc,
                      ),
                    ],
                  ),
                  if (_imageFile != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              _imageFile!,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _imageName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                color: p.textDark,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _imageFile = null;
                              _imageName = '';
                            }),
                            icon: Icon(AppIcons.close, color: p.textSoft),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_docFile != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: p.card,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 4),
                          Icon(AppIcons.file, color: p.accent, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _docName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    color: p.textDark,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  _docTooLarge
                                      ? 'Too large (maximum 3 MB)'
                                      : _sizeText(_docSize),
                                  style: GoogleFonts.poppins(
                                    color: _docTooLarge
                                        ? AppColors.error
                                        : p.textSoft,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _docFile = null;
                              _docName = '';
                              _docSize = 0;
                            }),
                            icon: Icon(AppIcons.close, color: p.textSoft),
                          ),
                        ],
                      ),
                    ),
                  ],

                  _sectionTitle('Send on'),
                  Container(
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: _pickDate,
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                DateFormat('EEE, d MMM y').format(_when),
                                style: GoogleFonts.poppins(
                                  color: p.textDark,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: _pickTime,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              DateFormat.jm().format(_when),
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
                  if (!_timeValid)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Pick a time at least 1 minute from now',
                        style: GoogleFonts.poppins(
                          color: AppColors.error,
                          fontSize: 13,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _canSchedule ? _schedule : null,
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
                    'Schedule', // TODO: ARB
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}