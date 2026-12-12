import 'package:flutter/material.dart';

import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'splash_screen.dart' show HomerollIcon;
import 'bill_screen.dart' show billTitle, datesText;

/// One line of a bill. [tone]: 0 plain, -1 taken off, +1 added.
typedef BillRow = ({String label, String value, int tone});

/// The bill's lines in [lang]. Used by the bill screen and the shared card,
/// so both always show the same numbers.
List<BillRow> billRows(MonthBill b, String lang, {double previous = 0}) {
  String l(String k) => tr(lang, k);
  final v = b.vendor;
  final rows = <BillRow>[];
  void add(String label, String value, [int tone = 0]) =>
      rows.add((label: label, value: value, tone: tone));
  // When the price changed in this period, each part names its days.
  final multi = b.priceParts.length > 1;
  String span(PricePart p) => multi
      ? ' (${p.from.day == p.to.day && p.from.month == p.to.month ? shortDate(lang, p.from) : periodText(lang, p.from, p.to)})'
      : '';
  switch (v.kind) {
    case VendorKind.staff:
      if (multi) {
        for (final p in b.priceParts) {
          add('${l('salary')} ${rupees(p.price)}${span(p)}', rupees(roundRupees(p.amount)));
        }
      } else {
        add(l('salary'), rupees(b.priceParts.isEmpty ? v.salary : b.priceParts.first.price));
      }
      final leaveCut = roundRupees(b.deduction - b.unpaidLeaveCut);
      if (leaveCut > 0) {
        add('${l('leaves')}: ${l('leavesUsedFree').replaceAll('{n}', qtyText(b.absences)).replaceAll('{m}', qtyText(b.paidLeaves))}',
            '− ${rupees(leaveCut)}', -1);
      } else if (b.absences > 0) {
        add('${l('leaves')}: ${qtyText(b.absences)}', rupees(0));
      }
      if (b.unpaidLeaveDays > 0) {
        add('${l('unpaidLeave')}: ${qtyText(b.unpaidLeaveDays)}', '− ${rupees(b.unpaidLeaveCut)}',
            -1);
      }
      final full = b.priceParts.fold(0.0, (a, p) => a + p.amount);
      if (multi || roundRupees(full - b.deduction) != b.gross || b.daysCounted < b.period.days) {
        add(l('earned'), rupees(b.gross));
      }
      break;
    case VendorKind.dhobi when b.dhobiTypes.keys.any((k) => k.isNotEmpty):
      // One line per type of clothing: "3 Shirt × ₹10".
      for (final t in [...dhobiItemsFor(v), '']) {
        final x = b.dhobiTypes[t];
        if (x == null || x.$1 <= 0) continue;
        final label = dhobiItemTypes.contains(t) ? l('item_$t') : t;
        final name = t.isEmpty ? l('pieces') : '${dhobiItemPic(t)} $label';
        add('${qtyText(x.$1)} $name × ${rupees(x.$2)}', rupees(roundRupees(x.$1 * x.$2)));
      }
      break;
    case VendorKind.delivery:
    case VendorKind.dhobi:
      final unit = v.kind == VendorKind.dhobi
          ? l('pieces')
          : v.isVisit
              ? l('visitsWord')
              : v.unitText(lang);
      if (b.priceParts.isEmpty) add('0 $unit', rupees(0));
      for (final p in b.priceParts) {
        add('${qtyText(p.units)} $unit × ${rupees(p.price)}${span(p)}',
            rupees(roundRupees(p.amount)));
      }
      break;
    case VendorKind.fixed:
      add(l('monthlyAmount'), rupees(b.gross));
      break;
  }
  // One-off additions: bonus, extra items. Their note is the label.
  for (final e in b.extras) {
    add(e.note.isEmpty ? l('extraLabel') : e.note, '+ ${rupees(e.amount)}', 0);
  }
  if (b.paidDaily > 0) add(l('paidDaily'), '− ${rupees(b.paidDaily)}', 1);
  if (b.unpaidDates.isNotEmpty) {
    add('${l('notPaidDays')}: ${datesText(b, lang, b.unpaidDates)}', '');
  }
  if (b.advances > 0) add(l('advancesLabel'), '− ${rupees(b.advances)}', -1);
  if (b.settled > 0) add(l('paidLabel'), '− ${rupees(b.settled)}', 1);
  // Carried from earlier bills: unpaid adds, overpaid (credit) subtracts.
  if (previous > 0) add(l('previousDue'), '+ ${rupees(previous)}', -1);
  if (previous < 0) add(l('previousCredit'), '− ${rupees(-previous)}', 1);
  // An advance bigger than the bill: the rest comes off next month's.
  final total = roundRupees(b.due + previous);
  if (total < -0.5) add(l('carriedNext').replaceAll('{x}', rupees(-total)), '', 1);
  return rows;
}

