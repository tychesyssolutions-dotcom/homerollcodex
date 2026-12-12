// "What if…?": try changes (a raise, more milk, a new cook, a purchase) and
// see the effect on a month. Plain arithmetic on the household's own
// numbers; nothing real is changed. Pure Dart, unit tested.

import 'dart:math' as math;

import 'billing.dart' show roundRupees;
import 'models.dart';

enum WiKind { salary, qty, hire, monthly, purchase, grocery, bill, letGo }

/// One change being tried.
class WiChange {
  const WiChange(this.kind, this.value,
      {this.vendorId, this.label = '', this.billId, this.was = 0});
  final WiKind kind;

  /// New salary / price (salary), litres a day (qty), ₹ a month (hire,
  /// monthly), ₹ once (purchase), % less (grocery), a bill's new amount
  /// (bill: 0 = stopped), unused (letGo).
  final double value;
  final int? vendorId;

  /// bill: which bill, and what it usually is now.
  final int? billId;
  final double was;

  /// What the user called it ("Cook", "Car wash").
  final String label;
}

/// A month's spending, by kind.
class WiMonth {
  const WiMonth({this.helpers = 0, this.groceries = 0, this.expenses = 0});
  final double helpers;
  final double groceries;
  final double expenses;
  double get total => roundRupees(helpers + groceries + expenses);
}

class WiResult {
  const WiResult(this.now, this.after, this.oneTime);
  final WiMonth now;
  final WiMonth after;

  /// One-time purchases (not in the monthly figures).
  final double oneTime;

  double get perMonth => roundRupees(after.total - now.total);
  double get perYear => roundRupees(perMonth * 12 + oneTime);
}

/// Days a helper comes in an average month (30 days, minus days off).
double daysPerMonth(Vendor v) {
  // Same days as [Vendor.isOffDay]: their working days, less a weekly off.
  var n = 0;
  for (var i = 0; i < 7; i++) {
    final works = v.workDays == 0 || v.workDays & (1 << i) != 0;
    if (works && v.weeklyOff != i + 1) n++;
  }
  return 30 * n / 7;
}

/// What a helper usually costs a month at today's price.
double usualMonthly(Vendor v, DateTime today) {
  final p = priceOn(v, today);
  return switch (v.kind) {
    VendorKind.staff || VendorKind.fixed => p,
    VendorKind.delivery => p * v.defaultQty * daysPerMonth(v),
    VendorKind.dhobi => 0,
  };
}

/// [base] changed by [changes]. Changes to the same helper add up in order
/// (a raise and then more milk both count).
WiResult whatIf(WiMonth base, List<WiChange> changes, List<Vendor> vendors, DateTime today) {
  var helpers = base.helpers, groceries = base.groceries, expenses = base.expenses;
  var once = 0.0;
  final curPrice = <int, double>{};
  final curQty = <int, double>{};
  final removed = <int>{};
  double priceFor(Vendor v) => curPrice[v.id] ?? priceOn(v, today);
  double qtyFor(Vendor v) => curQty[v.id] ?? v.defaultQty;
  double monthlyFor(Vendor v) {
    final p = priceFor(v);
    return switch (v.kind) {
      VendorKind.staff || VendorKind.fixed => p,
      VendorKind.delivery => p * qtyFor(v) * daysPerMonth(v),
      VendorKind.dhobi => 0,
    };
  }
  for (final c in changes) {
    final v = vendors.where((x) => x.id == c.vendorId).firstOrNull;
    switch (c.kind) {
      case WiKind.salary:
        if (v == null || removed.contains(v.id)) break;
        final old = priceFor(v);
        helpers += switch (v.kind) {
          VendorKind.delivery => (c.value - old) * qtyFor(v) * daysPerMonth(v),
          VendorKind.dhobi => 0,
          _ => c.value - old,
        };
        if (v.id != null) curPrice[v.id!] = c.value;
      case WiKind.qty:
        if (v == null || v.kind != VendorKind.delivery || removed.contains(v.id)) break;
        helpers += (c.value - qtyFor(v)) * priceFor(v) * daysPerMonth(v);
        if (v.id != null) curQty[v.id!] = c.value;
      case WiKind.hire:
        helpers += c.value;
      case WiKind.monthly:
        expenses += c.value;
      case WiKind.purchase:
        once += c.value;
      case WiKind.grocery:
        groceries -= base.groceries * c.value.clamp(0, 100) / 100;
      case WiKind.bill:
        expenses += c.value - c.was;
      case WiKind.letGo:
        if (v == null || removed.contains(v.id)) break;
        helpers -= monthlyFor(v);
        if (v.id != null) removed.add(v.id!);
    }
  }
  return WiResult(
    base,
    WiMonth(
      helpers: roundRupees(helpers < 0 ? 0 : helpers),
      groceries: roundRupees(groceries < 0 ? 0 : groceries),
      expenses: roundRupees(expenses < 0 ? 0 : expenses),
    ),
    roundRupees(once),
  );
}

