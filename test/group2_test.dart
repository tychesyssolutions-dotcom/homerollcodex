import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_card.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);
MonthBill nov(Vendor v,
        {List<DayEntry> e = const [], List<Payment> p = const [], bool whole = false}) =>
    computeBill(vendor: v, year: 2026, month: 11, entries: e, payments: p,
        upTo: d(2026, 11, 30), wholeRupees: whole);

void main() {
  const maid = Vendor(id: 1, name: 'Maid', kind: VendorKind.staff, salary: 5000,
      weeklyOff: 7, startDate: '2026-11-01'); // Sundays off

  group('bonus and extras', () {
    const extras = [
      Payment(vendorId: 1, date: '2026-11-08', amount: 1000,
          kind: PaymentKind.extra, month: '2026-11', note: 'Diwali bonus'),
      Payment(vendorId: 1, date: '2026-11-12', amount: 60,
          kind: PaymentKind.extra, month: '2026-11', note: ''),
    ];

    test('extras are added to what is due', () {
      final b = nov(maid, p: extras);
      expect(b.extrasTotal, 1060);
      expect(b.due, 5000 + 1060);
      expect(b.gross, 5000); // earnings themselves unchanged
    });

    test('each extra is its own bill line, named by its note', () {
      final rows = billRows(nov(maid, p: extras), 'en');
      expect(rows.map((r) => r.label), contains('Diwali bonus'));
      expect(rows.map((r) => r.label), contains('Extra'));
      expect(rows.firstWhere((r) => r.label == 'Diwali bonus').value, '+ ₹1,000');
    });

    test('extras carry to the next bill if unpaid', () {
      final prev = previousBalance(vendor: maid, periodMonth: d(2026, 12, 1),
          entries: const [], payments: extras, today: d(2026, 12, 5));
      expect(prev, 6060);
    });
  });

  group('weekly off can never be an absence', () {
    test('an absence saved on a Sunday counts as the off day', () {
      final b = nov(maid, e: const [
        DayEntry(vendorId: 1, date: '2026-11-01', status: DayStatus.skipped), // Sun
        DayEntry(vendorId: 1, date: '2026-11-08', status: DayStatus.halfDay), // Sun
      ]);
      expect(b.absences, 0);
      expect(b.deduction, 0);
      expect(b.gross, 5000);
    });

    test('a real weekday absence still counts', () {
      final b = nov(maid, e: const [
        DayEntry(vendorId: 1, date: '2026-11-02', status: DayStatus.skipped), // Mon
      ]);
      expect(b.absences, 1);
    });
  });

  group('whole rupees', () {
    test('salary with a leave cut rounds to whole rupees', () {
      final b = nov(maid,
          e: const [DayEntry(vendorId: 1, date: '2026-11-03', status: DayStatus.skipped)],
          whole: true);
      expect(b.deduction, 167); // 166.67
      expect(b.gross, 4833); // 4833.33
      expect(b.due, 4833);
    });

    test('off keeps paise', () {
      final b = nov(maid,
          e: const [DayEntry(vendorId: 1, date: '2026-11-03', status: DayStatus.skipped)]);
      expect(b.gross, 4833.33);
    });

    test('calendar days add up to the bill exactly', () {
      final items = dayItems(vendor: maid, year: 2026, month: 11,
          entries: const [], upTo: d(2026, 11, 30));
      final sum = items.values.fold(0.0, (a, i) => a + i.amount);
      expect(roundRupees(sum), nov(maid).gross);
    });
  });
}
