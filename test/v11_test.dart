// Version 1.1: reminders, needs attention, next 7 days, what-if, ask by voice.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/attention.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/screens/whatif_screen.dart';
import 'package:ghar_hisab/screens/widgets.dart' show pickBillDay;
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/voice_parse.dart';
import 'package:ghar_hisab/whatif.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const maid = Vendor(id: 1, name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
    salary: 5000, startDate: '2026-10-01');
const milk = Vendor(id: 2, name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery,
    rate: 80, defaultQty: 1, unit: 'L', startDate: '2026-10-01');

void main() {
  sqfliteFfiInit();

  group('pay days and reminder times', () {
    test('next pay day: today counts; otherwise this or next month', () {
      expect(nextPayDay(maid, DateTime(2026, 11, 29)), DateTime(2026, 12, 1));
      expect(nextPayDay(maid, DateTime(2026, 12, 1)), DateTime(2026, 12, 1));
      final m10 = maid.copyWith(billStartDay: 10);
      expect(nextPayDay(m10, DateTime(2026, 11, 5)), DateTime(2026, 11, 10));
    });
    test('bill reminder: 9 AM the day before, else 9 AM on the day, else none', () {
      final due = DateTime(2026, 11, 30);
      expect(billAlertTime(due, DateTime(2026, 11, 28, 20)), DateTime(2026, 11, 29, 9));
      expect(billAlertTime(due, DateTime(2026, 11, 29, 10)), DateTime(2026, 11, 30, 9));
      expect(billAlertTime(due, DateTime(2026, 11, 30, 10)), isNull);
    });
    test('pay reminder after 9 AM on pay day moves to the next month', () {
      expect(payAlertTime(maid, DateTime(2026, 12, 1, 8)), DateTime(2026, 12, 1, 9));
      expect(payAlertTime(maid, DateTime(2026, 12, 1, 10)), DateTime(2027, 1, 1, 9));
    });
    test('daily payers and stopped helpers get no pay day', () {
      final t = DateTime(2026, 11, 29);
      expect(paidMonthly(maid, t), isTrue);
      expect(paidMonthly(maid.copyWith(paysDaily: true), t), isFalse);
      expect(paidMonthly(maid.copyWith(endDate: '2026-11-20'), t), isFalse);
    });
  });

  test('next 7 days: bills and pay days, soonest first, nothing beyond', () {
    final bills = [
      RecurringBill(id: 1, category: 'electricity', amount: 1200, dueDay: 30, since: '2026-11-01'),
      RecurringBill(id: 2, category: 'rent', amount: 15000, dueDay: 15, since: '2026-11-01'),
      RecurringBill(id: 3, category: 'gas', amount: 905, everyDays: 45, lastPaid: '2026-10-22', since: '2026-10-01'),
    ];
    final u = upcomingEvents(
        today: DateTime(2026, 11, 29),
        bills: bills,
        vendors: [maid],
        lang: 'en',
        title: (v) => v.name,
        estimate: (_) => 5000);
    expect([for (final x in u) x.title], ['Electricity', 'Maid', 'Gas']);
    expect(u.first.approx, isTrue);
    expect(u[1].amount, 5000);
  });

  group('what if', () {
    final today = DateTime(2026, 11, 29);
    const base = WiMonth(helpers: 7400, groceries: 4000, expenses: 20000);
    test('a raise and more milk add up; a purchase counts once', () {
      final r = whatIf(base, const [
        WiChange(WiKind.salary, 5500, vendorId: 1),
        WiChange(WiKind.qty, 1.5, vendorId: 2),
        WiChange(WiKind.purchase, 30000),
      ], [maid, milk], today);
      expect(r.perMonth, 500 + 0.5 * 80 * 30);
      expect(r.perYear, (500 + 1200) * 12 + 30000);
      expect(r.after.helpers, 7400 + 1700);
      expect(r.oneTime, 30000);
    });
    test('groceries 20% less; hire and a new monthly cost', () {
      final r = whatIf(base, const [
        WiChange(WiKind.grocery, 20),
        WiChange(WiKind.hire, 3000, label: 'Cook'),
        WiChange(WiKind.monthly, 500),
      ], [maid, milk], today);
      expect(r.after.groceries, 3200);
      expect(r.after.helpers, 10400);
      expect(r.after.expenses, 20500);
      expect(r.perMonth, -800 + 3000 + 500);
    });
    test('milk only on some days counts those days', () {
      final mwf = milk.copyWith(workDays: 1 | 4 | 16); // Mon, Wed, Fri
      expect(daysPerMonth(mwf), closeTo(30 * 3 / 7, 0.001));
      expect(usualMonthly(milk, today), 2400);
      expect(usualMonthly(maid, today), 5000);
    });
    test('nothing changes when the helper is gone; never below zero', () {
      final r = whatIf(const WiMonth(groceries: 100), const [
        WiChange(WiKind.salary, 9000, vendorId: 99),
        WiChange(WiKind.grocery, 300),
      ], [maid], today);
      expect(r.perMonth, -100);
      expect(r.after.groceries, 0);
    });
  });

  group('asking by voice', () {
    test('questions are understood in all three languages', () {
      for (final t in ['How much did I spend this month?', 'ఈ నెల ఎంత ఖర్చు అయింది', 'इस महीने कितना ख़र्च हुआ']) {
        expect(parseVoice(t, [maid]).action, VoiceAction.askSpend, reason: t);
      }
      for (final t in ["What's due this week?", 'ఈ వారం ఏం కట్టాలి', 'इस हफ्ते क्या भरना है']) {
        expect(parseVoice(t, [maid]).action, VoiceAction.askWeek, reason: t);
      }
      for (final t in ['Who do I still have to pay?', 'ఇంకా ఎవరికి ఇవ్వాలి', 'किसको देना है']) {
        expect(parseVoice(t, [maid]).action, VoiceAction.askDue, reason: t);
      }
    });
    test('telling still works: questions do not swallow it', () {
      expect(parseVoice('Gave the maid five hundred', [maid]).action, VoiceAction.paid);
      expect(parseVoice("maid didn't come", [maid]).action, VoiceAction.mark);
    });
  });

  group('with the app', () {
    late AppState s;
    Future<void> setUp0(WidgetTester t, {bool simple = false}) async {
      await t.runAsync(() async {
        SharedPreferences.setMockInitialValues(
            {'onboarded': true, 'lang': 'en', 'simpleMode': simple, 'monthlyBudget': 20000.0});
        final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
            singleInstance: false);
        s = AppState(db, await SharedPreferences.getInstance());
        s.now = () => DateTime(2026, 11, 29, 8);
        await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
            salary: 5000, startDate: '2026-10-01'));
        await s.saveBill(RecurringBill(
            category: 'electricity', amount: 1200, dueDay: 30, since: '2026-11-01'));
        await s.ensureMonths([DateTime(2026, 10), DateTime(2026, 11)]);
      });
    }

    Widget app() => ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const HomeShell()));

    Future<void> done(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    }

    testWidgets('Today: needs attention (bill + October unpaid) and next 7 days', (t) async {
      t.view.physicalSize = const Size(1080, 4000);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);
      await setUp0(t);
      expect(s.payDue.values.single, 5000); // October not paid
      await t.pumpWidget(app());
      await t.pump();
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('Electricity'), findsWidgets);
      expect(find.text('Maid: earlier bill not paid'), findsOneWidget);
      expect(find.text('Next 7 days'), findsOneWidget);
      expect(find.text('🧹 Maid'), findsOneWidget); // pay day 1 Dec
      await done(t);
    });

    testWidgets('alerts: bill the day before, maid on pay day; switches turn them off', (t) async {
      await setUp0(t);
      final a = s.alertsNow();
      expect(a.map((x) => x.when), containsAll([DateTime(2026, 11, 29, 9), DateTime(2026, 12, 1, 9)]));
      expect(a.first.title, contains('Electricity is due tomorrow'));
      await t.runAsync(() => s.setBillAlerts(false));
      expect(s.alertsNow().length, 1);
      await t.runAsync(() => s.setPayAlerts(false));
      expect(s.alertsNow(), isEmpty);
    });

    testWidgets('answers read out: spent, owed, this week', (t) async {
      await setUp0(t);
      expect(s.answerSpent(), startsWith('This month you spent'));
      expect(s.answerSpent(), contains('left of your budget'));
      expect(s.answerOwed(), contains('Maid'));
      expect(s.answerWeek(), contains('Electricity'));
      expect(s.answerWeek(), contains('1 Dec'));
    });

    testWidgets('what-if screen: add a raise, see the difference', (t) async {
      t.view.physicalSize = const Size(1080, 4000);
      t.view.devicePixelRatio = 2.5;
      addTearDown(t.view.reset);
      await setUp0(t);
      await t.pumpWidget(ChangeNotifierProvider.value(
          value: s, child: MaterialApp(theme: buildTheme('en'), home: const WhatIfScreen())));
      await t.pump();
      await t.tap(find.text('Change a salary or rate'));
      await t.pumpAndSettle();
      await t.tap(find.text('🧹 Maid'));
      await t.pumpAndSettle();
      await t.tap(find.text('+₹500'));
      await t.pump();
      await t.tap(find.text('Add'));
      await t.pumpAndSettle();
      expect(find.text('+₹500'), findsOneWidget); // every month
      expect(find.text('▲ ₹500'), findsNWidgets(2)); // the maid's line and the total
      expect(find.textContaining('+₹6,000 in a year'), findsOneWidget);
    });
  });

  test('after a restart, expenses and monthly bills are still there', () async {
    SharedPreferences.setMockInitialValues({'onboarded': false, 'lang': 'en'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final prefs = await SharedPreferences.getInstance();
    final a = AppState(db, prefs);
    await a.saveBill(RecurringBill(category: 'electricity', dueDay: 1, since: '2026-11-29'));
    await a.saveExpense(Expense(date: '2026-11-29', category: 'petrol', amount: 500));
    // A fresh app on the same database (what a restart does).
    final b = AppState(db, prefs);
    expect(b.bills, isEmpty);
    await b.reloadFromDb();
    expect(b.bills.length, 1);
    expect(b.expenses.single.amount, 500);
  });

  testWidgets('bill due day: the picker goes to 31; the helper bill start stays at 28', (t) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    int? picked;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme('en'),
      home: Builder(
        builder: (c) => Column(children: [
          TextButton(
              onPressed: () async => picked = await pickBillDay(c, 'en', 5, maxDay: 31, titleKey: 'expWhenDue'),
              child: const Text('bill')),
          TextButton(onPressed: () => pickBillDay(c, 'en', 1), child: const Text('helper')),
        ]),
      ),
    ));
    await t.tap(find.text('bill'));
    await t.pumpAndSettle();
    expect(find.text('31'), findsOneWidget);
    expect(find.textContaining('shorter months'), findsOneWidget);
    await t.tap(find.text('31'));
    await t.pumpAndSettle();
    expect(picked, 31);
    final b = RecurringBill(category: 'rent', dueDay: picked!, since: '2026-11-01');
    expect(b.nextDue(DateTime(2026, 11, 5)), DateTime(2026, 11, 30)); // November: the 30th
    await t.tap(find.text('helper'));
    await t.pumpAndSettle();
    expect(find.text('28'), findsOneWidget);
    expect(find.text('29'), findsNothing);
  });
}
