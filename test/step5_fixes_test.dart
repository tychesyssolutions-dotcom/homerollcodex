// Step 5 of the second review: the smaller fixes.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/vendor_detail_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppDb lastDb;

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = lastDb = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  await s.ensureMonth(t);
  return s;
}

void main() {
  sqfliteFfiInit();

  test('the alert time is kept in a backup', () {
    expect(backupPrefKeys['alertHour'], int);
  });

  test('a finished one-time to-do can be opened again', () async {
    final s = await fresh(DateTime(2026, 12, 12));
    await s.saveTodo(Todo(title: 'Call plumber', date: '2026-12-12'));
    await s.completeTodo(s.todos.single);
    expect(s.todos.single.done, isTrue);
    await s.reopenTodo(s.todos.single);
    expect(s.todos.single.done, isFalse);
  });

  group('appliance service records', () {
    Future<AppState> ac() async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveAppliance(Appliance(name: 'AC', serviceMonths: 6, since: '2026-01-01'));
      final a = s.appliances.single;
      await s.logService(a, ApplianceLog(applianceId: a.id!, date: '2026-04-10'), isService: true);
      await s.logService(s.appliances.single, ApplianceLog(applianceId: a.id!, date: '2026-10-10'), isService: true);
      return s;
    }

    test('deleting the latest service moves last service back to the one before', () async {
      final s = await ac();
      expect(s.appliances.single.lastService, '2026-10-10');
      await s.deleteLog(s.applianceLogs.firstWhere((g) => g.date == '2026-10-10'));
      expect(s.appliances.single.lastService, '2026-04-10');
    });

    test('deleting the only one leaves it blank', () async {
      final s = await ac();
      for (final g in [...s.applianceLogs]) {
        await s.deleteLog(g);
      }
      expect(s.appliances.single.lastService, '');
    });

    test('deleting an older one leaves last service alone', () async {
      final s = await ac();
      await s.deleteLog(s.applianceLogs.firstWhere((g) => g.date == '2026-04-10'));
      expect(s.appliances.single.lastService, '2026-10-10');
    });
  });

  test('Trash knows the dhobi bundles whose photos go when it is emptied', () async {
    final s = await fresh(DateTime(2026, 12, 12));
    await s.addVendor(const Vendor(name: 'Dhobi', presetKey: 'dhobi', kind: VendorKind.dhobi,
        rate: 10, startDate: '2026-12-01'));
    final v = s.vendors.single;
    await s.addDhobi(v, DayStatus.given, 8);
    await s.deleteVendor(v);
    expect(await lastDb.trashDhobiEntryIds(), hasLength(1));
    await s.emptyBin(); // photos for those ids are deleted (no files in tests)
    expect(await lastDb.trashDhobiEntryIds(), isEmpty);
  });

  group('card EMIs count whole months', () {
    Future<int> paidOn(DateTime t) async {
      final s = await fresh(t);
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-01-01'));
      await s.saveBill(RecurringBill(category: 'card_emi', name: 'Phone', amount: 3000,
          since: '2026-01-28', emiTotal: 6, parentId: s.cards.single.id));
      return s.emisPaid(s.bills.firstWhere((b) => b.isCardEmi));
    }

    test('28 Jan to 1 Feb: none yet', () async => expect(await paidOn(DateTime(2026, 2, 1)), 0));
    test('28 Jan to 28 Feb: one', () async => expect(await paidOn(DateTime(2026, 2, 28)), 1));
    test('31st start: counts on the last day of a short month', () async {
      final s = await fresh(DateTime(2026, 2, 28));
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-01-01'));
      await s.saveBill(RecurringBill(category: 'card_emi', name: 'TV', amount: 3000,
          since: '2026-01-31', emiTotal: 6, parentId: s.cards.single.id));
      expect(s.emisPaid(s.bills.firstWhere((b) => b.isCardEmi)), 1);
    });
  });

  testWidgets('helper page: no going back before the first bill', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 12, 12));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
    });
    t.view.physicalSize = const Size(1080, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
            theme: buildTheme('en'),
            home: VendorDetailScreen(vendorId: s.vendors.single.id!))));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    IconButton back() => t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_left));
    expect(back().onPressed, isNotNull); // December → November
    await t.tap(find.byIcon(Icons.chevron_left));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    expect(back().onPressed, isNull); // November is the first bill
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
