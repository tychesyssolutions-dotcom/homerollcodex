import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/upi.dart';

double sum(Map<int, DayItem> m) =>
    roundRupees(m.values.fold(0.0, (a, b) => a + b.amount));

void main() {
  final endNov = DateTime(2026, 11, 30);

  test('delivery days add up to the bill and flag changes', () {
    const milk = Vendor(
        id: 1, name: 'Milk', kind: VendorKind.delivery, rate: 60,
        defaultQty: 1, unit: 'L', startDate: '2026-11-01');
    final entries = [
      const DayEntry(vendorId: 1, date: '2026-11-07', status: DayStatus.skipped),
      const DayEntry(vendorId: 1, date: '2026-11-14', status: DayStatus.came, qty: 2),
    ];
    final items = dayItems(
        vendor: milk, year: 2026, month: 11, entries: entries, upTo: endNov);
    final bill = computeBill(vendor: milk, year: 2026, month: 11,
        entries: entries, payments: const [], upTo: endNov);
    expect(items.length, 30);
    expect(items[7]!.amount, 0);
    expect(items[7]!.unusual, true);
    expect(items[14]!.amount, 120);
    expect(items[1]!.unusual, false);
    expect(sum(items), bill.gross);
  });

  test('staff: paid leaves cover the earliest absences; days add up', () {
    const maid = Vendor(
        id: 2, name: 'Maid', kind: VendorKind.staff, salary: 3000,
        paidLeaves: 2, startDate: '2026-11-01');
    final entries = [
      const DayEntry(vendorId: 2, date: '2026-11-03', status: DayStatus.skipped),
      const DayEntry(vendorId: 2, date: '2026-11-10', status: DayStatus.halfDay),
      const DayEntry(vendorId: 2, date: '2026-11-20', status: DayStatus.skipped),
    ];
    final items = dayItems(
        vendor: maid, year: 2026, month: 11, entries: entries, upTo: endNov);
    final bill = computeBill(vendor: maid, year: 2026, month: 11,
        entries: entries, payments: const [], upTo: endNov);
    expect(items[3]!.amount, 100); // covered by paid leave
    expect(items[10]!.amount, 100); // half day, other half covered
    expect(items[20]!.amount, 50); // only 0.5 leave left
    expect(sum(items), bill.gross); // 3000 - 0.5 day = 2950
    expect(bill.gross, 2950);
  });

  test('fixed amount sits on the first counted day (its share from the 5th)', () {
    const paper = Vendor(
        id: 3, name: 'Paper', kind: VendorKind.fixed, rate: 250,
        startDate: '2026-11-05');
    final items = dayItems(
        vendor: paper, year: 2026, month: 11, entries: const [], upTo: endNov);
    expect(items.keys, [5]);
    expect(items[5]!.amount, closeTo(250 * 26 / 30, 0.001)); // 5–30 Nov
  });

  test('dhobi days show given and returned pieces', () {
    const dhobi = Vendor(
        id: 4, name: 'Dhobi', kind: VendorKind.dhobi, rate: 10,
        startDate: '2026-11-01');
    final entries = [
      const DayEntry(vendorId: 4, date: '2026-11-09', status: DayStatus.given, qty: 8),
      const DayEntry(vendorId: 4, date: '2026-11-09', status: DayStatus.given, qty: 4),
      const DayEntry(vendorId: 4, date: '2026-11-12', status: DayStatus.returned, qty: 12),
    ];
    final items = dayItems(
        vendor: dhobi, year: 2026, month: 11, entries: entries, upTo: endNov);
    expect(items[9]!.qty, 12);
    expect(items[9]!.amount, 120);
    expect(items[12]!.returned, 12);
    expect(items[12]!.amount, 0);
  });

  group('UPI', () {
    test('valid and invalid IDs', () {
      expect(isValidUpiId('saroja@okaxis'), true);
      expect(isValidUpiId('98480 12345@ybl'), false);
      expect(isValidUpiId('no-at-sign'), false);
    });

    test('pay link has payee, amount and currency', () {
      final u = upiPayUri(
          upiId: 'saroja@okaxis', name: 'Saroja', amount: 2400, note: 'Nov salary');
      expect(u.scheme, 'upi');
      expect(u.queryParameters['pa'], 'saroja@okaxis');
      expect(u.queryParameters['am'], '2400.00');
      expect(u.queryParameters['cu'], 'INR');
      expect(u.queryParameters['tn'], 'Nov salary');
    });
  });
}
