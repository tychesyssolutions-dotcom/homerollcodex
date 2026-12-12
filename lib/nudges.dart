// Smart nudges: small, useful observations shown on Today, worked out on
// the phone from data the app already has. Pure Dart, unit tested.

import 'billing.dart';
import 'grocery.dart';
import 'models.dart';
import 'strings.dart';
import 'theme.dart' show rupees, qtyText;

enum NudgeAction { openHelper, addBonus, openGroceries, openBills, nameBills, none }

class Nudge {
  const Nudge(this.id, this.icon, this.text, this.action, {this.vendorId, this.amount = 0});

  /// Stable id: a dismissed nudge stays hidden until its situation changes.
  final String id;
  final String icon;
  final String text;
  final NudgeAction action;
  final int? vendorId;

  /// Suggested amount (the bonus).
  final double amount;
}

/// Everything a nudge may look at, so the rules stay pure.
class NudgeInput {
  NudgeInput({
    required this.lang,
    required this.today,
    required this.vendors,
    required this.statusOn,
    required this.bill,
    required this.groceries,
    this.bonusDate,
    this.bonusGiven = const {},
  });
  final String lang;
  final DateTime today;
  final List<Vendor> vendors;

  /// The day's status as the bills see it (null: not a counted day).
  final DayStatus? Function(Vendor v, DateTime day) statusOn;
  final MonthBill Function(Vendor v) bill;
  final List<GroceryList> groceries;

  /// The festival-bonus day the user set (null: not set).
  final DateTime? bonusDate;

  /// Helper ids that already got a bonus (an extra) this year.
  final Set<int> bonusGiven;
}

List<Nudge> computeNudges(NudgeInput i) {
  String l(String k) => tr(i.lang, k);
  final out = <Nudge>[];
  final today = DateTime(i.today.year, i.today.month, i.today.day);
  String who(Vendor v) => v.whoIn(i.lang);

  for (final v in i.vendors) {
    if (!v.worksOn(today)) continue;
    final isDaily = v.kind == VendorKind.delivery || v.kind == VendorKind.staff;

    // 1. Didn't come 3 or more working days in a row (up to today).
    if (isDaily) {
      var streak = 0;
      for (var d = 0; d < 14; d++) {
        final day = DateTime(today.year, today.month, today.day - d);
        if (v.isOffDay(day)) continue;
        final st = i.statusOn(v, day);
        if (st == null) break; // before they started
        if (st == DayStatus.skipped) {
          streak++;
        } else {
          break;
        }
      }
      if (streak >= 3) {
        out.add(Nudge('streak-${v.id}-$streak', '🤔',
            l('nudgeStreak').replaceAll('{name}', who(v)).replaceAll('{n}', '$streak'),
            NudgeAction.openHelper,
            vendorId: v.id));
      }
    }

    // 2. Paid leaves used up this month (more absences will be cut).
    if (v.kind == VendorKind.staff && v.paidLeaves > 0) {
      final b = i.bill(v);
      if (b.paidLeaves > 0 && b.absences >= b.paidLeaves) {
        out.add(Nudge('leaves-${v.id}-${b.period.key}', '📅',
            l('nudgeLeaves')
                .replaceAll('{name}', who(v))
                .replaceAll('{n}', qtyText(b.paidLeaves)),
            NudgeAction.openHelper,
            vendorId: v.id));
      }
    }

    // 3. The price went up in the last 6 months.
    if (v.rateChanges.isNotEmpty) {
      final last = v.rateChanges.last;
      final from = DateTime.parse(last.from);
      final before = priceOn(v, from.subtract(const Duration(days: 1)));
      if (before > 0 &&
          last.value > before &&
          today.difference(from).inDays <= 183 &&
          !from.isAfter(today)) {
        final pct = ((last.value - before) / before * 100).round();
        out.add(Nudge('price-${v.id}-${last.from}', '📈',
            l('nudgePrice')
                .replaceAll('{name}', who(v))
                .replaceAll('{a}', rupees(before))
                .replaceAll('{b}', rupees(last.value))
                .replaceAll('{p}', '$pct')
                .replaceAll('{d}', shortDate(i.lang, from)),
            NudgeAction.openHelper,
            vendorId: v.id));
      }
    }
  }

  // 4. Festival bonus: from 14 days before the day the user set, for each
  // salaried helper who hasn't had a bonus this year.
  final bd = i.bonusDate;
  if (bd != null) {
    final days = DateTime(bd.year, bd.month, bd.day).difference(today).inDays;
    if (days >= 0 && days <= 14) {
      for (final v in i.vendors) {
        if (v.kind != VendorKind.staff || !v.worksOn(today)) continue;
        if (i.bonusGiven.contains(v.id)) continue;
        final salary = priceOn(v, today);
        if (salary <= 0) continue;
        out.add(Nudge('bonus-${v.id}-${bd.year}', '🪔',
            l(days == 0 ? 'nudgeBonusToday' : days == 1 ? 'nudgeBonusTomorrow' : 'nudgeBonus')
                .replaceAll('{name}', who(v))
                .replaceAll('{n}', '$days')
                .replaceAll('{x}', rupees(salary)),
            NudgeAction.addBonus,
            vendorId: v.id,
            amount: salary));
      }
    }
  }

  // 5. A grocery bill still not paid after a week.
  for (final g in i.groceries) {
    if (g.paid || g.amount <= 0) continue;
    final d = DateTime.parse(g.spendDate);
    if (today.difference(d).inDays >= 7) {
      out.add(Nudge('grocery-${g.id}', '🛒',
          l('nudgeGrocery')
              .replaceAll('{x}', rupees(g.amount))
              .replaceAll('{d}', shortDate(i.lang, d)),
          NudgeAction.openGroceries));
    }
  }
  return out;
}
