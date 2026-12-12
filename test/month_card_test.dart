// Share month as a card: the numbers on it add up to the month's total.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/month_export.dart';
import 'package:ghar_hisab/screens/month_card.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final today = DateTime(2026, 12, 12);

  Future<AppState> seeded() async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en', 'homeName': 'Sharma family'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => today;
    await s.ensureMonth(today);
    await s.addVendor(const Vendor(name: 'Maid', person: 'Kamala', presetKey: 'maid',
        kind: VendorKind.staff, salary: 5000, startDate: '2026-01-01'));
    await s.saveBill(RecurringBill(category: 'rent', amount: 18000, dueDay: 5, since: '2026-01-01'));
    await s.payBill(s.bills.single, 18000, paidOn: DateTime(2026, 12, 5));
    await s.saveExpense(Expense(date: '2026-12-06', category: 'petrol', amount: 1200));
    return s;
  }

  test('card numbers: helpers + bills + groceries + other = the month total', () async {
    final s = await seeded();
    final d = MonthCardData(s, buildMonthExport(s, DateTime(2026, 12)));
    expect(d.bills, 18000);
    expect(d.other, 1200);
    expect(d.topBills.single.value, 18000);
    expect(d.total, s.totalSpend(DateTime(2026, 12)).roundToDouble());
  });

  testWidgets('the card shows the household, the total and each helper', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async => s = await seeded());
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            theme: buildTheme('en'),
            home: MonthCardScreen(month: DateTime(2026, 12), lang: 'en', caption: 'x'))));
    await t.pumpAndSettle();
    expect(find.textContaining('Sharma family · December 2026'), findsOneWidget);
    expect(find.textContaining('Maid · Kamala'), findsOneWidget);
    expect(find.text('Total spent'), findsOneWidget);
    expect(find.textContaining('Rent'), findsWidgets);
    expect(find.byKey(const Key('sendMonthCard')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
