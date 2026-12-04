// Negative testing: bad input should be refused with a message, never crash
// or quietly save nonsense.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/bill_scan.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/numbers.dart';
import 'package:ghar_hisab/screens/home_vault_screen.dart';
import 'package:ghar_hisab/screens/widgets.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:ghar_hisab/voice_parse.dart';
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
}