/// The bill in plain words: how each line was worked out (shown in the
/// app; the shared picture stays short).
List<String> billExplain(MonthBill b, String lang,
    {double previous = 0, bool wholeRupees = false}) {
  String l(String k) => tr(lang, k);
  String f(String k, Map<String, String> v) {
    var s = l(k);
    v.forEach((a, x) => s = s.replaceAll('{$a}', x));
    return s;
  }

  final v = b.vendor;
  final out = <String>[];
  // "1 day" / "3 days" (half days too: "1.5 days").
  String nd(double n) => n == 1 ? l('oneDay') : l('nDays').replaceAll('{n}', qtyText(n));
  // The daily rate as the bill shows money (whole rupees when that's on).
  String rate(double x) => rupees(wholeRupees ? x.roundToDouble() : roundRupees(x));
  switch (v.kind) {
    case VendorKind.staff:
      // A day is salary ÷ 30 when agreed so, else ÷ the days in this bill.
      final days = v.dayBase == 30 ? 30 : b.period.days;
      for (final p in b.priceParts.isEmpty ? [null] : b.priceParts) {
        final salary = p?.price ?? v.salary;
        if (salary <= 0) continue;
        out.add(f('whySalary', {
          's': rupees(salary),
          'd': '$days',
          'x': rate(salary / days),
        }));
      }
      final perDay = (b.priceParts.isEmpty ? v.salary : b.priceParts.last.price) / days;
      if (b.absences > 0) {
        final covered = b.absences < b.paidLeaves ? b.absences : b.paidLeaves;
        final cut = b.absences - covered;
        out.add(cut > 0
            ? f('whyLeavesCut', {
                'nd': nd(b.absences),
                'p': qtyText(covered),
                'c': qtyText(cut),
                'x': rate(perDay),
              })
            : f('whyLeavesCovered', {'nd': nd(b.absences)}));
      }
      if (b.unpaidLeaveDays > 0) {
        out.add(f('whyUnpaid', {
          'nd': nd(b.unpaidLeaveDays),
          'n': qtyText(b.unpaidLeaveDays),
          'x': rate(perDay),
          't': rupees(b.unpaidLeaveCut),
        }));
      }
    case VendorKind.delivery:
      final unit = v.isVisit ? l('visitsWord') : v.unitText(lang);
      for (final p in b.priceParts) {
        out.add(f('whyDelivery', {
          'q': qtyText(p.units),
          'u': unit,
          'p': rupees(p.price),
          'x': rupees(roundRupees(p.amount)),
        }));
      }
    case VendorKind.dhobi:
      out.add(f('whyDhobi', {'n': qtyText(b.units)}));
    case VendorKind.fixed:
      out.add(l('whyFixed'));
  }
  for (final e in b.extras) {
    out.add(
        f('whyExtra', {'what': e.note.isEmpty ? l('extraLabel') : e.note, 'x': rupees(e.amount)}));
  }
  if (b.paidDaily > 0) out.add(f('whyPaidDaily', {'x': rupees(b.paidDaily)}));
  if (b.advances > 0) out.add(f('whyAdvance', {'x': rupees(b.advances)}));
  if (b.settled > 0) out.add(f('whySettled', {'x': rupees(b.settled)}));
  if (previous > 0) out.add(f('whyPrevious', {'x': rupees(previous)}));
  if (previous < 0) out.add(f('whyCredit', {'x': rupees(-previous)}));
  final total = roundRupees(b.due + previous);
  if (total < -0.5) out.add(f('whyCarried', {'x': rupees(-total)}));
  return out;
}

