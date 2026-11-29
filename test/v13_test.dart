// Unpaid leave, the bill in words, contacts, society maintenance, busy Today.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/contacts.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_card.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const maid = Vendor(id: 1, name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
    salary: 3000, paidLeaves: 2, startDate: '2026-11-01');

DayEntry day(int d, DayStatus st) =>
    DayEntry(vendorId: 1, date: '2026-11-${'$d'.padLeft(2, '0')}', status: st);

MonthBill bill(List<DayEntry> e) => computeBill(
    vendor: maid, year: 2026, month: 11, entries: e, payments: const [], upTo: DateTime(2026, 11, 30));

void main() {
  sqfliteFfiInit();

  group('unpaid leave', () {
    test('always cut, and paid leaves stay for absences', () {
      final b = bill([day(3, DayStatus.unpaidLeave), day(5, DayStatus.skipped), day(6, DayStatus.skipped)]);
      // ₹3,000 / 30 days = ₹100 a day. 2 absences covered; unpaid leave cut.
      expect(b.unpaidLeaveDays, 1);
      expect(b.unpaidLeaveCut, 100);
      expect(b.deduction, 100);
      expect(b.gross, 2900);
      expect(b.absences, 2);
    });
    test('a third absence is cut too, separately from unpaid leave', () {
      final b = bill([
        day(3, DayStatus.unpaidLeave),
        day(5, DayStatus.skipped), day(6, DayStatus.skipped), day(7, DayStatus.skipped),
      ]);
      expect(b.deduction, 200);
      expect(b.unpaidLeaveCut, 100);
      expect(b.unpaidAbsences, 2); // 1 beyond paid leaves + 1 unpaid leave
      final rows = billRows(b, 'en');
      expect(rows.map((r) => r.label), contains('Unpaid leave: 1'));
      expect(rows.firstWhere((r) => r.label.startsWith('Leaves')).value, '− ₹100');
    });
  });

  test('the bill in words', () {
    final b = bill([day(3, DayStatus.unpaidLeave), day(5, DayStatus.skipped),
      day(6, DayStatus.skipped), day(7, DayStatus.skipped)]);
    final why = billExplain(b, 'en', previous: 250);
    expect(why, contains('Salary ₹3,000 for 30 days = ₹100 a day.'));
    expect(why, contains('3 days absent. 2 are paid leaves, so 1 cut: 1 × ₹100.'));
    expect(why, contains('1 day unpaid leave (agreed): 1 × ₹100 = ₹100 cut.'));
    expect(why.last, contains('₹250 not paid from earlier bills'));
    expect(billExplain(bill([day(5, DayStatus.skipped)]), 'en'),
        contains('1 day absent, all covered by paid leaves: nothing cut.'));
  });

  test('society maintenance and water bill are kinds of their own', () {
    expect(expenseCat('society').emoji, '🏢');
    expect(expenseCat('water').name('en'), 'Water bill');
    expect(parseExpenseSpeech('society maintenance 3500', (t) => 3500).category, 'society');
  });

  group('contacts', () {
    test('dialable numbers', () {
      expect(dialable('98480 12345'), '9848012345');
      expect(dialable('+91 98480-12345'), '+919848012345');
      expect(dialable('108'), '108');
      expect(dialable('ab'), isNull);
      expect(dialable(''), isNull);
    });

    test('saved, deleted to the bin, brought back; kept in backups', () async {
      SharedPreferences.setMockInitialValues({'onboarded': false, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      final s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 30);
      await s.saveContact(HomeContact(name: 'Ramesh', role: 'Plumber', phone: '98480 12345'));
      await s.saveContact(HomeContact(name: 'Dr. Lakshmi', phone: '040 2345 6789', group: 'health'));
      expect(s.contacts.map((c) => c.name), ['Dr. Lakshmi', 'Ramesh']); // A–Z
      final bin = await s.deleteContact(s.contacts.last);
      expect(s.contacts.length, 1);
      await s.restoreFromBin(bin);
      expect(s.contacts.length, 2);

      final file = encodeBackup(
          vendors: const [], entries: const [], payments: const [], contacts: s.contacts,
          lang: 'en', exportedAt: DateTime(2026, 11, 30));
      final back = parseBackup(file);
      expect(back.contacts!.map((c) => c.role), contains('Plumber'));
      expect(() => parseBackup(file.replaceAll('98480 12345', 'x')), throwsA(isA<BackupException>()));
    });
  });

  testWidgets('busy day: needs attention shows 2 and See all; helpers come before Next 7 days',
      (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en', 'simpleMode': false});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 29, 10);
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 5000, startDate: '2026-11-01'));
      for (final (c, d) in [('electricity', 30), ('rent', 1), ('phone', 1), ('gas', 30)]) {
        await s.saveBill(RecurringBill(category: c, amount: 1000, dueDay: d, since: '2026-11-01'));
      }
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const HomeShell())));
    await t.pump();
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.text('Paid'), findsNWidgets(2)); // only the top 2
    expect(find.text('See all ›'), findsOneWidget);
    final helperY = t.getTopLeft(find.text('Maid').first).dy;
    final weekY = t.getTopLeft(find.text('Next 7 days')).dy;
    expect(helperY, lessThan(weekY));
    await t.tap(find.text('See all ›'));
    await t.pumpAndSettle();
    expect(find.text('Paid'), findsNWidgets(4));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
