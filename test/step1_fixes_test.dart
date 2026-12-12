// Step 1 of the second review: card statements, the spending rows, and
// household bills in "Still to pay".
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/screens/bills_screen.dart';
import 'package:ghar_hisab/screens/today_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  await s.ensureMonth(t);
  return s;
}

void main() {
  sqfliteFfiInit();

  group('card statements', () {
    Future<AppState> card() async {
      final s = await fresh(DateTime(2026, 4, 20));
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-03-01'));
      return s;
    }

    test('deleting last month\'s payment keeps the new statement due', () async {
      final s = await card();
      await s.setStatement(s.bills.single, 3000, 150);
      final april = await s.payCard(s.bills.single, 3000);
      s.now = () => DateTime(2026, 5, 16);
      await s.setStatement(s.bills.single, 15000, 750);
      await s.deleteExpense(april);
      final now = s.cardNow(s.bills.single);
      expect(now.state, CardState.due);
      expect(now.left, 15000);
      expect(now.due, DateTime(2026, 6, 5));
      expect(s.billsDueNow(), greaterThanOrEqualTo(15000));
    });

    test('deleting this statement\'s payment still makes it due again', () async {
      final s = await card();
      await s.setStatement(s.bills.single, 3000, 150);
      final p = await s.payCard(s.bills.single, 3000);
      expect(s.cardNow(s.bills.single).state, CardState.waiting);
      await s.deleteExpense(p);
      final now = s.cardNow(s.bills.single);
      expect(now.state, CardState.due);
      expect(now.left, 3000);
    });
  });

  group('Money → Spending rows add up to the total', () {
    test('a purchase written as Groceries is only in the Groceries row', () async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.saveExpense(Expense(category: 'groceries', amount: 500, date: '2026-11-10'));
      final m = DateTime(2026, 11);
      expect(s.spentOn('groceries', m), 500);
      expect(s.spentOther(m), 0);
      expect(s.totalSpend(m), 500);
    });

    test('helpers + groceries + other = total', () async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.saveExpense(Expense(category: 'groceries', amount: 500, date: '2026-11-10'));
      await s.saveExpense(Expense(category: 'petrol', amount: 200, date: '2026-11-11'));
      final m = DateTime(2026, 11);
      expect(s.spentOther(m), 200);
      expect(s.spentOn('helpers', m) + s.spentOn('groceries', m) + s.spentOther(m), s.totalSpend(m));
    });
  });

  testWidgets('Still to pay: tapping a household bill opens its payment, not helper bills', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 12, 3));
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1240, dueDay: 3, since: '2026-12-01'));
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
            theme: buildTheme('en'),
            home: Builder(
                builder: (c) => Scaffold(
                    body: TextButton(onPressed: () => showDues(c, s), child: const Text('open')))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final bill = s.unpaidHouseholdBills.single;
    await t.tap(find.text(bill.fullTitle('en')));
    await t.pumpAndSettle();
    expect(find.byType(BillsScreen), findsNothing);
    expect(find.text('Save'), findsOneWidget); // the bill's payment sheet
  });
}