/// A bill designed to be shared as a picture (WhatsApp etc.). Fixed width so
/// the image looks the same on every phone; always light colours.
class BillCard extends StatelessWidget {
  const BillCard({super.key, required this.bill, required this.lang, this.previous = 0});
  final MonthBill bill;
  final String lang;

  /// Balance carried from earlier bills (+ unpaid, − credit).
  final double previous;

  static const width = 360.0;

  @override
  Widget build(BuildContext context) {
    String l(String k) => tr(lang, k);
    final family = fontFor(lang);
    const fallback = ['NotoSans', 'NotoSansTelugu', 'NotoSansDevanagari'];
    TextStyle t(double size,
            {FontWeight w = FontWeight.w400, Color c = LightColors.ink, String? f}) =>
        TextStyle(
            fontFamily: f ?? family,
            fontFamilyFallback: fallback,
            fontSize: size,
            fontWeight: w,
            color: c,
            height: lang == 'en' ? 1.3 : 1.5,
            decoration: TextDecoration.none);
    final total = roundRupees(bill.due + previous);
    final due = total < 0 ? 0.0 : total;
    final paid = total <= 0 && (bill.gross > 0 || previous != 0);
    final skipped =
        bill.vendor.kind == VendorKind.delivery ? bill.skippedDates : const <DateTime>[];

    // MediaQuery with text scale 1, so "large text" doesn't stretch the image.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
        width: width,
        color: LightColors.ground,
        padding: const EdgeInsets.all(14),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: LightColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header band
              Container(
                color: LightColors.primary,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFFFE9D2), width: 1.2),
                          ),
                          child: const HomerollIcon(size: 20),
                        ),
                        const SizedBox(width: 6),
                        Text(tr(lang, 'appName'),
                            style: t(12, w: FontWeight.w600, c: const Color(0xFFFFE9D2))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(bill.vendor.fullName(lang),
                        style: t(22, w: FontWeight.w700, c: Colors.white)),
                    Text('${billTitle(bill, lang)} · ${l('bill')}',
                        style: t(13, c: const Color(0xFFFFE9D2))),
                  ],
                ),
              ),
              // Amount
              Container(
                color: LightColors.cream,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l('toPay'), style: t(13, c: LightColors.muted)),
                          Text(rupees(due),
                              style: t(34,
                                  w: FontWeight.w700,
                                  f: amountFont,
                                  c: paid ? LightColors.success : LightColors.primary)),
                        ],
                      ),
                    ),
                    if (paid)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: LightColors.success, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('${l('paid')} ✓',
                            style: t(14, w: FontWeight.w700, c: LightColors.success)),
                      ),
                  ],
                ),
              ),
              // Lines
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
                child: Column(
                  children: [
                    for (final r in billRows(bill, lang, previous: previous))
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: const BoxDecoration(
                            border: Border(bottom: BorderSide(color: LightColors.divider))),
                        child: Row(
                          children: [
                            Expanded(child: Text(r.label, style: t(14))),
                            const SizedBox(width: 8),
                            Text(r.value,
                                style: t(14,
                                    w: FontWeight.w600,
                                    f: amountFont,
                                    c: r.tone < 0
                                        ? LightColors.warn
                                        : r.tone > 0
                                            ? LightColors.success
                                            : LightColors.ink)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (skipped.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l('skippedOn'), style: t(12, c: LightColors.muted)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final d in skipped)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: LightColors.softRed,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(datesText(bill, lang, [d]),
                                  style: t(12, c: LightColors.warn, f: amountFont)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Text(l('sentWith'),
                    textAlign: TextAlign.center, style: t(11, c: LightColors.muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
