// "What if…?": try changes (a raise, more milk, a new cook, a purchase) and
// see the effect on a month. Plain arithmetic on the household's own
// numbers; nothing real is changed. Pure Dart, unit tested.

import 'billing.dart' show roundRupees;
import 'models.dart';

enum WiKind { salary, qty, hire, monthly, purchase, grocery }

/// One change being tried.
class WiChange {
  const WiChange(this.kind, this.value, {this.vendorId, this.label = ''});
  final WiKind kind;

  /// New salary / price (salary), litres a day (qty), ₹ a month (hire,
  /// monthly), ₹ once (purchase), % less (grocery).
  final double value;
  final int? vendorId;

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
  if (v.workDays == 0) return 30;
  var n = 0;
  for (var i = 0; i < 7; i++) {
    if (v.workDays & (1 << i) != 0) n++;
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
  for (final c in changes) {
    final v = vendors.where((x) => x.id == c.vendorId).firstOrNull;
    switch (c.kind) {
      case WiKind.salary:
        if (v == null) break;
        final old = priceOn(v, today);
        helpers += switch (v.kind) {
          VendorKind.delivery => (c.value - old) * v.defaultQty * daysPerMonth(v),
          VendorKind.dhobi => 0,
          _ => c.value - old,
        };
      case WiKind.qty:
        if (v == null || v.kind != VendorKind.delivery) break;
        helpers += (c.value - v.defaultQty) * priceOn(v, today) * daysPerMonth(v);
      case WiKind.hire:
        helpers += c.value;
      case WiKind.monthly:
        expenses += c.value;
      case WiKind.purchase:
        once += c.value;
      case WiKind.grocery:
        groceries -= base.groceries * c.value.clamp(0, 100) / 100;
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
