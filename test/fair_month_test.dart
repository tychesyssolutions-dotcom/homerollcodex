// Part months and day pay: what a family would argue about at month end.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/vendor_detail_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MonthBill bill(Vendor v, int y, int m, {List<DayEntry> e = const []}) => computeBill(
    vendor: v, year: y, month: m, entries: e, payments: const [],
    upTo: DateTime(y, m + 1, 0));
DayEntry off(int id, String d) => DayEntry(vendorId: id, date: d, status: DayStatus.skipped);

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

  group('fixed amount in a part month', () {
    const paper = Vendor(id: 1, name: 'Paper', kind: VendorKind.fixed, rate: 300,
        startDate: '2026-10-01');

    test('a whole month is the whole amount', () {
      expect(bill(paper, 2026, 11).gross, 300);
    });

    test('started on 28 Nov: 3 of 30 days', () {
      expect(bill(paper.copyWith(startDate: '2026-11-28'), 2026, 11).gross, 30);
    });

    test('stopped on 3 Nov: 3 of 30 days', () {
      expect(bill(paper.copyWith(endDate: '2026-11-03'), 2026, 11).gross, 30);
    });

    test('the calendar day amount matches the bill', () {
      final v = paper.copyWith(startDate: '2026-11-21');
      final items = dayItems(vendor: v, year: 2026, month: 11, entries: const [],
          upTo: DateTime(2026, 11, 30));
      expect(items.values.fold(0.0, (a, i) => a + i.amount), bill(v, 2026, 11).gross);
      expect(bill(v, 2026, 11).gross, 100);
    });
  });

  group('paid leaves in a part month', () {
    const maid = Vendor(id: 2, name: 'Maid', kind: VendorKind.staff, salary: 3000,
        paidLeaves: 4, startDate: '2026-11-20');

    test('joined on the 20th: 11 days earn 1½ of 4 leaves', () {
      final b = bill(maid, 2026, 11,
          e: [for (final d in [21, 22, 23, 24]) off(2, '2026-11-$d')]);
      expect(b.paidLeaves, 1.5);
      expect(b.deduction, 250); // 2½ days × ₹100
      expect(b.gross, 1100 - 250);
    });

    test('a whole month keeps all its leaves', () {
      final v = maid.copyWith(startDate: '2026-10-01');
      final b = bill(v, 2026, 11, e: [for (final d in [3, 4, 5, 6]) off(2, '2026-11-0$d')]);
      expect(b.paidLeaves, 4);
      expect(b.deduction, 0);
    });

    test('left on the 10th: 10 days earn 1½ leaves (4 × 10/30, to the half day)', () {
      final v = maid.copyWith(startDate: '2026-10-01', endDate: '2026-11-10');
      expect(bill(v, 2026, 11).paidLeaves, 1.5);
    });
  });

  group('a day off cuts salary ÷ 30', () {
    const maid = Vendor(id: 3, name: 'Maid', kind: VendorKind.staff, salary: 3000,
        startDate: '2026-01-01', dayBase: 30);

    test('the same cut in February and July', () {
      final feb = bill(maid, 2026, 2, e: [off(3, '2026-02-10')]);
      final jul = bill(maid, 2026, 7, e: [off(3, '2026-07-10')]);
      expect(feb.deduction, 100);
      expect(jul.deduction, 100);
      expect(feb.gross, 2900);
      expect(jul.gross, 2900);
    });

    test('a full month is still the full salary', () {
      expect(bill(maid, 2026, 7).gross, 3000);
      expect(bill(maid, 2026, 2).gross, 3000);
    });

    test('days in the month stays the default', () {
      final v = maid.copyWith(dayBase: 0);
      expect(bill(v, 2026, 2, e: [off(3, '2026-02-10')]).deduction, 107.14);
    });

    test('the calendar adds up to the bill', () {
      final e = [off(3, '2026-07-10'), off(3, '2026-07-11')];
      final items = dayItems(vendor: maid, year: 2026, month: 7, entries: e,
          upTo: DateTime(2026, 7, 31));
      expect(items.values.fold(0.0, (a, i) => a + i.amount), closeTo(bill(maid, 2026, 7, e: e).gross, 0.01));
    });

    test('switching to ÷ 30 leaves a closed bill as it was', () async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(maid.copyWith(id: null, dayBase: 0, startDate: '2026-10-01'));
      final v = s.vendors.single;
      await s.setDay(v, DateTime(2026, 10, 10), DayStatus.skipped);
      final before = s.billFor(v, DateTime(2026, 10)).deduction;
      await s.updateVendor(v.copyWith(dayBase: 30));
      expect(s.vendors.single.dayBase, 30);
      expect(s.billFor(s.vendors.single, DateTime(2026, 10)).deduction, before);
      expect(before, 97); // ₹3,000 ÷ 31, whole rupees (÷ 30 would be ₹100)
    });
  });

  testWidgets('helper page: change the usual quantity from today', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery,
          rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-10-01'));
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
    expect(find.text('Usual quantity 1 L · Change'), findsOneWidget);
    await t.tap(find.byKey(const Key('changeQty')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).last, '2');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('From which date?'), findsOneWidget);
    await t.tap(find.text('From today'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    final v = s.vendors.single;
    expect(v.defaultQty, 2);
    expect(v.qtyOn(DateTime(2026, 11, 19)), 1);
    expect(v.qtyOn(DateTime(2026, 11, 20)), 2);
    expect(find.text('Usual quantity 2 L · Change'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
