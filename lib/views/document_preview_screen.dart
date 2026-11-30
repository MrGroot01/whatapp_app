import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/app_icons.dart';
import '../core/app_theme.dart';

// one picked document (before it is sent)
class PickedDoc {
  final String name;
  final String path;
  final int size;

  const PickedDoc({
    required this.name,
    required this.path,
    required this.size,
  });

  File get file => File(path);

  String get extension {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return 'FILE';
    return name.substring(dot + 1).toUpperCase();
  }

  String get sizeText {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(0)} kB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

// what the preview screen gives back when the user taps Send
class DocumentPreviewResult {
  final List<PickedDoc> files;
  final String caption;

  const DocumentPreviewResult({required this.files, required this.caption});
}

// Shown after picking documents, before they are sent (like WhatsApp):
// big preview, caption box, thumbnail strip with "+" and the send button.
class DocumentPreviewScreen extends StatefulWidget {
  final List<PickedDoc> files;
  final int maxBytes;

  const DocumentPreviewScreen({
    super.key,
    required this.files,
    required this.maxBytes,
  });

  @override
  State<DocumentPreviewScreen> createState() => _DocumentPreviewScreenState();
}

class _DocumentPreviewScreenState extends State<DocumentPreviewScreen> {
  late final List<PickedDoc> _files = List.of(widget.files);
  final TextEditingController _caption = TextEditingController();
  int _selected = 0;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  bool _tooLarge(PickedDoc d) => d.size > widget.maxBytes;

  bool get _anyTooLarge => _files.any(_tooLarge);

  String get _maxText =>
      '${(widget.maxBytes / (1024 * 1024)).toStringAsFixed(0)} MB';

  Future<void> _addMore() async {
    try {
      final res = await FilePicker.platform.pickFiles(allowMultiple: true);
      if (res == null) return;
      for (final f in res.files) {
        final path = f.path;
        if (path == null) continue;
        if (_files.any((d) => d.path == path)) continue;
        final size = await File(path).length();
        _files.add(PickedDoc(name: f.name, path: path, size: size));
      }
      if (!mounted) return;
      setState(() => _selected = _files.length - 1);
    } catch (e) {
      debugPrint('Add more documents failed: $e');
    }
  }

  void _remove(int index) {
    _files.removeAt(index);
    if (_files.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      if (_selected >= _files.length) _selected = _files.length - 1;
    });
  }

  void _send() {
    Navigator.pop(
      context,
      DocumentPreviewResult(files: List.of(_files), caption: _caption.text),
    );
  }

  Widget _thumb(int index) {
    final p = context.palette;
    final d = _files[index];
    final selected = index == _selected;

    return GestureDetector(
      onTap: () => setState(() => _selected = index),
      child: Container(
        width: 62,
        height: 62,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _tooLarge(d)
                ? AppColors.error
                : (selected ? AppColors.emerald : p.divider),
            width: selected ? 2.5 : 1,
          ),
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.file, color: p.accent, size: 26),
                  const SizedBox(height: 2),
                  Text(
                    d.extension.length > 5
                        ? d.extension.substring(0, 5)
                        : d.extension,
                    style: GoogleFonts.poppins(
                      color: p.textSoft,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: GestureDetector(
                onTap: () => _remove(index),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: p.textSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final current = _files[_selected];
    final currentTooLarge = _tooLarge(current);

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
          current.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: Column(
        children: [
          // BIG PREVIEW
          Expanded(
            child: Center(
              child: Container(
                width: 280,
                padding: const EdgeInsets.symmetric(vertical: 36),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.file, size: 72, color: p.accent),
                    const SizedBox(height: 16),
                    // TODO: move these texts into the ARB files
                    Text(
                      'No preview available',
                      style: GoogleFonts.poppins(
                        color: p.textSoft,
                        fontSize: 18,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${current.sizeText} · ${current.extension}',
                      style: GoogleFonts.poppins(
                        color: p.textSoft,
                        fontSize: 14,
                      ),
                    ),
                    if (currentTooLarge) ...[
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          'File is too large (maximum $_maxText)',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            color: AppColors.error,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // CAPTION BOX
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _caption,
              minLines: 1,
              maxLines: 3,
              cursorColor: p.accent,
              style: GoogleFonts.poppins(color: p.textDark, fontSize: 16),
              decoration: InputDecoration(
                hintText: 'Add a caption',
                hintStyle: GoogleFonts.poppins(
                  color: p.textSoft,
                  fontSize: 16,
                ),
                filled: true,
                fillColor: p.searchFill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: p.divider),

          // THUMBNAIL STRIP + "+" + SEND
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 66,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < _files.length; i++) _thumb(i),
                          GestureDetector(
                            onTap: _addMore,
                            child: Container(
                              width: 62,
                              height: 62,
                              decoration: BoxDecoration(
                                color: p.card,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: p.divider),
                              ),
                              child: Icon(Icons.add, color: p.textDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  CircleAvatar(
                    radius: 28,
                    backgroundColor:
                    _anyTooLarge ? p.buttonDisabled : AppColors.emerald,
                    child: IconButton(
                      onPressed: _anyTooLarge ? null : _send,
                      icon: const Icon(AppIcons.send, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}