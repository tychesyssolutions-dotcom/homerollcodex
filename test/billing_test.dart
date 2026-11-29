import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_screen.dart' show whatsappNumber;
import 'package:ghar_hisab/theme.dart' show rupees;

void main() {
  final endNov = DateTime(2026, 11, 30);

  group('delivery (milk)', () {
    const milk = Vendor(
      id: 1,
      name: 'Milk',
      kind: VendorKind.delivery,
      rate: 60,
      defaultQty: 1,
      unit: 'L',
      startDate: '2026-11-01',
    );
    final entries = [
      const DayEntry(vendorId: 1, date: '2026-11-07', status: DayStatus.skipped),
      const DayEntry(vendorId: 1, date: '2026-11-21', status: DayStatus.skipped),
      const DayEntry(vendorId: 1, date: '2026-11-14', status: DayStatus.came, qty: 2),
      const DayEntry(vendorId: 1, date: '2026-11-28', status: DayStatus.came, qty: 2),
      // Another vendor's entry must be ignored.
      const DayEntry(vendorId: 2, date: '2026-11-03', status: DayStatus.skipped),
    ];

    test('full month: 28 days, 30 L, ₹1,800', () {
      final b = computeBill(
          vendor: milk, year: 2026, month: 11,
          entries: entries, payments: const [], upTo: endNov);
      expect(b.daysCounted, 30);
      expect(b.daysWorked, 28);
      expect(b.units, 30);
      expect(b.gross, 1800);
      expect(b.due, 1800);
      expect(b.skippedDays, [7, 21]);
      expect(b.changedQtyDays, {14: 2.0, 28: 2.0});
    });

    test('mid-month only counts up to today', () {
      final b = computeBill(
          vendor: milk, year: 2026, month: 11,
          entries: entries, payments: const [], upTo: DateTime(2026, 11, 10));
      expect(b.daysCounted, 10);
      expect(b.units, 9); // day 7 skipped
      expect(b.gross, 540);
    });

    test('days before the start date never count', () {
      final late = milk.copyWith(startDate: '2026-11-21');
      final b = computeBill(
          vendor: late, year: 2026, month: 11,
          entries: entries, payments: const [], upTo: endNov);
      expect(b.daysCounted, 10); // 21..30
      expect(b.units, 10); // 21 skipped, 28 is 2 L
      expect(b.gross, 600);
    });
  });

  group('staff (maid)', () {
    const maid = Vendor(
      id: 3,
      name: 'Lakshmi',
      kind: VendorKind.staff,
      salary: 6000,
      paidLeaves: 3,
      startDate: '2026-11-01',
    );

    test('leaves within paid limit: full salary minus advance', () {
      final b = computeBill(
        vendor: maid, year: 2026, month: 11,
        entries: const [
          DayEntry(vendorId: 3, date: '2026-11-07', status: DayStatus.skipped),
          DayEntry(vendorId: 3, date: '2026-11-14', status: DayStatus.skipped),
        ],
        payments: const [
          Payment(vendorId: 3, date: '2026-11-10', amount: 1000,
              kind: PaymentKind.advance, month: '2026-11'),
        ],
        upTo: endNov,
      );
      expect(b.absences, 2);
      expect(b.unpaidAbsences, 0);
      expect(b.gross, 6000);
      expect(b.advances, 1000);
      expect(b.due, 5000);
    });

    test('leaves beyond limit are deducted per day (salary / days in month)', () {
      final b = computeBill(
        vendor: maid, year: 2026, month: 11,
        entries: const [
          DayEntry(vendorId: 3, date: '2026-11-02', status: DayStatus.skipped),
          DayEntry(vendorId: 3, date: '2026-11-03', status: DayStatus.skipped),
          DayEntry(vendorId: 3, date: '2026-11-04', status: DayStatus.skipped),
          DayEntry(vendorId: 3, date: '2026-11-05', status: DayStatus.halfDay),
          DayEntry(vendorId: 3, date: '2026-11-06', status: DayStatus.halfDay),
        ],
        payments: const [],
        upTo: endNov,
      );
      expect(b.absences, 4); // 3 + 0.5 + 0.5
      expect(b.unpaidAbsences, 1);
      expect(b.deduction, 200);
      expect(b.gross, 5800);
    });

    test('weekly off is paid and not counted as absence', () {
      final withOff = maid.copyWith(weeklyOff: DateTime.sunday, paidLeaves: 0);
      final b = computeBill(
          vendor: withOff, year: 2026, month: 11,
          entries: const [], payments: const [], upTo: endNov);
      expect(b.absences, 0);
      expect(b.gross, 6000);
      final days = buildDays(
          vendor: withOff, year: 2026, month: 11, entries: const [], upTo: endNov);
      // November 2026 has 5 Sundays (1, 8, 15, 22, 29).
      expect(days.where((d) => d.weeklyOff).length, 5);
    });
  });

  test('fixed monthly amount', () {
    const paper = Vendor(
        id: 4, name: 'Paper', kind: VendorKind.fixed, rate: 300,
        startDate: '2026-11-01');
    final b = computeBill(
        vendor: paper, year: 2026, month: 11,
        entries: const [], payments: const [], upTo: endNov);
    expect(b.gross, 300);
  });

  test('dhobi: pieces given priced, pending tracked', () {
    const dhobi = Vendor(
        id: 5, name: 'Dhobi', kind: VendorKind.dhobi, rate: 10, unit: 'pc',
        startDate: '2026-11-01');
    final entries = [
      const DayEntry(vendorId: 5, date: '2026-11-02', status: DayStatus.given, qty: 20),
      const DayEntry(vendorId: 5, date: '2026-11-05', status: DayStatus.returned, qty: 20),
      const DayEntry(vendorId: 5, date: '2026-11-20', status: DayStatus.given, qty: 16),
      const DayEntry(vendorId: 5, date: '2026-11-22', status: DayStatus.returned, qty: 10),
    ];
    final b = computeBill(
        vendor: dhobi, year: 2026, month: 11,
        entries: entries, payments: const [], upTo: endNov);
    expect(b.units, 36);
    expect(b.returned, 30);
    expect(b.gross, 360);
    expect(dhobiPending(dhobi, entries), 6);
  });

  test('settlement payment clears the bill', () {
    const paper = Vendor(
        id: 4, name: 'Paper', kind: VendorKind.fixed, rate: 300,
        startDate: '2026-11-01');
    final b = computeBill(
        vendor: paper, year: 2026, month: 11, entries: const [],
        payments: const [
          Payment(vendorId: 4, date: '2026-11-30', amount: 300,
              kind: PaymentKind.settlement, month: '2026-11'),
        ],
        upTo: endNov);
    expect(b.due, 0);
    expect(b.isPaid, isTrue);
  });

  test('helpers', () {
    expect(rupees(1234567), '₹12,34,567');
    expect(rupees(1800), '₹1,800');
    expect(rupees(999), '₹999');
    expect(whatsappNumber('98480 12345'), '919848012345');
    expect(whatsappNumber('+91 98480-12345'), '919848012345');
    expect(whatsappNumber(''), isNull);
  });
}
