// Marking several days at once ("Mark days", "Away from home"). Pure Dart:
// works out which entries to write; the database saves them in one
// transaction and hands back what was there before, for Undo.

import 'models.dart';

/// What was overwritten by a bulk save: the (helper, date) slots touched and
/// the entries that filled them before. Undo puts exactly these back.
class BulkUndo {
  BulkUndo(this.slots, this.previous, [this.starts = const {}]);
  final Map<int,String> starts;
  final List<({int vendorId, String date})> slots;
  final List<DayEntry> previous;

  /// Number of different dates touched (several helpers on one day = 1).
  int get days => {for (final s in slots) s.date}.length;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _parse(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Entries that mark [vendor] with [status] from [from] to [to] (inclusive).
///
/// - Dates are clipped to the helper's start date and to [today]: nothing
///   before the helper started, nothing in the future.
/// - Staff weekly-off days are left alone (they are already off).
/// - Dhobi has no day status, so nothing is returned for it.
/// - [qty] is used for deliveries marked [DayStatus.came].
List<DayEntry> planRange({
  required Vendor vendor,
  required DateTime from,
  required DateTime to,
  required DayStatus status,
  required DateTime today,
  double? qty,
  String note = '',
}) {
  if (vendor.kind == VendorKind.dhobi || vendor.kind == VendorKind.fixed) {
    return const [];
  }
  var a = _day(from), b = _day(to);
  if (a.isAfter(b)) (a, b) = (b, a);
  final start = _parse(vendor.startDate);
  final last = _day(today);
  if (a.isBefore(start)) a = start;
  if (b.isAfter(last)) b = last;

  final out = <DayEntry>[];
  for (var d = a; !d.isAfter(b); d = DateTime(d.year, d.month, d.day + 1)) {
    if (!vendor.worksOn(d)) continue;
    if ((vendor.kind == VendorKind.staff || vendor.kind == VendorKind.delivery) &&
      vendor.isOffDay(d)) {
      continue;
    }
    out.add(DayEntry(
      vendorId: vendor.id!,
      date: ymd(d),
      status: status,
      qty: status == DayStatus.came ? (qty ?? vendor.defaultQty) : 0,
      note: note,
    ));
  }
  return out;
}

/// "Away from home": every active delivery helper skipped, and staff marked
/// with [staffStatus] when [includeStaff] is on.
List<DayEntry> planAway({
  required List<Vendor> vendors,
  required DateTime from,
  required DateTime to,
  required DateTime today,
  bool includeStaff = false,
  DayStatus staffStatus = DayStatus.paidLeave,
}) {
  return [
    for (final v in vendors.where((v) => v.active))
      if (v.kind == VendorKind.delivery)
        ...planRange(vendor: v, from: from, to: to, status: DayStatus.skipped, today: today)
      else if (v.kind == VendorKind.staff && includeStaff)
        ...planRange(vendor: v, from: from, to: to, status: staffStatus, today: today),
  ];
}
