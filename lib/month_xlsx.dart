// The month's helper bills as an Excel file (.xlsx), written directly: an
// xlsx is a zip of a few XML files. Sheets: Summary (one row a helper, with
// totals), Bill lines, and, as the share sheet asks, Payments and Days.
// Amounts are real numbers, so the sheet can add them up itself.

import 'dart:convert';

import 'package:archive/archive.dart';

import 'month_export.dart';
import 'screens/bill_screen.dart' show billTitle, datesText;
import 'strings.dart';

/// A cell: a number (amount) or text.
typedef _Cell = Object?;

class _Sheet {
  _Sheet(this.name, this.widths);
  final String name;
  final List<double> widths;
  final rows = <List<_Cell>>[];

  /// Rows written in bold (headings and totals).
  final bold = <int>{};
  void head(List<_Cell> r) {
    bold.add(rows.length);
    rows.add(r);
  }
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Characters XML 1.0 does not allow.
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _col(int i) {
  var s = '';
  for (var n = i + 1; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

String _sheetXml(_Sheet sh) {
  final b = StringBuffer()
    ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" '
        'activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>');
  for (var i = 0; i < sh.widths.length; i++) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="${sh.widths[i]}" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');
  for (var r = 0; r < sh.rows.length; r++) {
    final bold = sh.bold.contains(r);
    b.write('<row r="${r + 1}">');
    final row = sh.rows[r];
    for (var c = 0; c < row.length; c++) {
      final v = row[c];
      if (v == null) continue;
      final ref = '${_col(c)}${r + 1}';
      if (v is num) {
        // Style 1: ₹ amount; 3: bold ₹ amount.
        b.write('<c r="$ref" s="${bold ? 3 : 1}"><v>$v</v></c>');
      } else {
        b.write('<c r="$ref" t="inlineStr"${bold ? ' s="2"' : ''}><is><t xml:space="preserve">'
            '${_esc('$v')}</t></is></c>');
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData></worksheet>');
  return b.toString();
}

const _styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="1"><numFmt numFmtId="164" formatCode="&quot;₹&quot;#,##,##0;-&quot;₹&quot;#,##,##0"/></numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
    '<fills count="2"><fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="4">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyNumberFormat="1"/>'
    '</cellXfs></styleSheet>';

/// Excel limits sheet names to 31 characters without []:*?/\.
String _sheetName(String s) {
  final t = s.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  return t.length > 31 ? t.substring(0, 31) : t;
}

/// The sheets, before they are zipped (tests read these).
List<({String name, List<List<Object?>> rows})> exportSheets(MonthExport e,
        {String lang = 'en', ExportOptions options = const ExportOptions()}) =>
    [
      for (final s in _sheets(e, lang, options)) (name: s.name, rows: s.rows),
    ];

List<_Sheet> _sheets(MonthExport e, String lang, ExportOptions options) {
  String l(String k) => tr(lang, k);
  String cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  final sum = _Sheet(_sheetName(l('xlSummary')), [24, 22, 14, 12, 12, 12, 22]);
  sum.head([
    l('xlHelper'), l('xlPeriod'), l('xlWork'), cap(l('bill')), l('paidCol'), l('leftCol'),
    if (options.contacts) l('incContacts'),
  ]);
  for (final h in e.helpers) {
    final v = h.vendor;
    sum.rows.add([
      v.fullName(lang),
      billTitle(h.bill, lang),
      exportWork(h, lang),
      h.amount,
      h.paid,
      h.owed,
      if (options.contacts)
        [if (v.phone.isNotEmpty) v.phone, if (v.upiId.isNotEmpty) v.upiId].join(' · '),
    ]);
  }
  sum.head([l('total'), null, null, e.amount, e.paid, e.owed]);
  sum.rows.add([]);
  if (e.household.isNotEmpty) sum.rows.add([e.household]);
  sum.rows.add([l('madeWith')]);

  final lines = _Sheet(_sheetName(l('xlLines')), [24, 40, 16]);
  lines.head([l('xlHelper'), l('xlLine'), l('xlAmount')]);
  for (final h in e.helpers) {
    for (final r in exportLines(h, lang)) {
      lines.rows.add([h.vendor.fullName(lang), r.label, r.value]);
    }
  }

  final out = [sum, lines];
  if (options.payments && e.helpers.any((h) => h.payments.isNotEmpty)) {
    final p = _Sheet(_sheetName(l('incPayments')), [24, 14, 12, 30]);
    p.head([l('xlHelper'), l('xlDate'), l('xlAmount'), l('xlNote')]);
    for (final h in e.helpers) {
      for (final x in h.payments) {
        p.rows.add([h.vendor.fullName(lang), x.date, x.amount, x.note]);
      }
    }
    out.add(p);
  }
  if (options.days) {
    final d = _Sheet(_sheetName(l('incDays')), [24, 50]);
    d.head([l('xlHelper'), l('incDays')]);
    for (final h in e.helpers) {
      if (h.bill.skippedDates.isNotEmpty) {
        d.rows.add([h.vendor.fullName(lang), datesText(h.bill, lang, h.bill.skippedDates)]);
      }
    }
    if (d.rows.length > 1) out.add(d);
  }
  return out;
}

/// The .xlsx file's bytes.
List<int> exportXlsx(MonthExport e,
    {String lang = 'en', ExportOptions options = const ExportOptions()}) {
  final sheets = _sheets(e, lang, options);
  final a = Archive();
  void put(String name, String xml) {
    final bytes = utf8.encode(xml);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  const ns = 'http://schemas.openxmlformats.org';
  put('[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="$ns/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
      '</Types>');
  put('_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="$ns/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$ns/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>');
  put('xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="$ns/spreadsheetml/2006/main" xmlns:r="$ns/officeDocument/2006/relationships"><sheets>'
      '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_esc(sheets[i].name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
      '</sheets></workbook>');
  put('xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="$ns/package/2006/relationships">'
      '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="rId${i + 1}" Type="$ns/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
      '<Relationship Id="rId${sheets.length + 1}" Type="$ns/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>');
  put('xl/styles.xml', _styles);
  for (var i = 0; i < sheets.length; i++) {
    put('xl/worksheets/sheet${i + 1}.xml', _sheetXml(sheets[i]));
  }
  return ZipEncoder().encode(a);
}