// ─────────────────────────── Loans and cards ───────────────────────────

/// Monthly EMI for [principal] at [ratePctYear] % a year over [months].
double emiFor(double principal, double ratePctYear, int months) {
  if (principal <= 0 || months <= 0) return 0;
  final r = ratePctYear / 1200;
  // Banks round the EMI to the rupee.
  if (r == 0) return (principal / months).roundToDouble();
  final f = math.pow(1 + r, months).toDouble();
  return (principal * r * f / (f - 1)).roundToDouble();
}

/// What is still owed on a loan with [left] EMIs of [emi] at [ratePctYear].
double loanBalance(double emi, double ratePctYear, int left) {
  if (left <= 0) return 0;
  final r = ratePctYear / 1200;
  if (r == 0) return roundRupees(emi * left);
  return roundRupees(emi * (1 - math.pow(1 + r, -left)) / r);
}

/// Paying [balance] at [ratePctYear] with [payment] each month (or, with
/// [minPct], the bigger of that % of what's left and [minFloor]): how many
/// months and how much interest. months == -1: it never ends (the payment
/// doesn't even cover the interest).
({int months, double interest}) payOff(double balance, double ratePctYear,
    {double payment = 0, double minPct = 0, double minFloor = 0}) {
  final r = ratePctYear / 1200;
  var bal = balance, interest = 0.0, n = 0;
  while (bal > 0.5) {
    if (n >= 600) return (months: -1, interest: roundRupees(interest));
    final i = bal * r;
    final pay = minPct > 0 ? math.max(bal * minPct / 100, minFloor) : payment;
    if (pay <= i) return (months: -1, interest: roundRupees(interest));
    interest += i;
    bal = bal + i - pay;
    n++;
  }
  return (months: n, interest: interest.roundToDouble()); // an estimate: whole rupees
}

/// Usual yearly interest by kind of loan, as a starting point the user can
/// change.
const loanRateGuess = {
  'home': 8.5,
  'car': 9.5,
  'bike': 11.0,
  'personal': 12.0,
  'gold': 10.0,
  'education': 10.0,
  'app': 24.0,
  'other': 12.0,
};

// ─────────────────────────── Next 12 months ───────────────────────────

/// Something known about a month ahead: a renewal, a bonus, a loan ending,
/// or last year's same month being high. [amount] 0 = not known.
class FcItem {
  const FcItem(this.emoji, this.text, [this.amount = 0, this.unpriced = false]);
  final String emoji;
  final String text;
  final bool unpriced;
  final double amount;
}

class FcMonth {
  FcMonth(this.month, this.usual, this.items);
  final DateTime month;

  /// Helpers, bills, EMIs still running, and the usual other spending.
  final double usual;
  final List<FcItem> items;
  double get extra => items.fold(0.0, (a, x) => a + (x.amount > 0 ? x.amount : 0));
  double get total => roundRupees(usual + extra);
}
