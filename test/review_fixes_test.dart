// Fixes from an outside review: each case as the reviewer described it.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/today_screen.dart';
import 'package:ghar_hisab/screens/vendor_detail_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/whatif.dart';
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

  group('gas refill paid in two parts', () {
    test('deleting the first part leaves the rest owed', () async {
      final s = await fresh(DateTime(2026, 4, 1));
      await s.saveBill(RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-15'));
      final first = await s.payBill(s.bills.single, 500, billTotal: 900);
      s.now = () => DateTime(2026, 4, 5);
      await s.payBill(s.bills.single, 400, billTotal: 900);
      expect(s.billLeft(s.bills.single), 0);
      await s.deleteExpense(first);
      expect(s.billLeft(s.bills.single), 500);
      expect(s.bills.single.lastPaid, isNot('2026-04-05')); // not counted as refilled
    });

    test('deleting an older refill does not reopen a later one', () async {
      final s = await fresh(DateTime(2026, 4, 1));
      await s.saveBill(RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-15'));
      final april = await s.payBill(s.bills.single, 900);
      s.now = () => DateTime(2026, 5, 20);
      await s.payBill(s.bills.single, 900);
      await s.deleteExpense(april);
      expect(s.bills.single.lastPaid, '2026-05-20');
      expect(s.billLeft(s.bills.single), 0);
    });
  });

  test('card statement raised after paying it: the rest is due on the same date', () async {
    final s = await fresh(DateTime(2026, 4, 20));
    await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-04-01'));
    await s.setStatement(s.bills.single, 3000, 150);
    s.now = () => DateTime(2026, 4, 25);
    await s.payCard(s.bills.single, 3000);
    expect(s.cardNow(s.bills.single).state, CardState.waiting);
    await s.setStatement(s.bills.single, 5000, 250);
    final now = s.cardNow(s.bills.single);
    expect(now.state, CardState.due);
    expect(now.left, 2000);
    expect(now.due, DateTime(2026, 5, 5));
  });

  group('EMI paid in parts', () {
    Future<AppState> loan() async {
      final s = await fresh(DateTime(2026, 11, 2));
      await s.saveBill(RecurringBill(category: 'emi', loanKind: 'app', bank: 'X', amount: 10000,
          dueDay: 2, since: '2026-11-01', emiTotal: 12, emiBefore: 10));
      return s;
    }

    test('two halves are one EMI, and the loan is not finished', () async {
      final s = await loan();
      await s.payBill(s.loans.single, 5000, billTotal: 10000);
      await s.payBill(s.loans.single, 5000, billTotal: 10000);
      expect(s.emisPaid(s.loans.single), 11);
      expect(s.loanDone(s.loans.single), isFalse);
    });

    test('half an EMI is not counted yet', () async {
      final s = await loan();
      await s.payBill(s.loans.single, 5000, billTotal: 10000);
      expect(s.emisPaid(s.loans.single), 10);
    });

    test('whole EMIs still count one each', () async {
      final s = await loan();
      await s.payBill(s.loans.single, 10000);
      expect(s.emisPaid(s.loans.single), 11);
    });
  });

  test('money paid out counts a milkman paid on delivery', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01', paysDaily: true));
    expect(s.helperPaidIn(DateTime(2026, 11)), 1800);
    expect(s.paidOutIn(DateTime(2026, 11)), 1800);
    expect(s.helpersMonth(DateTime(2026, 11)).paid, 1800);
  });

  test('a bill that is only a paid bonus counts as paid', () {
    const v = Vendor(id: 1, name: 'Dhobi', kind: VendorKind.dhobi, rate: 10, startDate: '2026-11-01');
    final b = computeBill(vendor: v, year: 2026, month: 11, entries: const [], payments: const [
      Payment(vendorId: 1, date: '2026-11-05', month: '2026-11', amount: 500, kind: PaymentKind.extra),
      Payment(vendorId: 1, date: '2026-11-06', month: '2026-11', amount: 500, kind: PaymentKind.settlement),
    ], upTo: DateTime(2026, 11, 30));
    expect(b.due, 0);
    expect(b.isPaid, isTrue);
  });

  test('Read aloud says the same total the Today screen shows, bills included', () async {
    final s = await fresh(DateTime(2026, 12, 3));
    await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
        salary: 3000, startDate: '2026-12-01'));
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1240, dueDay: 3, since: '2026-12-01'));
    expect(s.allDueNow(), greaterThan(s.totalDueNow())); // the bill is in it
    expect(voiceTotalText(s), contains(rupees(s.allDueNow())));
  });

  test('leaves used come from the bill running now, not the calendar month', () async {
    // 5 May, bill starts on the 10th: the bill running is 10 Apr – 9 May.
    final s = await fresh(DateTime(2026, 5, 5));
    await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
        salary: 3000, paidLeaves: 2, billStartDay: 10, startDate: '2026-03-01'));
    final v = s.vendors.single;
    await s.setDay(v, DateTime(2026, 5, 2), DayStatus.skipped);
    expect(s.billFor(v, s.currentPeriodMonth(v)).absences, 1);
    expect(s.billFor(v, DateTime(2026, 5)).absences, 0); // what the screen used to read
  });

  testWidgets('editing a payment to an empty amount shows an error and keeps it', (t) async {
    late AppState s;
    late Payment p;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
      p = await s.recordPaid(s.vendors.single, 1000);
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
            theme: buildTheme('en'),
            home: Builder(
                builder: (c) => Scaffold(
                    body: TextButton(
                        onPressed: () => editPaymentSheet(c, s, p), child: const Text('open')))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, '');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget); // still open
    expect(find.textContaining('number'), findsWidgets); // the error
    await t.enterText(find.byType(TextFormField).first, '0');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    expect(s.paymentsFor(s.vendors.single, DateTime(2026, 11)).single.amount, 1000);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  group('Reports and bills round the same way', () {
    Future<AppState> maid() async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 5000, startDate: '2026-11-01'));
      await s.setDay(s.vendors.single, DateTime(2026, 11, 10), DayStatus.skipped);
      return s;
    }

    test('whole rupees: ₹4,833 on both', () async {
      final s = await maid();
      final v = s.vendors.single;
      expect(s.billFor(v, DateTime(2026, 11)).gross, 4833);
      expect(s.helperSpend(v, DateTime(2026, 11)), 4833);
    });

    test('paise: ₹4,833.33 on both', () async {
      final s = await maid();
      await s.setWholeRupees(false);
      final v = s.vendors.single;
      expect(s.billFor(v, DateTime(2026, 11)).gross, 4833.33);
      expect(s.helperSpend(v, DateTime(2026, 11)), 4833.33);
    });
  });

  test('What-if days a month: working days less a weekly off', () {
    const milk = Vendor(id: 1, name: 'Milk', kind: VendorKind.delivery, rate: 60,
        startDate: '2026-01-01', workDays: 127, weeklyOff: 7);
    expect(daysPerMonth(milk), closeTo(30 * 6 / 7, 0.001));
    // Mon–Fri with Friday also marked off: 4 days a week.
    expect(daysPerMonth(milk.copyWith(workDays: 0x1F, weeklyOff: 5)), closeTo(30 * 4 / 7, 0.001));
    expect(daysPerMonth(milk.copyWith(workDays: 0, weeklyOff: 0)), 30);
  });

  for (final (note, chips) in [('Card', true), ('for Diwali', false)]) {
    testWidgets('edit payment saved as "$note", app now in Hindi: chips ${chips ? 'work' : 'hidden'}', (t) async {
      late AppState s;
      late Payment p;
      await t.runAsync(() async {
        s = await fresh(DateTime(2026, 11, 20));
        await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
            salary: 3000, startDate: '2026-11-01'));
        final v = s.vendors.single;
        await s.addPayment(v, DateTime(2026, 11), 1000, PaymentKind.advance, note: note);
        p = s.paymentsFor(v, DateTime(2026, 11)).single;
        await s.setLang('hi');
      });
      await t.pumpWidget(ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
              theme: buildTheme('hi'),
              home: Builder(
                  builder: (c) => Scaffold(
                      body: TextButton(
                          onPressed: () => editPaymentSheet(c, s, p), child: const Text('open')))))));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.byType(ChoiceChip), chips ? findsWidgets : findsNothing);
      if (chips) {
        final card = t.widget<ChoiceChip>(find.byType(ChoiceChip).at(2));
        expect(card.selected, isTrue); // English "Card" is still card
        await t.tap(find.byType(ChoiceChip).at(1)); // UPI
        await t.pump();
      }
      await t.tap(find.byType(FilledButton).last);
      await t.pumpAndSettle();
      expect(s.paymentsFor(s.vendors.single, DateTime(2026, 11)).single.note,
          chips ? 'UPI' : 'for Diwali');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });
  }
}
