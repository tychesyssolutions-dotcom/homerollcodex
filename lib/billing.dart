// Pure billing logic: no Flutter, no database. Easy to unit test.
//
// Key rule ("as usual" default): a day with no entry counts as a normal day.
// Deliveries arrive with the usual quantity; staff are present, except on
// their weekly off. Users only record exceptions.

import 'models.dart';

/// One bill period for a helper: [start] to [end], both inclusive.
/// A period is named by the month it starts in ([year], [month]).
class BillPeriod {
  BillPeriod(int startDay, this.year, this.month)
      : start = DateTime(year, month, startDay),
        // Day 0 of a month is the last day of the month before, so a start
        // day of 1 ends on the last day of the same month.
        end = DateTime(year, month + 1, startDay - 1);

  final int year;
  final int month;
  final DateTime start;
  final DateTime end;

  /// Number of days, counted in UTC so clock changes can't skew it.
  int get days =>
      DateTime.utc(end.year, end.month, end.day)
          .difference(DateTime.utc(start.year, start.month, start.day))
          .inDays +
      1;

  /// yyyy-MM of the start month: the key payments are stored under.
  String get key => ym(start);

  bool contains(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }
}

BillPeriod periodFor(Vendor v, int year, int month) =>
    BillPeriod(v.billStartDay, year, month);

/// Days of [p] the helper is with the household: from their start date to
/// their last day. A whole bill is [BillPeriod.days].
int activeDays(Vendor v, BillPeriod p) {
  var a = p.start, b = p.end;
  final start = _parse(v.startDate);
  if (start.isAfter(a)) a = start;
  if (v.endDate.isNotEmpty) {
    final end = _parse(v.endDate);
    if (end.isBefore(b)) b = end;
  }
  if (b.isBefore(a)) return 0;
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays + 1;
}

/// Paid leaves for the bill [p]: the monthly number, or for a part month
/// (joined or left in it) their share, to the nearest half day.
double paidLeavesIn(Vendor v, BillPeriod p) {
  final active = activeDays(v, p);
  if (active >= p.days) return v.paidLeaves.toDouble();
  return (v.paidLeaves * active / p.days * 2).round() / 2;
}

/// Fixed amount for the bill [p] at [price]: the whole amount, or for a
/// part month (started or stopped in it) the share for those days.
double fixedAmountIn(Vendor v, BillPeriod p, double price) {
  final active = activeDays(v, p);
  return active >= p.days ? price : price * active / p.days;
}

/// What one staff day is worth, earned and cut: the salary ÷ the days in
/// the bill. With "÷ 30" ([Vendor.dayBase]) an absence cuts salary ÷ 30, and
/// the days present make up the rest, so a full month is still the salary.
({double earn, double cut}) staffDay(Vendor v, DateTime day, BillPeriod p) {
  final price = priceOn(v, day);
  final earn = price / p.days;
  return (earn: earn, cut: v.dayBase == 30 ? price / 30 : earn);
}

/// The month (first of month) of the period that contains [date].
DateTime periodMonthOf(Vendor v, DateTime date) => date.day >= v.billStartDay
    ? DateTime(date.year, date.month)
    : DateTime(date.year, date.month - 1);

/// What a day looks like after applying entries and defaults.
class DayView {
  final DateTime date;
  final DayStatus status;
  final double qty;
  final bool recorded; // true if the user saved an entry for this day
  final bool weeklyOff;
  final String note;

  /// Paid-on-delivery helpers: this day was not paid on the spot.
  final bool unpaid;

  const DayView({
    required this.date,
    required this.status,
    required this.qty,
    required this.recorded,
    this.weeklyOff = false,
    this.note = '',
    this.unpaid = false,
  });
}

class MonthBill {
  final Vendor vendor;
  final int year;
  final int month;

  /// The bill period (start day to the day before it next month).
  final BillPeriod period;

  /// Days of this period that were counted (from start date up to the cut-off).
  final int daysCounted;

  /// Delivery: total units. Dhobi: pieces given.
  final double units;

  /// Delivery: days with a delivery. Staff: days present (half day = 0.5).
  final double daysWorked;

