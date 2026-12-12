// The month's helper bills as a PDF (English; Telugu and Hindi come next).
// Every number comes from [MonthExport], the same bills Reports shows.

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'month_export.dart';
import 'screens/bill_card.dart' show BillRow;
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

const _ink = PdfColor.fromInt(0xFF1F2A2E);
const _muted = PdfColor.fromInt(0xFF6B7478);
const _line = PdfColor.fromInt(0xFFE3E6E7);
const _green = PdfColor.fromInt(0xFF2E7D5B);
const _warn = PdfColor.fromInt(0xFFB5542C);
const _tile = PdfColor.fromInt(0xFFF4F6F6);

/// The PDF's bytes. [made] is the date printed under the title.
Future<List<int>> exportPdf(MonthExport e, PdfFonts fonts,
    {String lang = 'en',
    ExportOptions options = const ExportOptions(),
    required DateTime made}) async {
  String l(String k) => tr(lang, k);
  final monthName = '${monthNames[lang]![e.month.month - 1]} ${e.month.year}';
  final doc = pw.Document(
      title: l('exportHead').replaceAll('{m}', monthName), author: 'Homeroll');
  final theme = pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold);

  pw.Widget tile(String label, double v, PdfColor c) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          margin: const pw.EdgeInsets.symmetric(horizontal: 3),
          decoration: pw.BoxDecoration(
              color: _tile, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _muted)),
            pw.SizedBox(height: 3),
            pw.Text(rupees(v),
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: c)),
          ]),
        ),
      );

  pw.Widget helper(ExportHelper h) {
    final v = h.vendor;
    final work = exportWork(h, lang);
    final rows = <BillRow>[...exportLines(h, lang)];
    final b = h.bill;
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _line), borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(v.fullName(lang),
                  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
              pw.Text(
                  [billTitle(b, lang), if (work.isNotEmpty) work].join(' · '),
                  style: const pw.TextStyle(fontSize: 9, color: _muted)),
            ]),
          ),
          pw.Text(h.owed > 0 ? '${l('leftCol')} ${rupees(h.owed)}' : l('allPaid'),
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: h.owed > 0 ? _warn : _green)),
        ]),
        pw.SizedBox(height: 6),
        for (final r in rows)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5))),
            child: pw.Row(children: [
              pw.Expanded(child: pw.Text(r.label, style: const pw.TextStyle(fontSize: 9.5))),
              pw.Text(r.value,
                  style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: r.tone == 0 ? null : pw.FontWeight.bold)),
            ]),
          ),
        if (options.days || options.payments || options.contacts)
          ...exportDetailLines(h, lang, options).map((t) => pw.Padding(
                padding: const pw.EdgeInsets.only(top: 4),
                child: pw.Text(t, style: const pw.TextStyle(fontSize: 9, color: _muted)),
              )),
      ]),
    );
  }

  doc.addPage(pw.MultiPage(
    theme: theme,
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (c) => c.pageNumber == 1
        ? pw.SizedBox()
        : pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Text(l('exportHead').replaceAll('{m}', monthName),
                style: const pw.TextStyle(fontSize: 9, color: _muted))),
    footer: (c) => pw.Row(children: [
      pw.Text(l('madeWith'), style: const pw.TextStyle(fontSize: 8, color: _muted)),
      pw.Spacer(),
      pw.Text('${c.pageNumber} / ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: _muted)),
    ]),
    build: (c) => [
      pw.Text('HOMEROLL',
          style: pw.TextStyle(
              fontSize: 9, letterSpacing: 2, color: _green, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 4),
      pw.Text(l('exportHead').replaceAll('{m}', monthName),
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink)),
      pw.Text(
          l('exportMade').replaceAll(
              '{d}', '${made.day} ${monthNames[lang]![made.month - 1]} ${made.year}'),
          style: const pw.TextStyle(fontSize: 9, color: _muted)),
      pw.SizedBox(height: 14),
      pw.Row(children: [
        tile(l('exportBillTotal'), e.amount, _ink),
        tile(l('paidCol'), e.paid, _green),
        tile(l('leftCol'), e.owed, e.owed > 0 ? _warn : _green),
      ]),
      pw.SizedBox(height: 16),
      ...e.helpers.map(helper),
    ],
  ));
  return doc.save();
}
