import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/app_fonts.dart';
import '../models/message.dart';

class ChatExportService {
  static Future<pw.ThemeData> _loadTheme() async {
    Future<pw.Font> load(String path) async =>
        pw.Font.ttf(await rootBundle.load(path));

    final base = await load(AppFonts.pdfNotoSans);
    final bold = await load(AppFonts.pdfNotoSansBold);

    final fallback = <pw.Font>[
      await load(AppFonts.pdfEmoji),
      await load(AppFonts.pdfHindi),
      await load(AppFonts.pdfKannada),
      await load(AppFonts.pdfTamil),
      await load(AppFonts.pdfTelugu),
      await load(AppFonts.pdfMalayalam),
    ];

    return pw.ThemeData.withFont(
      base: base,
      bold: bold,
      fontFallback: fallback,
    );
  }

  static String _bodyOf(Message m, bool withMedia) {
    final caption = m.text.trim();

    if (m.type == 'image') {
      if (!withMedia) {
        return caption.isEmpty ? '<Media omitted>' : '<Media omitted> $caption';
      }
      return caption;
    }
    if (m.type == 'file') {
      if (!withMedia) return '<Media omitted>';
      final name = m.fileName.isNotEmpty ? m.fileName : m.text;
      return '$name (document attached)';
    }
    if (m.type == 'contact') {
      return 'Contact: ${m.contactName} ${m.contactCountryCode} ${m.contactPhone}';
    }
    if (m.pollOptions.isNotEmpty) {
      final options = m.pollOptions.map((o) => '  - $o').join('\n');
      return 'Poll: ${m.text}\n$options';
    }
    return m.text;
  }

  static pw.Widget _photoMissing() {
    return pw.Text(
      '<Photo not available>',
      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
    );
  }

  static pw.Widget? _photoOf(Message m) {
    if (m.type != 'image') return null;
    if (m.imageBase64.isEmpty) return _photoMissing();

    try {
      final bytes = base64Decode(m.imageBase64);
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Image(
          pw.MemoryImage(bytes),
          width: 200,
          fit: pw.BoxFit.contain,
        ),
      );
    } catch (_) {
      return _photoMissing();
    }
  }

  static Future<File> buildTextPdf({
    required String title,
    required String rangeLabel,
    required List<Message> messages,
    required String Function(Message) senderOf,
    bool withMedia = false,
  }) async {
    final doc = pw.Document();
    final theme = await _loadTheme();
    final dayFmt = DateFormat('d MMM y');
    final timeFmt = DateFormat('h:mm a');

    final widgets = <pw.Widget>[];
    String lastDay = '';

    for (final m in messages) {
      final day = dayFmt.format(m.time);
      if (day != lastDay) {
        lastDay = day;
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12, bottom: 6),
            child: pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey200,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Text(day, style: const pw.TextStyle(fontSize: 10)),
              ),
            ),
          ),
        );
      }

      final photo = withMedia ? _photoOf(m) : null;
      final body = _bodyOf(m, withMedia);

      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '${timeFmt.format(m.time)}  -  ${senderOf(m)}',
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey700,
                ),
              ),
              pw.SizedBox(height: 2),
              if (photo != null) photo,
              if (body.isNotEmpty)
                pw.Text(body, style: const pw.TextStyle(fontSize: 11)),
            ],
          ),
        ),
      );
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: theme,
        margin: const pw.EdgeInsets.all(32),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              title,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              rangeLabel,
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
            pw.Divider(),
          ],
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ),
        build: (context) => widgets,
      ),
    );

    final dir = await getTemporaryDirectory();
    final safeTitle = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}/$safeTitle.pdf');
    await file.writeAsBytes(await doc.save());
    return file;
  }
}