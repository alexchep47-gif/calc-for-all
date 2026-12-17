/// Export PNG / PDF avec filigrane « Powered by Calc for all ».
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

class ExportWatermark {
  static const text = 'Powered by Calc for all';

  /// Filigrane diagonal (45°), gris discret, répété.
  static void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: const Color(0xFF808080).withValues(alpha: 0.16),
          fontSize: math.max(14, math.min(size.width, size.height) * 0.05),
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-math.pi / 4);
    final span = size.width + size.height;
    for (var dy = -span; dy < span; dy += tp.height * 4) {
      for (var dx = -span; dx < span; dx += tp.width * 1.5) {
        tp.paint(canvas, Offset(dx - tp.width / 2, dy - tp.height / 2));
      }
    }
    canvas.restore();
  }

  static Future<pw.Font?> _font(String asset) async {
    try {
      return pw.Font.ttf(await rootBundle.load(asset));
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _pdfMark() => pw.FullPage(
        ignoreMargins: true,
        child: pw.Center(
          child: pw.Transform.rotate(
            angle: math.pi / 4,
            child: pw.Opacity(
              opacity: 0.12,
              child: pw.Text(text, style: const pw.TextStyle(fontSize: 40, color: PdfColors.grey700)),
            ),
          ),
        ),
      );

  /// Document PDF : titre, image éventuelle, sections (titre, lignes).
  static Future<Uint8List> buildPdf({
    required String title,
    Uint8List? image,
    List<(String, List<String>)> sections = const [],
  }) async {
    final regular = await _font('assets/DejaVuSans.ttf');
    final bold = await _font('assets/DejaVuSans-Bold.ttf');
    final theme = regular != null
        ? pw.ThemeData.withFont(base: regular, bold: bold ?? regular)
        : pw.ThemeData.base();
    final doc = pw.Document(title: title, creator: 'Calc for all');
    doc.addPage(pw.MultiPage(
      theme: theme,
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        theme: theme,
        buildBackground: (_) => _pdfMark(),
      ),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(text, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
          pw.Text('${ctx.pageNumber}/${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
        ],
      ),
      build: (ctx) => [
        pw.Text(title, style: const pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 12),
        if (image != null) pw.Image(pw.MemoryImage(image), fit: pw.BoxFit.contain, height: 420),
        for (final (h, lines) in sections) ...[
          pw.SizedBox(height: 14),
          pw.Text(h, style: const pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          for (final l in lines) pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 3),
            child: pw.Text(l, style: const pw.TextStyle(fontSize: 11)),
          ),
        ],
      ],
    ));
    return doc.save();
  }

  /// Dessine [painter] sur une image (avec filigrane) et renvoie le PNG.
  static Future<Uint8List> renderPng(void Function(Canvas, Size) painter, Size size,
      {double pixelRatio = 2}) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.scale(pixelRatio);
    painter(canvas, size);
    paint(canvas, size);
    final pic = rec.endRecording();
    final img = await pic.toImage((size.width * pixelRatio).round(), (size.height * pixelRatio).round());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return bd!.buffer.asUint8List();
  }

  static Future<void> sharePng(Uint8List bytes, String name) async {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'image/png', name: name)],
      fileNameOverrides: [name],
    ));
  }

  static Future<void> sharePdf(Uint8List bytes, String name) async {
    await Printing.sharePdf(bytes: bytes, filename: name);
  }
}
