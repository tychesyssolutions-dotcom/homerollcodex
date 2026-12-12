// What if: the month line by line, grocery prices up or down, a new loan's
// EMI in the same bill.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/whatif_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/whatif.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final today = DateTime(2026, 12, 12);
  const maid = Vendor(id: 1, name: 'Kamala', presetKey: 'maid', kind: VendorKind.staff,
      salary: 5000, startDate: '2026-01-01');
  const driver = Vendor(id: 2, name: 'Ramesh', presetKey: 'driver', kind: VendorKind.staff,
      salary: 15000, startDate: '2026-01-01');
  const base = [
    WiLine('v:1', '🧹', 'Maid', 5000, 5000),
    WiLine('v:2', '🚗', 'Driver', 15000, 15000),
    WiLine('b:7', '🏦', 'Car loan · HDFC', 12400, 12400),
    WiLine('groceries', '🛒', 'Groceries', 8000, 8000),
    WiLine('other', '🧾', 'Other spending', 20250, 20250),
  ];

  test('raises, a new home loan EMI and groceries up 10%: every line and the total', () {
    final b = whatIfBill(base, const [
      WiChange(WiKind.salary, 5500, vendorId: 1),
      WiChange(WiKind.salary, 16000, vendorId: 2),
      WiChange(WiKind.loan, 22000, label: 'New loan'),
      WiChange(WiKind.grocery, -10), // prices up 10%
    ], [maid, driver], today);
    final by = {for (final x in b.lines) x.label: (x.now, x.after)};
    expect(by['Maid'], (5000.0, 5500.0));
    expect(by['Driver'], (15000.0, 16000.0));
    expect(by['Car loan · HDFC'], (12400.0, 12400.0));
    expect(by['New loan'], (0.0, 22000.0));
    expect(by['Groceries'], (8000.0, 8800.0));
    expect(b.lines.firstWhere((x) => x.key == 'groceries').pct, 10);
    expect(b.now, 60650);
    expect(b.after, 84950);
    expect(b.perMonth, 24300);
    expect(b.perYear, 291600);
  });

  test('spend less, an EMI stopped, someone let go', () {
    final b = whatIfBill(base, const [
      WiChange(WiKind.grocery, 20),
      WiChange(WiKind.bill, 0, billId: 7, was: 12400),
      WiChange(WiKind.letGo, 0, vendorId: 2),
      WiChange(WiKind.salary, 20000, vendorId: 2), // after letting go: ignored
    ], [maid, driver], today);
    final by = {for (final x in b.lines) x.key: x.after};
    expect(by['groceries'], 6400);
    expect(by['b:7'], 0);
    expect(by['v:2'], 0);
    expect(b.perMonth, -(1600 + 12400 + 15000));
  });

  test('a one-time purchase is not in the month, only the year', () {
    final b = whatIfBill(base, const [WiChange(WiKind.purchase, 30000, label: 'TV')],
        [maid, driver], today);
    expect(b.perMonth, 0);
    expect(b.perYear, 30000);
  });

  test('a daily delivery\'s month is whole rupees, never paise', () {
    final b = whatIfBill(const [WiLine('v:9', '💧', 'Water', 385.71, 385.71)], const [], const [],
        today);
    expect(b.lines.single.now, 386);
    expect(b.now, 386);
  });

  test('a loan named like its kind is not said twice', () {
    final b = RecurringBill(category: 'emi', loanKind: 'car', bank: 'SBI', name: 'Car loan',
        amount: 12400, dueDay: 5, since: '2026-01-01');
    expect(b.fullTitle('en'), 'Car loan · SBI');
    b.name = 'Swift';
    expect(b.fullTitle('en'), 'Car loan · SBI · Swift');
  });

  test('older sum: grocery prices up count too', () {
    final r = whatIf(const WiMonth(groceries: 1000), const [WiChange(WiKind.grocery, -25)], const [],
        today);
    expect(r.after.groceries, 1250);
  });

  testWidgets('screen: groceries up by your own %, shown line by line', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => today;
      await s.ensureMonth(today);
      await s.addVendor(const Vendor(name: 'Maid', person: 'Kamala', presetKey: 'maid', kind: VendorKind.staff,
          salary: 5000, startDate: '2026-01-01'));
      await s.saveBill(RecurringBill(category: 'emi', loanKind: 'car', bank: 'HDFC',
          amount: 12400, dueDay: 5, since: '2026-01-01', autoPay: true));
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const WhatIfScreen())));
    await t.pumpAndSettle();
    await t.tap(find.text('Grocery prices change'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('wiOwnPct')), '15');
    await t.pumpAndSettle();
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    expect(find.textContaining('15% more'), findsOneWidget); // the change
    await t.scrollUntilVisible(find.byKey(const Key('wiBill')), 300,
        scrollable: find.byType(Scrollable).first);
    await t.scrollUntilVisible(find.textContaining('Total a month'), 200,
        scrollable: find.byType(Scrollable).first);
    final bill = find.byKey(const Key('wiBill'));
    String texts() => [
          for (final e in find.descendant(of: bill, matching: find.byType(Text)).evaluate())
            (e.widget as Text).data ?? ''
        ].join('|');
    expect(texts(), contains('Car loan · HDFC')); // EMIs are lines
    expect(texts(), contains('Kamala'));
    expect(texts(), contains('YOUR MONTH WITH THESE CHANGES'));
    await t.pumpWidget(const SizedBox());
  });
}