  /// Staff: absences (half day = 0.5), and the part beyond paid leaves.
  final double absences;
  final double unpaidAbsences;

  /// Staff: paid leaves for this bill (a share of them for a part month).
  final double paidLeaves;

  /// Staff: days marked "unpaid leave" (always cut, apart from [absences]).
  final double unpaidLeaveDays;

  /// The part of [deduction] that is for unpaid leave.
  final double unpaidLeaveCut;

  /// Amount earned before advances and payments.
  final double gross;

  /// Salary deducted for unpaid absences (already removed from [gross]).
  final double deduction;

  final double advances;
  final double settled;

  /// Dhobi: pieces returned this month.
  final double returned;

  /// Dates the user marked as skipped (for the bill message), in order.
  final List<DateTime> skippedDates;

  /// Dates with a different quantity than usual: date -> qty.
  final Map<DateTime, double> changedQtyDates;

  /// One part per price in this period, oldest first. A single part when
  /// the price didn't change. Staff: units = days counted, amount before
  /// leave deductions.
  final List<PricePart> priceParts;

  /// Paid-on-delivery helpers: what was paid on the spot this period.
  final double paidDaily;

  /// Paid-on-delivery helpers: days marked "not paid yet".
  final List<DateTime> unpaidDates;

  /// One-off amounts added to this bill (bonus, extra items), with notes.
  final List<({String note, double amount})> extras;

  /// Dhobi: type → (pieces, price each). '' = pieces given without a type.
  final Map<String, (double, double)> dhobiTypes;

  double get extrasTotal => extras.fold(0.0, (a, e) => a + e.amount);

  /// Day-of-month numbers of [skippedDates].
  List<int> get skippedDays => [for (final d in skippedDates) d.day];

  /// [changedQtyDates] keyed by day of month.
  Map<int, double> get changedQtyDays =>
      {for (final e in changedQtyDates.entries) e.key.day: e.value};

  const MonthBill({
    required this.vendor,
    required this.year,
    required this.month,
    required this.period,
    required this.daysCounted,
    required this.units,
    required this.daysWorked,
    required this.absences,
    required this.unpaidAbsences,
    required this.gross,
    required this.deduction,
    required this.advances,
    required this.settled,
    required this.returned,
    required this.skippedDates,
    required this.changedQtyDates,
    this.priceParts = const [],
    this.paidDaily = 0,
    this.unpaidDates = const [],
    this.extras = const [],
    this.dhobiTypes = const {},
    this.unpaidLeaveDays = 0,
    this.unpaidLeaveCut = 0,
    this.paidLeaves = 0,
  });

  /// Still to pay for this period.
  double get due =>
      roundRupees(gross + extrasTotal - advances - settled - paidDaily);

  bool get isPaid => due <= 0 && gross + extrasTotal > 0;
}

/// A stretch of a bill at one price.
class PricePart {
  const PricePart(this.price, this.units, this.amount, this.from, this.to);
  final double price;
  final double units;
  final double amount;
  final DateTime from;
  final DateTime to;
}

/// Groups priced items (date, price, units, amount) into consecutive parts.
List<PricePart> _parts(List<(DateTime, double, double, double)> items) {
  final out = <PricePart>[];
  for (final (date, price, units, amount) in items) {
    if (out.isNotEmpty && out.last.price == price) {
      final p = out.removeLast();
      out.add(PricePart(price, p.units + units, p.amount + amount, p.from, date));
    } else {
      out.add(PricePart(price, units, amount, date, date));
    }
  }
  return out;
}

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

double roundRupees(double v) => (v * 100).roundToDouble() / 100;

