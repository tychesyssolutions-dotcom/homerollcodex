// Negative testing: bad input should be refused with a message, never crash
// or quietly save nonsense.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/backup_crypto.dart';
import 'package:ghar_hisab/bill_scan.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/numbers.dart';
import 'package:ghar_hisab/screens/home_vault_screen.dart';
import 'package:ghar_hisab/screens/widgets.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:ghar_hisab/voice_parse.dart';
import 'package:ghar_hisab/whatif.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('numbers', () {
    test('junk is not a number', () {
      for (final t in ['', ' ', 'abc', 'NaN', 'Infinity', '-Infinity', '1e400', '1.2.3', '₹', '--5']) {
        expect(parseNum(t), isNull, reason: t);
      }
    });
    test('amounts: negative and huge refused, real ones kept', () {
      expect(parseAmount('-500'), isNull);
      expect(parseAmount('500000000'), isNull);
      expect(parseAmount('1,200'), 1200);
      expect(parseAmount('₹ 450'), 450);
      expect(parseAmount('౧౨౦౦'), 1200);
      expect(parseAmount('१२००'), 1200);
      expect(parseAmount('0'), 0);
    });
    test('field messages', () {
      expect(amountError('en', ''), isNull);
      expect(amountError('en', '1,240'), isNull);
      expect(amountError('en', 'abc'), isNotNull);
      expect(amountError('en', '-5'), isNotNull);
      expect(amountError('en', '99999999'), contains('too big'));
    });
  });

  group('speech and scan', () {
    test('nothing understood: no crash, nothing filled', () {
      final r = parseExpenseSpeech('hmm okay', parseNumber);
      expect(r.category, isNull);
      expect(r.amount, isNull);
      expect(parseExpenseSpeech('', parseNumber).category, isNull);
    });
    test('a bill photo with no total', () {
      expect(scanTotal([]), isNull);
      expect(scanTotal(['Thank you', 'Visit again', '']), isNull);
    });
  });

  group('backup refuses broken expenses and bills', () {
    String file({List<Expense> e = const [], List<RecurringBill> b = const []}) => encodeBackup(
        vendors: const [], entries: const [], payments: const [], expenses: e, bills: b,
        lang: 'en', exportedAt: DateTime(2026, 11, 27));
    RecurringBill bill({int dueDay = 5, int every = 0, String since = '2026-11-01', String paid = ''}) =>
        RecurringBill(id: 1, category: 'rent', dueDay: dueDay, everyDays: every, since: since, lastPaid: paid);

    test('good file passes', () {
      final d = parseBackup(file(
          e: [Expense(id: 1, date: '2026-11-27', category: 'petrol', amount: 500)],
          b: [bill(), bill(dueDay: 0, every: 45)..id = 2]));
      expect(d.bills!.length, 2);
    });
    for (final (name, b) in [
      ('no due day', bill(dueDay: 0)),
      ('due day 32', bill(dueDay: 32)),
      ('both kinds', bill(dueDay: 5, every: 30)),
      ('every -3 days', bill(dueDay: 0, every: -3)),
      ('broken start date', bill(since: 'yesterday')),
      ('broken paid date', bill(paid: '27/11/2026')),
    ]) {
      test('bill: $name', () => expect(() => parseBackup(file(b: [b])), throwsA(isA<BackupException>())));
    }
    test('a bill added after its due day is due next month, not late', () {
      final b = RecurringBill(category: 'electricity', dueDay: 1, since: '2026-11-29');
      expect(b.nextDue(DateTime(2026, 11, 29)), DateTime(2026, 12, 1));
      expect(b.daysLeft(DateTime(2026, 11, 29)), 2);
    });
    test('due on the 31st: February uses the 28th', () {
      final b = bill(dueDay: 31);
      expect(b.nextDue(DateTime(2027, 2, 10)), DateTime(2027, 2, 28));
      expect(b.nextDue(DateTime(2027, 4, 10)), DateTime(2027, 4, 30));
    });
    test('negative expense', () {
      expect(() => parseBackup(file(e: [Expense(id: 1, date: '2026-11-27', category: 'x', amount: -5)])),
          throwsA(isA<BackupException>()));
    });
    test('not a backup at all', () {
      for (final t in ['', 'hello', '[]', '{}', '{"app":"other"}']) {
        expect(() => parseBackup(t), throwsA(isA<BackupException>()), reason: t);
      }
    });
  });

  group('bills and expenses', () {
    late AppState s;
    setUp(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 27);
      await s.saveBill(RecurringBill(category: 'electricity', dueDay: 28, since: '2026-11-01'));
    });

    test('deleting the payment makes the bill due again', () async {
      final b = s.bills.single;
      final e = await s.payBill(b, 1240);
      expect(s.billsDue, isEmpty);
      await s.deleteExpense(e);
      expect(s.bills.single.lastPaid, '');
      expect(s.billsDue.length, 1);
    });

    test('undo after the bill was deleted does not bring it back', () async {
      final b = s.bills.single;
      final e = await s.payBill(b, 1240);
      await s.deleteBill(b);
      await s.undoPayBill(b, e);
      expect(s.bills, isEmpty);
      expect(s.expenses, isEmpty);
    });
  });

  testWidgets('amount dialog: "1,200" and Telugu digits save (used to crash)', (t) async {
    ({double value, String note})? got;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme('en'),
      home: Builder(
          builder: (c) => TextButton(
              onPressed: () async =>
                  got = await askNumber(c, lang: 'en', title: 'Pay', label: 'Amount'),
              child: const Text('open'))),
    ));
    for (final (typed, want) in [('1,200', 1200.0), ('౫౦౦', 500.0)]) {
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), typed);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(got?.value, want, reason: typed);
    }
    // Junk and huge: refused with a message, dialog stays.
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '50000000');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.textContaining('too big'), findsOneWidget);
  });

  group('appliance part warranties negative & crash', () {
    test('corrupt part_warranties JSON never crashes', () {
      for (final raw in ['not json', '{}', '[123]', '[{"part":"","until":"2030-01-01"}]']) {
        final a = Appliance.fromMap({'name': 'AC', 'since': '2026-12-01', 'part_warranties': raw});
        expect(a.partWarranties, isEmpty, reason: raw);
      }
      final badDate = PartWarranty(part: 'PCB', until: 'bad-date');
      expect(badDate.daysLeft(DateTime(2026, 12, 4)), isNull);
    });

    testWidgets('ApplianceForm handles malformed part date & refuses empty part name', (t) async {
      late AppState s;
      await t.runAsync(() async {
        SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
        final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
            singleInstance: false);
        s = AppState(db, await SharedPreferences.getInstance());
        s.now = () => DateTime(2026, 12, 4);
      });
      final a = Appliance(
        name: 'AC',
        kind: 'ac',
        since: '2026-12-01',
        partWarranties: [PartWarranty(part: 'PCB', until: 'not-a-date')],
      );
      await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: ApplianceForm(edit: a)),
      ));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.textContaining('PCB'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('PCB'), findsOneWidget);

      await t.ensureVisible(find.text('Add part warranty'));
      await t.tap(find.text('Add part warranty'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add').last);
      await t.pumpAndSettle();
      expect(find.text('Enter a part name'), findsOneWidget);

      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Part / extended warranty'), findsNothing);
    });
  });

  group('bounty regression tests', () {
    test('interval bill paid late reopens when payment expense is deleted', () async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      final s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 4, 3);
      await s.saveBill(
          RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-15'));
      final exp = await s.payBill(s.bills.single, 900);
      expect(s.bills.single.lastPaid, '2026-04-03');
      await s.deleteExpense(exp);
      expect(s.bills.single.lastPaid, '');
    });

    test('card setStatement upward edit reopens settled card as due', () async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      final s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 4, 20);
      await s.saveBill(
          RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-04-01'));
      await s.setStatement(s.bills.single, 10000, 500);
      await s.payCard(s.bills.single, 10000);
      expect(s.cardNow(s.bills.single).state, CardState.waiting);
      s.now = () => DateTime(2026, 4, 25);
      await s.setStatement(s.bills.single, 12000, 600);
      final now = s.cardNow(s.bills.single);
      expect(now.state, CardState.due);
      expect(now.left, 2000);
    });

    test('whatIf composes sequential changes & daysPerMonth respects weeklyOff', () {
      final milk = Vendor(id: 1, name: 'Milk', kind: VendorKind.delivery, rate: 60, defaultQty: 1, weeklyOff: 7, startDate: '2026-01-01');
      expect(daysPerMonth(milk), closeTo(30 * 6 / 7, 0.01));
      final base = WiMonth(helpers: usualMonthly(milk, DateTime(2026, 12, 4)), groceries: 0, expenses: 0);
      final res = whatIf(
        base,
        [
          const WiChange(WiKind.salary, 70, label: 'raise', vendorId: 1),
          const WiChange(WiKind.letGo, 0, label: 'drop', vendorId: 1),
        ],
        [milk],
        DateTime(2026, 12, 4),
      );
      expect(res.after.helpers, 0);
    });

    test('voice_parse ignores digits in helper name & prefers explicit reminder time', () {
      final v = Vendor(id: 1, name: 'Milk 2', kind: VendorKind.delivery, rate: 60, defaultQty: 1, startDate: '2026-01-01');
      final paid = parseVoice('Paid Milk 2 500', [v]);
      expect(paid.action, VoiceAction.paid);
      expect(paid.number, 500);
      final came = parseVoice('Milk 2 came', [v]);
      expect(came.action, VoiceAction.mark);
      final rem = parseReminder('Remind me to pay 500 at 6 in the evening', DateTime(2026, 12, 4));
      expect(rem?.minutes, 18 * 60);
    });

    test('unlockBackup rejects out-of-bounds iterations', () async {
      await expectLater(
        unlockBackup('{"locked":1,"iterations":10,"salt":"AA==","nonce":"AA==","mac":"AA==","data":"AA=="}', 'pw'),
        throwsFormatException,
      );
    });

    test('dhobi same-day price change does not alter earlier paid bundle', () async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      final s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 12, 5, 9);
      await s.addVendor(const Vendor(
        name: 'Dhobi',
        presetKey: 'dhobi',
        kind: VendorKind.dhobi,
        rate: 10,
        itemRates: {'shirt': 10},
        startDate: '2026-12-01',
      ));
      var v = s.vendors.single;
      await s.addDhobi(v, DayStatus.given, 5, items: {'shirt': 5});
      await s.recordPaid(v, 50);
      expect(s.outstandingFor(v), 0);

      // Same day evening: shirt rate increases to ₹15, 2 more shirts given.
      s.now = () => DateTime(2026, 12, 5, 19);
      await s.updateVendor(v.copyWith(itemRates: {'shirt': 15}));
      v = s.vendors.single;
      await s.addDhobi(v, DayStatus.given, 2, items: {'shirt': 2});
      expect(s.billFor(v, DateTime(2026, 12)).gross, 80); // 50 + 30, not 75 + 30
      expect(s.outstandingFor(v), 30);
    });

    test('toggling paysDaily preserves past month unpaid balance', () async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      final s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 12, 2);
      await s.addVendor(const Vendor(
        name: 'Milk',
        presetKey: 'milk',
        kind: VendorKind.delivery,
        rate: 60,
        defaultQty: 1,
        unit: 'L',
        paysDaily: false,
        startDate: '2026-11-01',
      ));
      var v = s.vendors.single;
      await s.ensureMonth(DateTime(2026, 11));
      expect(s.previousBalanceFor(v, DateTime(2026, 12)), 1800);

      // Switch to paysDaily in December; November's ₹1,800 must remain due.
      await s.updateVendor(v.copyWith(paysDaily: true));
      v = s.vendors.single;
      expect(s.previousBalanceFor(v, DateTime(2026, 12)), 1800);
    });
  });
}
