import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_card.dart';

void main() {
  const maid = Vendor(id: 1, name: 'సరోజ', kind: VendorKind.staff, salary: 3000,
      paidLeaves: 1, startDate: '2026-11-01');
  final bill = computeBill(
    vendor: maid, year: 2026, month: 11,
    entries: const [
      DayEntry(vendorId: 1, date: '2026-11-03', status: DayStatus.skipped),
      DayEntry(vendorId: 1, date: '2026-11-04', status: DayStatus.skipped),
    ],
    payments: const [
      Payment(vendorId: 1, date: '2026-11-12', amount: 1000,
          kind: PaymentKind.advance, month: '2026-11'),
    ],
    upTo: DateTime(2026, 11, 30),
  );

  test('bill lines: salary, leave cut, advance', () {
    final rows = billRows(bill, 'en');
    expect([for (final r in rows) r.value], ['₹3,000', '− ₹100', '− ₹1,000']);
    expect([for (final r in rows) r.tone], [0, -1, -1]);
  });

  testWidgets('card renders at a fixed width in every language', (t) async {
    for (final lang in ['te', 'hi', 'en']) {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(child: BillCard(bill: bill, lang: lang)),
          ),
        ),
      ));
      expect(t.takeException(), isNull, reason: lang); // no overflow
      expect(t.getSize(find.byType(BillCard)).width, BillCard.width);
      expect(find.text('సరోజ'), findsOneWidget);
      expect(find.text('₹1,900'), findsOneWidget); // 3000 - 100 - 1000
    }
  });
}
