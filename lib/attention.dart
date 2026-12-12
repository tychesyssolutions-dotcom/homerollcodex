// "Needs attention", "Next 7 days" and the reminders behind them: worked out
// on the phone from the household's own records. Pure Dart, unit tested.

import 'expenses.dart';
import 'models.dart';

/// The day a helper's bill starts again: their pay day. [after] counts too
/// (pay day today).
DateTime nextPayDay(Vendor v, DateTime after) {
  final t = DateTime(after.year, after.month, after.day);
  final thisMonth = DateTime(t.year, t.month, v.billStartDay);
  var d = thisMonth.isBefore(t) ? DateTime(t.year, t.month + 1, v.billStartDay) : thisMonth;
  final start = DateTime.tryParse(v.startDate);
  if (start != null && !d.isAfter(start.add(const Duration(days: 7)))) {
    d = DateTime(d.year, d.month + 1, v.billStartDay);
  }
  return d;
}

/// Helpers who are paid at the start of each bill (not daily, still coming).
/// Their last day still counts, whatever the time of day.
bool paidMonthly(Vendor v, DateTime today) =>
    v.active &&
    !v.paysDaily &&
    v.kind != VendorKind.dhobi &&
    (v.endDate.isEmpty ||
        !DateTime.parse(v.endDate).isBefore(DateTime(today.year, today.month, today.day)));

/// Something coming up in the next days.
class Upcoming {
  Upcoming(
      {required this.date,
      required this.emoji,
      required this.title,
      this.amount = 0,
      this.approx = false,
      this.ref});

  /// What it is about (a bill, helper, appliance, to-do or document), so a
  /// tap can open it.
  final Object? ref;
  final DateTime date;
  final String emoji;
  final String title;
  final double amount;

  /// "~₹1,200": the usual amount, not the real one.
  final bool approx;
}

/// Bills and pay days from [today] to [days] days ahead, soonest first.
/// [title] gives a helper's name; [estimate] what they will be owed.
List<Upcoming> upcomingEvents({
  required DateTime today,
  required List<RecurringBill> bills,
  required List<Vendor> vendors,
  required String lang,
  required String Function(Vendor) title,
  required double Function(Vendor) estimate,
  /// What is left on a bill paid in part (0 when not in parts).
  double Function(RecurringBill)? partLeft,
  int days = 7,
}) {
  final t = DateTime(today.year, today.month, today.day);
  final last = DateTime(t.year, t.month, t.day + days);
  final out = <Upcoming>[];
  for (final b in bills) {
    if (b.isCard || b.isCardEmi) continue; // cards: see AppState.upcoming
    final d = b.nextDue(t);
    if (d.isBefore(t) || d.isAfter(last)) continue;
    final left = b.partTotal > 0 ? (partLeft?.call(b) ?? 0) : 0.0;
    out.add(Upcoming(
        date: d,
        emoji: expenseCat(b.category).emoji,
        title: b.fullTitle(lang),
        amount: b.partTotal > 0 ? left : b.amount,
        approx: b.partTotal <= 0,
        ref: b));
  }
  for (final v in vendors) {
    if (!paidMonthly(v, t)) continue;
    final d = nextPayDay(v, t);
    if (d.isAfter(last) || DateTime.parse(v.startDate).isAfter(d)) continue;
    out.add(Upcoming(date: d, emoji: '', title: title(v), amount: estimate(v), ref: v));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// One reminder notification.
class Alert {
  const Alert(this.id, this.when, this.title, this.body);
  final int id;
  final DateTime when;
  final String title;
  final String body;
}

/// Ids: bills 1000+id, pay days 5000+id (the daily reminder is 1).
int billAlertId(int billId) => 1000 + billId % 4000;
int payAlertId(int vendorId) => 5000 + vendorId % 4000;

/// The time a bill reminder goes off: 9 AM the day before it's due, or
/// 9 AM on the day itself when the day before has passed. Null when both
/// have passed.
DateTime? billAlertTime(DateTime due, DateTime now, {int hour = 9}) {
  final before = DateTime(due.year, due.month, due.day - 1, hour);
  if (before.isAfter(now)) return before;
  final onDay = DateTime(due.year, due.month, due.day, hour);
  return onDay.isAfter(now) ? onDay : null;
}

/// 9 AM on the helper's next pay day (today's if it's still before 9).
DateTime payAlertTime(Vendor v, DateTime now, {int hour = 9}) {
  var d = nextPayDay(v, now);
  var at = DateTime(d.year, d.month, d.day, hour);
  if (!at.isAfter(now)) {
    d = nextPayDay(v, DateTime(now.year, now.month, now.day + 1));
    at = DateTime(d.year, d.month, d.day, hour);
  }
  return at;
}

/// Something on a calendar day besides the helpers: a bill, a pay day, a
/// service, a renewal, a warranty end, a to-do. [ref] is the thing itself.
class CalEvent {
  const CalEvent(this.kind, this.emoji, this.title, this.sub, this.ref);
  /// 'bill', 'pay', 'service', 'renew', 'warranty' or 'todo'.
  final String kind;
  final String emoji;
  final String title;
  final String sub;
  final Object ref;
}
