// Reports: the whole month's helper bill next to what is earned so far.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/reports_screen.dart';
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

const maid = Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff, salary: 3000,
    paidLeaves: 2, startDate: '2026-10-01');
const driver = Vendor(name: 'Driver', presetKey: 'driver', kind: VendorKind.staff,
    salary: 15000, startDate: '2026-10-01');
const milk = Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery, rate: 60,
    defaultQty: 1, unit: 'L', startDate: '2026-10-01');
const paper = Vendor(name: 'Paper', presetKey: 'newspaper', kind: VendorKind.fixed, rate: 300,
    startDate: '2026-10-01');

final nov10 = DateTime(2026, 11, 10);
final nov = DateTime(2026, 11);

void main() {
  sqfliteFfiInit();

  test('maid + driver: whole month expected, earned up to today', () async {
    final s = await fresh(nov10);
    // Started this month, so no October bill is still owed.
    await s.addVendor(maid.copyWith(startDate: '2026-11-01'));
    await s.addVendor(driver.copyWith(startDate: '2026-11-01'));
    final m = s.helpersMonth(nov);
    expect(m.expected, 18000);
    expect(m.earned, 6000); // 10 of 30 days
    expect(m.owed, 6000);
    expect(m.running, isTrue);
    expect(m.estimate, isFalse); // salaries are known
  });

  test('a raise shows in the month: today\'s salary, not the starting one', () async {
    final s = await fresh(nov10);
    await s.addVendor(maid);
    await s.setPrice(s.vendors.single, 4500, DateTime(2026, 11, 1));
    final v = s.vendors.single;
    expect(v.salary, 3000); // the starting salary is kept
    final whole = s.expectedBillFor(v, nov);
    expect(whole.gross, 4500);
  });

  test('milk is "about": usual quantity for the days ahead', () async {
    final s = await fresh(nov10);
    await s.addVendor(milk);
    final m = s.helpersMonth(nov);
    expect(m.earned, 600);
    expect(m.expected, 1800);
    expect(m.estimate, isTrue);
  });

  test('days already marked ahead count: a planned skip and planned leave', () async {
    final s = await fresh(nov10);
    await s.addVendor(milk);
    await s.addVendor(maid);
    final mk = s.vendors.firstWhere((v) => v.kind == VendorKind.delivery);
    final md = s.vendors.firstWhere((v) => v.kind == VendorKind.staff);
    await s.setDay(mk, DateTime(2026, 11, 20), DayStatus.skipped);
    for (final d in [20, 21, 22]) {
      await s.setDay(md, DateTime(2026, 11, d), DayStatus.skipped);
    }
    // Milk: 29 days × ₹60. Maid: 3 absences, 2 paid leaves, 1 cut at ₹100.
    expect(s.helpersMonth(nov).expected, 29 * 60 + 2900);
  });

  test('fixed amount: expected and earned are the same known amount', () async {
    final s = await fresh(nov10);
    await s.addVendor(paper);
    final m = s.helpersMonth(nov);
    expect(m.expected, 300);
    expect(m.earned, 300);
    expect(m.running, isTrue);
  });

  test('paid and owed now count only what is earned', () async {
    final s = await fresh(nov10);
    await s.addVendor(maid.copyWith(startDate: '2026-11-01'));
    await s.recordPaid(s.vendors.single, 400);
    final m = s.helpersMonth(nov);
    expect(m.paid, 400);
    expect(m.owed, 600);
    expect(m.expected, 3000);
  });

  test('a closed month: expected is the bill, not running', () async {
    final s = await fresh(nov10);
    await s.addVendor(maid);
    await s.ensureMonth(DateTime(2026, 10));
    final m = s.helpersMonth(DateTime(2026, 10));
    expect(m.expected, 3000);
    expect(m.earned, 3000);
    expect(m.running, isFalse);
  });

  test('a helper whose last day is ahead: expected stops there', () async {
    final s = await fresh(nov10);
    await s.addVendor(maid.copyWith(endDate: '2026-11-15'));
    expect(s.helpersMonth(nov).expected, 1500);
  });

  testWidgets('Reports show the month summary and "of" on each row', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(nov10);
      await s.addVendor(maid);
      await s.addVendor(milk);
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
            home: const ReportsScreen())));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('helpersSummary')), findsOneWidget);
    expect(find.text('Helpers this month'), findsOneWidget);
    expect(find.text('about ₹4,800 expected this month'), findsOneWidget);
    expect(find.text('₹1,600 earned so far'), findsOneWidget);
    expect(find.textContaining('Earned ₹1,000 of ₹3,000'), findsOneWidget);
    expect(find.textContaining('Earned ₹600 of about ₹1,800'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
