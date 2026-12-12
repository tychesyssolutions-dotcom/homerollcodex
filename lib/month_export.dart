// The month's helper bills, for sharing (WhatsApp text, PDF, Excel). Every
// number comes from the same bills the app shows, so an export can never
// disagree with Reports.

import 'app_state.dart';
import 'billing.dart';
import 'models.dart';
import 'screens/bill_card.dart' show billRows, BillRow;
import 'screens/bill_screen.dart' show billTitle, datesText, dayText;
import 'strings.dart';
import 'theme.dart' show rupees, qtyText;

/// What to put in an export, as picked on the share sheet.
class ExportOptions {
  const ExportOptions(
      {this.days = true, this.payments = true, this.contacts = false});

  /// Each helper's absences and changed quantities.
  final bool days;

  /// Payments with their dates and how they were paid.
  final bool payments;

  /// Phone numbers and UPI IDs (off by default: shared files travel).
  final bool contacts;
}

/// One helper's bill in the export.
class ExportHelper {
  ExportHelper({
    required this.vendor,
    required this.bill,
    required this.amount,
    required this.paid,
    required this.owed,
    required this.payments,
    required this.previous,
  });

  final Vendor vendor;
  final MonthBill bill;

  /// The bill: earned plus extras.
  final double amount;

  /// Paid towards it (payments and paid on delivery).
  final double paid;

  /// Still owed now, earlier bills included (0 when paid ahead).
  final double owed;

  /// Payments for this bill, oldest first (extras are in [bill]).
  final List<Payment> payments;

  /// What was owed from earlier bills.
  final double previous;
}

class MonthExport {
  MonthExport(this.month, this.helpers, {this.household = ''});

  /// The household's name, printed on top ('' leaves it off).
  final String household;

  /// The calendar month shown on Reports.
  final DateTime month;
  final List<ExportHelper> helpers;

  double get amount => roundRupees(helpers.fold(0.0, (a, h) => a + h.amount));
  double get paid => roundRupees(helpers.fold(0.0, (a, h) => a + h.paid));
  double get owed => roundRupees(helpers.fold(0.0, (a, h) => a + h.owed));
}

/// The helper bills shown for calendar month [month] (the same bills, in
/// the same order, as Reports' month table).
MonthExport buildMonthExport(AppState s, DateTime month) {
  final out = <ExportHelper>[];
  for (final v in s.vendors) {
    final pm = s.periodMonthInView(v, month);
    final b = s.billFor(v, pm);
    final pays = s
        .paymentsFor(v, pm)
        .where((p) => p.kind != PaymentKind.extra)
        .toList()
      ..sort((a, c) => a.date.compareTo(c.date));
    final amount = b.gross + b.extrasTotal;
    if (amount <= 0 && pays.isEmpty) continue;
    final previous = s.previousBalanceFor(v, pm);
    final left = b.due + previous;
    out.add(ExportHelper(
      vendor: v,
      bill: b,
      amount: roundRupees(amount),
      paid: roundRupees(pays.fold(0.0, (a, p) => a + p.amount) + b.paidDaily),
      owed: left > 0.5 ? roundRupees(left) : 0,
      payments: pays,
      previous: previous,
    ));
  }
  return MonthExport(DateTime(month.year, month.month), out, household: s.homeName);
}

/// "28 days", "45 L", "42 pieces", or '' for a fixed amount.
String exportWork(ExportHelper h, String lang) {
  final v = h.vendor, b = h.bill;
  String l(String k) => tr(lang, k);
  return switch (v.kind) {
    VendorKind.staff => b.daysWorked == 1
        ? l('oneDay')
        : l('nDays').replaceAll('{n}', qtyText(b.daysWorked)),
    VendorKind.delivery => '${qtyText(b.units)} ${v.unitText(lang)}'.trim(),
    VendorKind.dhobi => '${qtyText(b.units)} ${l('pieces')}',
    VendorKind.fixed => '',
  };
}

/// The bill's own lines (salary, cuts, price × quantity…), as on its card.
List<BillRow> exportLines(ExportHelper h, String lang) =>
    billRows(h.bill, lang, previous: h.previous);

/// The month as a WhatsApp message: totals, then a line or two a helper.
String exportText(MonthExport e, String lang,
    {ExportOptions options = const ExportOptions()}) {
  String l(String k) => tr(lang, k);
  final lines = <String>[
    if (e.household.isNotEmpty) e.household,
    l('exportHead').replaceAll(
        '{m}', '${monthNames[lang]![e.month.month - 1]} ${e.month.year}'),
    l('exportTotals')
        .replaceAll('{b}', rupees(e.amount))
        .replaceAll('{p}', rupees(e.paid))
        .replaceAll('{o}', rupees(e.owed)),
    '',
  ];
  for (final h in e.helpers) {
    final v = h.vendor;
    final work = exportWork(h, lang);
    final period = v.billStartDay == 1 ? '' : ' (${billTitle(h.bill, lang)})';
    lines.add('${v.fullName(lang)}$period');
    lines.add([
      if (work.isNotEmpty) work,
      '${l('bill')[0].toUpperCase()}${l('bill').substring(1)} ${rupees(h.amount)}',
      '${l('paidCol')} ${rupees(h.paid)}',
      h.owed > 0 ? '${l('leftCol')} ${rupees(h.owed)}' : '✓ ${l('allPaid')}',
    ].join(' · '));
    lines.addAll(exportDetailLines(h, lang, options));
    lines.add('');
  }
  lines.add(l('madeWith'));
  return lines.join('\n');
}

/// Days off, changed quantities, payments and contacts, as [options] asks.
List<String> exportDetailLines(ExportHelper h, String lang, ExportOptions options) {
  String l(String k) => tr(lang, k);
  final v = h.vendor;
  final lines = <String>[];
    if (options.days) {
      final b = h.bill;
      if (b.skippedDates.isNotEmpty) {
        lines.add(
            '${l(v.kind == VendorKind.staff ? 'exportAbsent' : 'skippedOn')}: '
            '${datesText(b, lang, b.skippedDates)}');
      }
      if (v.kind == VendorKind.delivery && b.changedQtyDates.isNotEmpty) {
        lines.add(
            '${l('changedOn')}: ${b.changedQtyDates.entries.map((x) => '${dayText(b, lang, x.key)} (${qtyText(x.value)} ${v.unitText(lang)})'.trim()).join(', ')}');
      }
    }
    if (options.payments && h.payments.isNotEmpty) {
      lines.add(
          '${l('exportPaidOn')}: ${h.payments.map((p) => '${shortDate(lang, DateTime.parse(p.date))} ${rupees(p.amount)}${p.note.isEmpty ? '' : ' ${p.note}'}').join(', ')}');
    }
    if (options.contacts) {
      final c = [
        if (v.phone.isNotEmpty) v.phone,
        if (v.upiId.isNotEmpty) v.upiId
      ];
      if (c.isNotEmpty) lines.add(c.join(' · '));
    }
  return lines;
}
