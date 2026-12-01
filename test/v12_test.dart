// Version 1.2: recycle bin, part payments, the one Add sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<AppState> fresh({DateTime? now}) async {
    SharedPreferences.setMockInitialValues({'onboarded': false, 'lang': 'en'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => now ?? DateTime(2026, 11, 29, 10);
    return s;
  }

  group('recycle bin', () {
    test('an expense goes to the bin and comes back the same', () async {
      final s = await fresh();
      await s.saveExpense(Expense(date: '2026-11-29', category: 'petrol', amount: 500, note: 'Activa'));
      final id = s.expenses.single.id;
      final bin = await s.deleteExpense(s.expenses.single);
      expect(s.expenses, isEmpty);
      final items = await s.binItems();
      expect(items.single.label, contains('Petrol'));
      expect(items.single.kind, 'expense');
      await s.restoreFromBin(bin);
      expect(s.expenses.single.id, id);
      expect(s.expenses.single.note, 'Activa');
      expect(await s.binItems(), isEmpty);
    });

    test('a helper comes back with their days, payments and prices', () async {
      final s = await fresh();
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 5000, paidLeaves: 2, startDate: '2026-11-01'));
      final v = s.vendors.single;
      await s.setDay(v, DateTime(2026, 11, 10), DayStatus.skipped);
      await s.addPayment(v, DateTime(2026, 11), 1000, PaymentKind.advance);
      final undo = await s.deleteVendorUndoable(v);
      expect(s.vendors, isEmpty);
      expect((await s.binItems()).single.kind, 'helper');
      await undo();
      final back = s.vendors.single;
      expect(back.id, v.id);
      expect(back.salary, 5000);
      expect(s.entryFor(back, DateTime(2026, 11, 10))?.status, DayStatus.skipped);
      expect(s.paymentsFor(back, DateTime(2026, 11)).single.amount, 1000);
    });

    test('bills and grocery lists too; older than 30 days are cleared; empty', () async {
      var t = DateTime(2026, 10, 1);
      final s = await fresh();
      s.now = () => t;
      await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 5, since: '2026-10-01'));
      await s.deleteBill(s.bills.single);
      t = DateTime(2026, 11, 29);
      await s.saveGroceryList(GroceryList(date: '2026-11-29', lines: [], total: 300));
      await s.deleteGroceryList(s.groceries.single);
      expect((await s.binItems()).length, 2);
      await s.purgeOldBin(); // the bill was deleted 59 days ago
      final left = await s.binItems();
      expect(left.single.kind, 'grocery');
      await s.emptyBin();
      expect(await s.binItems(), isEmpty);
    });
  });

  group('part payments', () {
    late AppState s;
    late RecurringBill b;
    setUp(() async {
      s = await fresh();
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-01'));
      b = s.bills.single;
    });

    test('paid part: still due with the rest left; the rest finishes it', () async {
      expect(b.daysLeft(s.now()), lessThan(0)); // 1 Nov, unpaid
      await s.payBill(b, 600, billTotal: 1240);
      expect(s.billPaidSoFar(b), 600);
      expect(s.billLeft(b), 640);
      expect(s.billsDue.map((x) => x.id), contains(b.id)); // still due
      await s.payBill(b, 640);
      expect(s.billLeft(b), 0);
      expect(b.partTotal, 0);
      expect(b.lastPaid, '2026-11-29');
      expect(b.nextDue(s.now()), DateTime(2026, 12, 1)); // next month's
      expect(s.expenses.map((e) => e.amount), containsAll([600.0, 640.0]));
    });

    test('paid all in one go works as before', () async {
      await s.payBill(b, 1240, billTotal: 1240);
      expect(b.partTotal, 0);
      expect(b.lastPaid, '2026-11-29');
    });

    test('undo a part puts the bill back; deleting a part lowers what is paid', () async {
      final e = await s.payBill(b, 600, billTotal: 1240);
      await s.undoPayBill(b, e);
      expect(b.partTotal, 0);
      expect(s.expenses, isEmpty);
      final e2 = await s.payBill(b, 500, billTotal: 1240);
      await s.payBill(b, 200);
      expect(s.billLeft(b), 540);
      await s.deleteExpense(e2);
      expect(s.billLeft(s.bills.single), 1040);
      await s.deleteExpense(s.expenses.single);
      expect(s.bills.single.partTotal, 0); // all parts gone: plain unpaid
    });

    test('backup keeps a bill that is half paid', () async {
      await s.payBill(b, 600, billTotal: 1240);
      final m = s.bills.single.toMap();
      expect(RecurringBill.fromMap(m).partTotal, 1240);
    });
  });

  testWidgets('one Add: the sheet lists everything and opens each', (t) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en', 'simpleMode': false});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 29, 10);
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const HomeShell())));
    await t.pump();
    await t.tap(find.text('＋ Record money paid'));
    await t.pumpAndSettle();
    await t.tap(find.text('Set up something new'));
    await t.pumpAndSettle();
    expect(find.text('What do you want to add?'), findsOneWidget);
    await t.tap(find.text('More options'));
    await t.pumpAndSettle();
    for (final x in ['Expense', 'Recurring bill', 'Paid a helper', 'Helper', 'Grocery list',
      'Vegetable list', 'Several days', 'Speak to tell', 'Appliances']) {
      expect(find.text(x), findsWidgets, reason: x);
    }
    await t.tap(find.text('Recurring bill'));
    await t.pumpAndSettle();
    expect(find.text('Add a bill'), findsWidgets);
  });
}
