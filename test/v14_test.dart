// My home (appliances, service, documents), repeating expenses, per-visit
// pay, an advance bigger than the bill.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_card.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/screens/home_vault_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': false, 'lang': 'en'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  return s;
}

void main() {
  sqfliteFfiInit();

  group('appliances', () {
    test('next service from the last service, else bought, else added', () {
      final a = Appliance(name: 'AC', serviceMonths: 6, since: '2026-01-10');
      expect(a.nextService(), DateTime(2026, 7, 10));
      a.bought = '2025-12-31';
      expect(a.nextService(), DateTime(2026, 6, 30)); // short month: last day
      a.lastService = '2026-06-14';
      expect(a.nextService(), DateTime(2026, 12, 14));
      expect(Appliance(name: 'TV', since: '2026-01-01').nextService(), isNull);
    });
    test('warranty days left and the bar', () {
      final a = Appliance(name: 'Fridge', bought: '2026-01-01', warrantyUntil: '2026-12-31', since: '2026-01-01');
      expect(a.warrantyDaysLeft(DateTime(2026, 12, 1)), 30);
      expect(a.warrantyUsed(DateTime(2026, 7, 2)), closeTo(0.5, 0.01));
      expect(a.warrantyDaysLeft(DateTime(2027, 1, 2)), -2);
    });

    test('a service with a cost becomes a Repairs expense and moves the next one on', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveAppliance(Appliance(name: 'Bedroom AC', kind: 'ac', serviceMonths: 6,
          lastService: '2026-06-01', since: '2026-01-01'));
      final a = s.appliances.single;
      expect(s.servicesDue().single.$2, DateTime(2026, 12, 1)); // due tomorrow
      await s.logService(a, ApplianceLog(applianceId: a.id!, date: '2026-11-30', what: 'Service', cost: 650),
          isService: true);
      expect(s.appliances.single.lastService, '2026-11-30');
      expect(s.servicesDue(), isEmpty);
      expect(s.expenses.single.category, 'repairs');
      expect(s.expenses.single.amount, 650);
      expect(s.upkeepCost(a), 650);
      await s.logService(a, ApplianceLog(applianceId: a.id!, date: '2026-11-30', what: 'Remote', cost: 0),
          isService: false);
      expect(s.expenses.length, 1); // free: no expense
      await s.deleteLog(s.logsFor(a).firstWhere((g) => g.cost == 650));
      expect(s.expenses, isEmpty);
    });

    test('deleted with its records, brought back from the bin', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveAppliance(Appliance(name: 'Geyser', kind: 'geyser', since: '2026-01-01'));
      final a = s.appliances.single;
      await s.logService(a, ApplianceLog(applianceId: a.id!, date: '2026-11-01', cost: 300), isService: false);
      final bin = await s.deleteAppliance(a);
      expect(s.appliances, isEmpty);
      expect(s.applianceLogs, isEmpty);
      await s.restoreFromBin(bin);
      expect(s.appliances.single.name, 'Geyser');
      expect(s.applianceLogs.single.cost, 300);
    });

    test('warranty ending and renewals show (until dismissed)', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveAppliance(Appliance(name: 'Washer', warrantyUntil: '2026-12-24', since: '2026-01-01'));
      await s.saveDocument(HomeDoc(title: 'Health insurance', kind: 'insurance', renewDate: '2026-12-10'));
      expect(s.warrantiesEnding().single.name, 'Washer');
      expect(s.renewalsDue().single.title, 'Health insurance');
      final a = s.appliances.single;
      await s.dismissNudge('warranty-${a.id}-${a.warrantyUntil}');
      expect(s.warrantiesEnding(), isEmpty);
      final titles = s.alertsNow().map((x) => x.title).toList();
      expect(titles.any((t) => t.contains('Health insurance')), isTrue);
    });
  });

  group('repeating expenses', () {
    test('months still due, at most 12', () {
      final r = RepeatExpense(category: 'travel', amount: 1500, lastMonth: '2026-09');
      expect(repeatMonthsDue(r, DateTime(2026, 11, 30)), [DateTime(2026, 10), DateTime(2026, 11)]);
      expect(repeatMonthsDue(RepeatExpense(category: 'x', amount: 1, lastMonth: '2020-01'),
          DateTime(2026, 11, 30)).length, 12);
    });

    test('old "same every month" becomes a bill that writes itself (once)', () async {
      var t = DateTime(2026, 11, 5);
      final s = await fresh(t);
      s.now = () => t;
      final e = Expense(date: '2026-11-05', category: 'travel', amount: 1500, note: 'School van');
      await s.saveExpense(e);
      await s.startRepeat(e); // as an older version made it
      t = DateTime(2027, 1, 3);
      await s.reloadFromDb();
      await s.reloadFromDb();
      expect(s.repeats, isEmpty);
      final b = s.bills.single;
      expect(b.writesItself, isTrue);
      expect(b.title('en'), 'School van');
      final van = s.expenses.where((x) => x.note == 'School van').map((x) => x.date).toList()..sort();
      expect(van, ['2026-11-05', '2026-12-01', '2027-01-01']);
      expect(s.nudges.first.text, contains('School van'));
      await s.dismissNudge(s.nudges.first.id);
      expect(s.nudges.where((n) => n.id.startsWith('moved')), isEmpty);
    });

    test('rent as a bill AND "same every month": kept the bill only, told once', () async {
      final s = await fresh(DateTime(2026, 11, 5));
      await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 1, since: '2026-10-01'));
      final e = Expense(date: '2026-11-01', category: 'rent', amount: 15000);
      await s.saveExpense(e);
      await s.startRepeat(e);
      await s.reloadFromDb();
      expect(s.bills, hasLength(1));
      expect(s.repeats, isEmpty);
      expect(s.nudges.first.text, contains('counted twice'));
    });
  });

  test('per visit: a gardener on Tue and Fri', () {
    const g = Vendor(id: 1, name: 'Gardener', presetKey: 'gardener', kind: VendorKind.delivery,
        rate: 300, defaultQty: 1, unit: 'visit', workDays: 2 | 16, startDate: '2026-11-01');
    expect(g.isVisit, isTrue);
    final b = computeBill(vendor: g, year: 2026, month: 11, entries: const [], payments: const [],
        upTo: DateTime(2026, 11, 30));
    expect(b.units, 8); // 4 Tuesdays + 4 Fridays in November 2026
    expect(b.gross, 2400);
    expect(billRows(b, 'en').first.label, startsWith('8 visits × ₹300'));
  });

  test('advance bigger than the bill: carried to next month', () {
    const d = Vendor(id: 1, name: 'Driver', kind: VendorKind.staff, salary: 9000, startDate: '2026-11-01');
    final b = computeBill(vendor: d, year: 2026, month: 11, entries: const [],
        payments: const [Payment(vendorId: 1, date: '2026-11-03', month: '2026-11', amount: 10000, kind: PaymentKind.advance)],
        upTo: DateTime(2026, 11, 30));
    expect(b.due, -1000);
    expect(billRows(b, 'en').last.label, 'Nothing to give · ₹1,000 carried to next month');
    expect(billExplain(b, 'en').last, contains("extra ₹1,000 comes off next month's bill"));
  });

  test('backup version 6 keeps My home; an older database upgrades', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.saveAppliance(Appliance(name: 'AC', kind: 'ac', price: 38500, serviceMonths: 6, since: '2026-01-01'));
    final a = s.appliances.single;
    await s.logService(a, ApplianceLog(applianceId: a.id!, date: '2026-06-14', cost: 2800), isService: true);
    await s.saveDocument(HomeDoc(title: 'Gas book', kind: 'gas'));
    final file = encodeBackup(vendors: const [], entries: const [], payments: const [],
        appliances: s.appliances, applianceLogs: s.applianceLogs, documents: s.documents,
        repeats: [RepeatExpense(id: 1, category: 'travel', amount: 1500, lastMonth: '2026-11')],
        lang: 'en', exportedAt: DateTime(2026, 11, 30));
    final back = parseBackup(file);
    expect(back.appliances!.single.price, 38500);
    expect(back.applianceLogs!.single.cost, 2800);
    expect(back.documents!.single.title, 'Gas book');
    expect(back.repeats!.single.amount, 1500);

    // A version-15 database (before My home) opens and gains the tables.
    final dir = await Directory.systemTemp.createTemp('v15');
    final path = '${dir.path}/old.db';
    await AppDb.openAt(path, databaseFactoryFfiNoIsolate, singleInstance: false);
    final raw = await databaseFactoryFfiNoIsolate.openDatabase(path,
        options: OpenDatabaseOptions(singleInstance: false));
    for (final t in ['appliances', 'appliance_logs', 'documents', 'repeats']) {
      await raw.execute('DROP TABLE $t');
    }
    await raw.setVersion(15);
    await raw.close();
    final db = await AppDb.openAt(path, databaseFactoryFfiNoIsolate, singleInstance: false);
    expect(await db.appliances(), isEmpty);
    await db.saveExpense(Expense(date: '2026-11-30', category: 'travel', amount: 10, repeatId: 3));
    expect((await db.expenses()).single.repeatId, 3);
  });

  testWidgets('My home opens from the Helpers tab; add an appliance', (t) async {
    t.view.physicalSize = const Size(1080, 3200);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en', 'simpleMode': false});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 30, 10);
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const HomeShell())));
    await t.pump();
    await t.tap(find.text('Helpers').last);
    await t.pumpAndSettle();
    await t.tap(find.text('My home'));
    await t.pumpAndSettle();
    expect(find.byType(MyHomeScreen), findsOneWidget);
    await t.tap(find.text('Appliances'));
    await t.pumpAndSettle();
    await t.tap(find.text('Add'));
    await t.pumpAndSettle();
    await t.tap(find.text('❄️ AC'));
    await t.pump();
    await t.runAsync(() async {
      await t.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(s.appliances.single.name, 'AC');
    expect(s.appliances.single.serviceMonths, 6); // the usual for an AC
  });
}
