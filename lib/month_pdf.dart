// The month's helper bills as a PDF. Every number comes from [MonthExport],
// the same bills Reports shows.
//
// English text is real PDF text. The pdf package cannot shape Telugu or
// Devanagari (conjuncts break apart and vowel signs land on the wrong side),
// so in Telugu and Hindi each piece of text is laid out by Flutter's own
// text engine, which shapes them correctly, and placed as a sharp image.

import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'month_export.dart';
import 'screens/bill_screen.dart' show billTitle;
import 'strings.dart';
import 'theme.dart' show rupees;

class PdfFonts {
  PdfFonts(this.regular, this.bold);
  final pw.Font regular, bold;
}

Future<PdfFonts> loadPdfFonts() async => PdfFonts(
      pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Regular.ttf')),
      pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSans-Bold.ttf')),
    );

const _ink = 0xFF1F2A2E;
const _muted = 0xFF6B7478;
const _green = 0xFF2E7D5B;
const _warn = 0xFFB5542C;
const _line = PdfColor.fromInt(0xFFE3E6E7);
const _tile = PdfColor.fromInt(0xFFF4F6F6);

/// Image pixels per PDF point for drawn text: sharp when printed.
const _scale = 4.0;

/// Draws one piece of text: PDF text in English, a Flutter-shaped image in
/// Telugu and Hindi.
class _Writer {
  _Writer(this.lang, this.fonts);
  final String lang;
  final PdfFonts fonts;

  bool get shaped => lang == 'te' || lang == 'hi';

  /// [width] wraps long text; without it the text keeps to one line.
  Future<pw.Widget> text(String s,
      {double size = 10,
      bool bold = false,
      int color = _ink,
      double? width,
      double spacing = 0,
      bool right = false}) async {
    if (!shaped) {
      final t = pw.Text(s,
          textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
              font: bold ? fonts.bold : fonts.regular,
              fontSize: size,
              letterSpacing: spacing,
              color: PdfColor.fromInt(color)));
      return width == null ? t : pw.SizedBox(width: width, child: t);
    }
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: lang == 'te' ? 'NotoSansTelugu' : 'NotoSansDevanagari',
          fontFamilyFallback: const ['NotoSans'],
          fontSize: size * _scale,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          letterSpacing: spacing * _scale,
          color: Color(color),
          height: 1.25,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: right ? TextAlign.right : TextAlign.left,
    )..layout(maxWidth: width == null ? double.infinity : width * _scale);
    final w = tp.width.ceil().clamp(1, 1 << 14), h = tp.height.ceil().clamp(1, 1 << 14);
    final rec = ui.PictureRecorder();
    tp.paint(Canvas(rec), Offset.zero);
    final img = await rec.endRecording().toImage(w, h);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    tp.dispose();
    return pw.Image(pw.MemoryImage(png!.buffer.asUint8List()),
        width: w / _scale, height: h / _scale);
  }
}

/// The PDF's bytes. [made] is the date printed under the title.
Future<List<int>> exportPdf(MonthExport e, PdfFonts fonts,
    {String lang = 'en',
    ExportOptions options = const ExportOptions(),
    required DateTime made}) async {
  String l(String k) => tr(lang, k);
  final w = _Writer(lang, fonts);
  final monthName = '${monthNames[lang]![e.month.month - 1]} ${e.month.year}';
  final title = l('exportHead').replaceAll('{m}', monthName);
  final doc = pw.Document(title: title, author: 'Homeroll');
  final theme = pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold);
  const page = PdfPageFormat.a4;
  const margin = 32.0;
  const inner = 595.28 - margin * 2; // A4 width less margins
  const cardText = inner - 22; // less card padding and border

  Future<pw.Widget> tile(String label, double v, int c) async => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          decoration:
              pw.BoxDecoration(color: _tile, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            await w.text(label, size: 9, color: _muted),
            pw.SizedBox(height: 3),
            await w.text(rupees(v), size: 16, bold: true, color: c),
          ]),
        ),
      );

  Future<pw.Widget> helper(ExportHelper h) async {
    final v = h.vendor;
    final work = exportWork(h, lang);
    final owed = h.owed > 0;
    final rows = <pw.Widget>[];
    for (final r in exportLines(h, lang)) {
      rows.add(pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              await w.text(r.label, size: 9.5, width: cardText - 110),
              await w.text(r.value, size: 9.5, bold: r.tone != 0),
            ]),
      ));
    }
    final details = <pw.Widget>[
      for (final t in exportDetailLines(h, lang, options))
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: await w.text(t, size: 9, color: _muted, width: cardText),
        ),
    ];
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            await w.text(v.fullName(lang), size: 12, bold: true, width: cardText - 130),
            await w.text([billTitle(h.bill, lang), if (work.isNotEmpty) work].join(' · '),
                size: 9, color: _muted, width: cardText - 130),
          ]),
          await w.text(owed ? '${l('leftCol')} ${rupees(h.owed)}' : l('allPaid'),
              size: 10, bold: true, color: owed ? _warn : _green),
        ]),
        pw.SizedBox(height: 6),
        ...rows,
        ...details,
      ]),
    );
  }

  // Drawn once, used on every page.
  final runningHead = await w.text(
      e.household.isEmpty ? title : '${e.household} · $title', size: 9, color: _muted, width: inner);
  final madeWith = await w.text(l('madeWith'), size: 8, color: _muted);

  final body = <pw.Widget>[
    await w.text('HOMEROLL', size: 9, bold: true, color: _green, spacing: 2),
    pw.SizedBox(height: 4),
    await w.text(title, size: 20, bold: true, width: inner),
    if (e.household.isNotEmpty)
      await w.text(e.household, size: 12, bold: true, color: _muted, width: inner),
    await w.text(
        l('exportMade').replaceAll(
            '{d}', '${made.day} ${monthNames[lang]![made.month - 1]} ${made.year}'),
        size: 9,
        color: _muted),
    pw.SizedBox(height: 14),
    pw.Row(children: [
      await tile(l('exportBillTotal'), e.amount, _ink),
      await tile(l('paidCol'), e.paid, _green),
      await tile(l('leftCol'), e.owed, e.owed > 0 ? _warn : _green),
    ]),
    pw.SizedBox(height: 16),
    for (final h in e.helpers) await helper(h),
  ];

  doc.addPage(pw.MultiPage(
    theme: theme,
    pageFormat: page,
    margin: const pw.EdgeInsets.all(margin),
    header: (c) => c.pageNumber == 1
        ? pw.SizedBox()
        : pw.Padding(padding: const pw.EdgeInsets.only(bottom: 8), child: runningHead),
    footer: (c) => pw.Row(children: [
      madeWith,
      pw.Spacer(),
      pw.Text('${c.pageNumber} / ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColor.fromInt(_muted))),
    ]),
    build: (c) => body,
  ));
  return doc.save();
}
