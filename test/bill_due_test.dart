// Monthly bills: a payment covers the due date it was made for, across
// month ends. (Bug: paying on 30 Nov for the bill due 1 Dec left it "due
// tomorrow", and paying again added a second expense.)
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> fresh(DateTime t, {bool onboarded = false}) async {
  SharedPreferences.setMockInitialValues({'onboarded': onboarded, 'lang': 'en', 'simpleMode': false});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  return s;
}

void main() {
  sqfliteFfiInit();

  group('which due date a payment covers', () {
    test('due tomorrow in the next month, paid today: gone until next month', () async {
      final s = await fresh(DateTime(2026, 11, 30, 10));
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29'));
      final b = s.bills.single;
      expect(b.nextDue(s.now()), DateTime(2026, 12, 1));
      expect(s.billsDue, hasLength(1));
      await s.payBill(b, 1240);
      expect(s.bills.single.paidDue, '2026-12-01');
      expect(s.bills.single.nextDue(s.now()), DateTime(2027, 1, 1));
      expect(s.billsDue, isEmpty);
      expect(billsDueSoon(s.bills, s.now(), days: 3), isEmpty);
      expect(s.upcoming.where((u) => u.title == 'Electricity'), isEmpty);
      expect(s.alertsNow().where((a) => a.title.contains('Electricity')).single.when,
          DateTime(2026, 12, 31, 9)); // reminder for January's
    });

    test('late bill paid: that one is covered, the next month stays due', () async {
      final s = await fresh(DateTime(2026, 11, 29));
      await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 1, since: '2026-10-01'));
      expect(s.bills.single.daysLeft(s.now()), -28); // 1 Nov, late
      await s.payBill(s.bills.single, 15000);
      expect(s.bills.single.paidDue, '2026-11-01');
      expect(s.bills.single.nextDue(s.now()), DateTime(2026, 12, 1)); // December's: really due
    });

    test('paid a few days early or late in the same month', () async {
      for (final (paidOn, due) in [(DateTime(2026, 11, 20), 25), (DateTime(2026, 11, 10), 5)]) {
        final s = await fresh(paidOn);
        await s.saveBill(RecurringBill(category: 'phone', amount: 699, dueDay: due, since: '2026-10-01'));
        await s.payBill(s.bills.single, 699);
        expect(s.bills.single.nextDue(s.now()), DateTime(2026, 12, due), reason: '$paidOn');
      }
    });

    test('undo puts the bill back exactly; part payments finish the right due date', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29'));
      final e = await s.payBill(s.bills.single, 1240);
      await s.undoPayBill(s.bills.single, e);
      expect(s.bills.single.paidDue, '');
      expect(s.bills.single.nextDue(s.now()), DateTime(2026, 12, 1));
      await s.payBill(s.bills.single, 600, billTotal: 1240);
      expect(s.billsDue, hasLength(1)); // part: still due
      await s.payBill(s.bills.single, 640);
      expect(s.bills.single.nextDue(s.now()), DateTime(2027, 1, 1));
      expect(s.billsDue, isEmpty);
    });

    test('older data with only the payment day is read the same way', () {
      final b = RecurringBill(category: 'rent', dueDay: 1, since: '2026-01-01', lastPaid: '2026-11-30');
      expect(b.nextDue(DateTime(2026, 11, 30)), DateTime(2027, 1, 1)); // paid for 1 Dec
      final late = RecurringBill(category: 'rent', dueDay: 1, since: '2026-01-01', lastPaid: '2026-11-03');
      expect(late.nextDue(DateTime(2026, 11, 3)), DateTime(2026, 12, 1)); // paid for 1 Nov
    });

    test('calendar: only the bill due now can be paid', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29'));
      expect(s.eventsIn(DateTime(2026, 12))[1]!.single.kind, 'bill');
      expect(s.eventsIn(DateTime(2027, 1))[1]!.single.kind, 'billLater');
      await s.payBill(s.bills.single, 1240);
      expect(s.eventsIn(DateTime(2026, 12))[1]!.single.kind, 'billPaid');
      expect(s.eventsIn(DateTime(2027, 1))[1]!.single.kind, 'bill');
    });
  });

  testWidgets('Today: tap Paid on the reminder → it goes away, one expense only', (t) async {
    t.view.physicalSize = const Size(1080, 3200);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 11, 30, 10), onboarded: true);
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29'));
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const HomeShell())));
    await t.pump();
    expect(find.text('Needs attention'), findsOneWidget);
    await t.tap(find.text('Paid'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(s.expenses, hasLength(1));
    expect(find.text('Needs attention'), findsNothing); // gone
    expect(find.text('Paid'), findsNothing); // nothing to tap twice
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