DateTime _parse(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Builds the day-by-day view for [vendor] in the bill period that starts in
/// ([year], [month]), using [entries] (any order, any vendor; others are
/// ignored). Days after [upTo] are not included.
List<DayView> buildDays({
  required Vendor vendor,
  required int year,
  required int month,
  required List<DayEntry> entries,
  required DateTime upTo,
}) {
  final period = periodFor(vendor, year, month);
  vendor = vendor.termsFor(period.start); // as they were for this bill
  final start = _parse(vendor.startDate);
  final cutoff = DateTime(upTo.year, upTo.month, upTo.day);
  final byDate = <String, DayEntry>{};
  for (final e in entries) {
    if (e.vendorId != vendor.id) continue;
    // Dhobi can have several entries a day; they are summed in the bill,
    // not shown as a single day status.
    if (vendor.kind == VendorKind.dhobi) continue;
    byDate[e.date] = e;
  }

  final days = <DayView>[];
  for (var i = 0; i < period.days; i++) {
    final date = DateTime(period.start.year, period.start.month, period.start.day + i);
    if (date.isBefore(start) || date.isAfter(cutoff)) continue;
    if (!vendor.worksOn(date)) continue; // after their last day
    final e = byDate[ymd(date)];
    final isOff = (vendor.kind == VendorKind.staff || vendor.kind == VendorKind.delivery) &&
        vendor.isOffDay(date);

    if (e != null) {
      // A weekly off can't be an absence: that would cut salary for a day
      // they were never meant to come.
      final status = isOff &&
              (e.status == DayStatus.skipped || e.status == DayStatus.halfDay)
          ? DayStatus.holiday
          : e.status;
      days.add(DayView(
        date: date,
        status: status,
        qty: status == DayStatus.came ? e.qty : 0,
        recorded: true,
        weeklyOff: isOff,
        note: e.note,
        unpaid: e.unpaid,
      ));
    } else if (isOff) {
      days.add(DayView(
        date: date,
        status: DayStatus.holiday,
        qty: 0,
        recorded: false,
        weeklyOff: true,
      ));
    } else if (vendor.isVisit && vendor.workDays == 0 && vendor.weeklyOff == 0) {
      // On-demand per-visit helpers (e.g. Car wash) only count visits marked "Came".
      days.add(DayView(
        date: date,
        status: DayStatus.skipped,
        qty: 0,
        recorded: false,
      ));
    } else {
      days.add(DayView(
        date: date,
        status: DayStatus.came,
        qty: vendor.qtyOn(date),
        recorded: false,
      ));
    }
  }
  return days;
}

MonthBill computeBill({
  required Vendor vendor,
  required int year,
  required int month,
  required List<DayEntry> entries,
  required List<Payment> payments,
  required DateTime upTo,
  bool wholeRupees = false,
}) {
  // Households pay in whole rupees: with [wholeRupees], every amount on the
  // bill is rounded to the nearest rupee (₹4,833.33 → ₹4,833).
  double money(double v) =>
      wholeRupees ? v.roundToDouble() : roundRupees(v);
  final period = periodFor(vendor, year, month);
  vendor = vendor.termsFor(period.start); // as they were for this bill
  final monthKey = period.key;
  double advances = 0, settled = 0;
  final extras = <({String note, double amount})>[];
  for (final p in payments) {
    if (p.vendorId != vendor.id || p.month != monthKey) continue;
    switch (p.kind) {
      case PaymentKind.advance:
        advances += p.amount;
      case PaymentKind.settlement:
        settled += p.amount;
      case PaymentKind.extra:
        extras.add((note: p.note, amount: p.amount));
    }
  }

  final days = buildDays(
      vendor: vendor, year: year, month: month, entries: entries, upTo: upTo);
  final leavesAllowed = paidLeavesIn(vendor, period);
  final skipped = <DateTime>[];
  final changed = <DateTime, double>{};
  final priced = <(DateTime, double, double, double)>[]; // date, price, units, amount
  final unpaidDates = <DateTime>[];
  double paidDaily = 0;

  double units = 0, worked = 0, absences = 0, returned = 0, unpaidLeaves = 0, unpaidCut = 0;
  // Dhobi: pieces and price per type of clothing ('' = no type given).
  final dhobiTypes = <String, (double, double)>{};
  double gross = 0, deduction = 0, unpaid = 0;

  // Paid-on-delivery helpers: a day's amount counts as paid unless the day
  // is marked "not paid yet".
  void daily(DateTime date, double amount, bool notPaid) {
    if (!vendor.paysDaily || amount <= 0) return;
    if (notPaid) {
      unpaidDates.add(date);
    } else {
      paidDaily += amount;
    }
  }

  switch (vendor.kind) {
    case VendorKind.delivery:
      for (final d in days) {
        if (d.status == DayStatus.came) {
          final price = priceOn(vendor, d.date);
          final amount = d.qty * price;
          units += d.qty;
          worked += 1;
          gross += amount;
          priced.add((d.date, price, d.qty, amount));
          daily(d.date, amount, d.unpaid);
          if (d.recorded && d.qty != vendor.qtyOn(d.date)) {
            changed[d.date] = d.qty;
          }
        } else {
          skipped.add(d.date);
        }
      }
      break;

    case VendorKind.staff:
      // Daily rate = that day's salary ÷ days in this bill period. Paid
      // leaves cover the earliest absences first.
      var paidLeft = leavesAllowed;
      for (final d in days) {
        final day = staffDay(vendor, d.date, period);
        double share = 1;
        switch (d.status) {
          case DayStatus.came:
            worked += 1;
            break;
          case DayStatus.halfDay:
            worked += 0.5;
            absences += 0.5;
            final covered = paidLeft < 0.5 ? paidLeft : 0.5;
            paidLeft -= covered;
            share = 0.5 + covered;
            break;
          case DayStatus.skipped:
            absences += 1;
            skipped.add(d.date);
            final covered = paidLeft < 1 ? paidLeft : 1.0;
            paidLeft -= covered;
            share = covered;
            break;
          case DayStatus.unpaidLeave:
            // Agreed unpaid: always cut, paid leaves stay for other days.
            unpaidLeaves += 1;
            unpaidCut += day.cut;
            skipped.add(d.date);
            share = 0;
            break;
          case DayStatus.paidLeave:
          case DayStatus.holiday:
          case DayStatus.given:
          case DayStatus.returned:
            break;
        }
        final earned = day.earn - day.cut * (1 - share);
        deduction += day.cut * (1 - share);
        gross += earned;
        priced.add((d.date, priceOn(vendor, d.date), 1, day.earn));
        daily(d.date, earned, d.unpaid);
      }
      if (gross < 0) gross = 0; // ÷ 30 in a 31-day month, absent throughout
      unpaid = absences - leavesAllowed;
      if (unpaid < 0) unpaid = 0;
      unpaid += unpaidLeaves;
      break;

    case VendorKind.fixed:
      // Fixed amount at the price on the first counted day of the period.
      if (days.isNotEmpty) {
        final price = priceOn(vendor, days.first.date);
        gross = fixedAmountIn(vendor, period, price);
        priced.add((days.first.date, price, 1, gross));
      }
      break;

    case VendorKind.dhobi:
      final start = _parse(vendor.startDate);
      final cutoff = DateTime(upTo.year, upTo.month, upTo.day);
      final sorted = entries.where((e) => e.vendorId == vendor.id).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      for (final e in sorted) {
        final date = _parse(e.date);
        if (!period.contains(date) ||
            date.isBefore(start) ||
            date.isAfter(cutoff) ||
            !vendor.worksOn(date)) {
          continue;
        }
        if (e.status == DayStatus.given) {
          final amount = dhobiEntryAmount(vendor, e, date);
          units += e.qty;
          gross += amount;
          if (e.items.isEmpty) {
            final price = e.itemPrices[''] ?? priceOn(vendor, date);
            priced.add((date, price, e.qty, amount));
            dhobiTypes.update('', (x) => (x.$1 + e.qty, price), ifAbsent: () => (e.qty, price));
          } else {
            for (final t in e.items.entries) {
              final r = e.itemPrices[t.key] ?? dhobiRate(vendor, t.key, date);
              dhobiTypes.update(t.key, (x) => (x.$1 + t.value, r), ifAbsent: () => (t.value, r));
            }
          }
          daily(date, amount, e.unpaid);
        }
        if (e.status == DayStatus.returned) returned += e.qty;
      }
      break;
  }

  return MonthBill(
    vendor: vendor,
    year: year,
    month: month,
    period: period,
    daysCounted: days.length,
    units: units,
    daysWorked: worked,
    absences: absences,
    unpaidAbsences: unpaid,
    unpaidLeaveDays: unpaidLeaves,
    paidLeaves: leavesAllowed,
    unpaidLeaveCut: money(unpaidCut),
    gross: money(gross),
    deduction: money(deduction),
    advances: advances,
    settled: settled,
    returned: returned,
    skippedDates: skipped,
    changedQtyDates: changed,
    priceParts: [
      for (final p in _parts(priced))
        PricePart(p.price, p.units, money(p.amount), p.from, p.to)
    ],
    paidDaily: money(paidDaily),
    extras: extras,
    dhobiTypes: dhobiTypes,
    unpaidDates: unpaidDates,
  );
}

/// Dhobi pieces given but not yet returned, across all time.
double dhobiPending(Vendor vendor, List<DayEntry> allEntries) {
  double pending = 0;
  for (final e in allEntries) {
    if (e.vendorId != vendor.id) continue;
    if (e.status == DayStatus.given) pending += e.qty;
    if (e.status == DayStatus.returned) pending -= e.qty;
  }
  return pending < 0 ? 0 : pending;
}

/// One helper on one day, for the calendar.
class DayItem {
  final int day;

  /// Status for delivery/staff. Null for fixed and dhobi.
  final DayStatus? status;

  /// Delivery: units. Dhobi: pieces given.
  final double qty;

  /// Dhobi: pieces returned.
  final double returned;

  /// What this day adds to the bill. The days of a month add up to
  /// [MonthBill.gross].
  final double amount;

  /// True when the day differs from "as usual" (skip, leave, extra qty,
  /// dhobi activity). The calendar shows a dot for these.
  final bool unusual;

  /// Paid on delivery: the part of [amount] paid on the spot that day (not
  /// marked "not paid yet"). 0 for helpers paid at the end of the bill.
  final double paidOnSpot;

  const DayItem({
    required this.day,
    required this.status,
    required this.qty,
    required this.amount,
    required this.unusual,
    this.returned = 0,
    this.paidOnSpot = 0,
  });
}

/// Day-by-day amounts for [vendor] in the bill period that starts in
/// ([year], [month]), keyed by date. Only counted days (from the start date up
/// to [upTo]) are included, except dhobi, which only has days with activity.
/// The days of a period add up to that period's [MonthBill.gross].
///
/// Staff: paid leaves cover the earliest absences in the period first.
Map<DateTime, DayItem> periodDayItems({
  required Vendor vendor,
  required int year,
  required int month,
  required List<DayEntry> entries,
  required DateTime upTo,
}) {
  final period = periodFor(vendor, year, month);
  vendor = vendor.termsFor(period.start); // as they were for this bill
  final out = <DateTime, DayItem>{};
  List<DayView> days() => buildDays(
      vendor: vendor, year: year, month: month, entries: entries, upTo: upTo);
  switch (vendor.kind) {
    case VendorKind.delivery:
      for (final d in days()) {
        final came = d.status == DayStatus.came;
        out[d.date] = DayItem(
          day: d.date.day,
          status: d.status,
          qty: came ? d.qty : 0,
          amount: came ? d.qty * priceOn(vendor, d.date) : 0,
          unusual: d.recorded && (!came || d.qty != vendor.qtyOn(d.date)),
          paidOnSpot: came && vendor.paysDaily && !d.unpaid ? d.qty * priceOn(vendor, d.date) : 0,
        );
      }
      break;

    case VendorKind.staff:
      var paidLeft = paidLeavesIn(vendor, period);
      for (final d in days()) {
        final day = staffDay(vendor, d.date, period);
        double share; // fraction of the daily rate earned
        switch (d.status) {
          case DayStatus.skipped:
            final covered = paidLeft < 1 ? paidLeft : 1.0;
            paidLeft -= covered;
            share = covered;
            break;
          case DayStatus.halfDay:
            final covered = paidLeft < 0.5 ? paidLeft : 0.5;
            paidLeft -= covered;
            share = 0.5 + covered;
            break;
          case DayStatus.unpaidLeave:
            share = 0;
            break;
          default:
            share = 1;
        }
        out[d.date] = DayItem(
          day: d.date.day,
          status: d.status,
          qty: 0,
          amount: day.earn - day.cut * (1 - share),
          unusual: d.recorded && d.status != DayStatus.came,
        );
      }
      // As the bill: never below ₹0 (÷ 30, absent all of a 31-day month).
      if (out.values.fold(0.0, (a, i) => a + i.amount) < 0) {
        for (final k in out.keys.toList()) {
          final i = out[k]!;
          out[k] = DayItem(day: i.day, status: i.status, qty: 0, amount: 0, unusual: i.unusual);
        }
      }
      break;

    case VendorKind.fixed:
      final list = days();
      if (list.isNotEmpty) {
        final first = list.first.date;
        out[first] = DayItem(
            day: first.day,
            status: null,
            qty: 0,
            amount: fixedAmountIn(vendor, period, priceOn(vendor, first)),
            unusual: false);
      }
      break;

    case VendorKind.dhobi:
      final start = _parse(vendor.startDate);
      final cutoff = DateTime(upTo.year, upTo.month, upTo.day);
      final given = <DateTime, double>{}, back = <DateTime, double>{};
      final givenAmt = <DateTime, double>{}, spotAmt = <DateTime, double>{};
      for (final e in entries) {
        if (e.vendorId != vendor.id) continue;
        final date = _parse(e.date);
        if (!period.contains(date) ||
            date.isBefore(start) ||
            date.isAfter(cutoff) ||
            !vendor.worksOn(date)) {
          continue;
        }
        if (e.status == DayStatus.given) {
          given[date] = (given[date] ?? 0) + e.qty;
          givenAmt[date] = (givenAmt[date] ?? 0) + dhobiEntryAmount(vendor, e, date);
          if (vendor.paysDaily && !e.unpaid) {
            spotAmt[date] = (spotAmt[date] ?? 0) + dhobiEntryAmount(vendor, e, date);
          }
        }
        if (e.status == DayStatus.returned) back[date] = (back[date] ?? 0) + e.qty;
      }
      for (final date in {...given.keys, ...back.keys}) {
        final g = given[date] ?? 0;
        out[date] = DayItem(
          day: date.day,
          status: null,
          qty: g,
          returned: back[date] ?? 0,
          amount: givenAmt[date] ?? 0,
          unusual: true,
          paidOnSpot: spotAmt[date] ?? 0,
        );
      }
      break;
  }
  return out;
}

/// Day-by-day amounts for one CALENDAR month (the all-helpers calendar),
/// keyed by day of month. A helper whose bill starts mid-month has two
/// periods touching the month; each day takes its amount from its own period.
Map<int, DayItem> dayItems({
  required Vendor vendor,
  required int year,
  required int month,
  required List<DayEntry> entries,
  required DateTime upTo,
}) {
  final out = <int, DayItem>{};
  final periodMonths = vendor.billStartDay == 1
      ? [DateTime(year, month)]
      : [DateTime(year, month - 1), DateTime(year, month)];
  for (final pm in periodMonths) {
    final items = periodDayItems(
        vendor: vendor, year: pm.year, month: pm.month, entries: entries, upTo: upTo);
    items.forEach((date, item) {
      if (date.year == year && date.month == month) out[date.day] = item;
    });
  }
  return out;
}

/// What [vendor] was owed from every bill BEFORE the one starting in
/// [periodMonth]: unpaid amounts add up, overpayments (credit) subtract.
/// [entries] and [payments] must cover all those periods.
double previousBalance({
  required Vendor vendor,
  required DateTime periodMonth,
  required List<DayEntry> entries,
  required List<Payment> payments,
  required DateTime today,
  bool wholeRupees = false,
}) {
  final start = _parse(vendor.startDate);
  var pm = periodMonthOf(vendor, start);
  final stop = DateTime(periodMonth.year, periodMonth.month);
  double sum = 0;
  while (pm.isBefore(stop)) {
    final p = periodFor(vendor, pm.year, pm.month);
    sum += computeBill(
      vendor: vendor,
      year: pm.year,
      month: pm.month,
      entries: entries,
      payments: payments,
      upTo: p.end.isBefore(today) ? p.end : today,
      wholeRupees: wholeRupees,
    ).due;
    pm = DateTime(pm.year, pm.month + 1);
  }
  return roundRupees(sum);
}
