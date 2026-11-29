import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/days_flow_screen.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('milk steps by a quarter litre; cans by one', () {
    const milk = Vendor(name: 'Milk', kind: VendorKind.delivery, defaultQty: 1, unit: 'L', startDate: '2026-11-01');
    expect(milk.qtyStep, 0.25);
    expect(milk.copyWith(unit: 'cans').qtyStep, 1);
    expect(milk.copyWith(defaultQty: 0.2).qtyStep, 0.2);
    expect(milk.copyWith(unit: 'kg', defaultQty: 2).qtyStep, 0.25);
  });

  test('quantities shown as people say them', () {
    expect(qtyLabel(1.25), '1¼');
    expect(qtyLabel(0.5), '½');
    expect(qtyLabel(1.75), '1¾');
    expect(qtyLabel(2), '2');
    expect(qtyLabel(1.2), '1.2');
  });

  testWidgets('several days: tap days on and off, and from–to', (t) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    late Vendor maid;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 27);
      await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, rate: 3000,
          startDate: '2026-11-01'));
      maid = s.vendors.single;
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: DaysFlowScreen(vendorId: maid.id))));
    await t.pump();
    Future<void> tap(String d) async {
      await t.tap(find.text(d).last);
      await t.pump();
    }

    await tap('3');
    await tap('5');
    await tap('9');
    await tap('5'); // unselect
    expect(find.textContaining('2 days: 3, 9 Nov'), findsOneWidget);

    await t.tap(find.text('From – to'));
    await t.pump();
    await tap('12');
    await tap('14');
    expect(find.textContaining('5 days'), findsWidgets);
    await tap('13'); // unselect inside a range
    expect(find.textContaining('4 days: 3, 9, 12, 14 Nov'), findsOneWidget);

    await t.tap(find.textContaining('Next'));
    await t.pumpAndSettle();
    await t.tap(find.text('Absent'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Yes'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pumpAndSettle();
    for (final d in [3, 9, 12, 14]) {
      expect(s.entryFor(maid, DateTime(2026, 11, d))?.status, DayStatus.skipped, reason: '$d');
    }
    expect(s.entryFor(maid, DateTime(2026, 11, 13)), isNull);
    expect(s.entryFor(maid, DateTime(2026, 11, 5)), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('✏️ on Today opens the edit page; the work is one line', (t) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en', 'simpleMode': false});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 29);
      await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery,
          rate: 80, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const HomeShell())));
    await t.pump();
    await t.tap(find.byTooltip('Edit details'));
    await t.pumpAndSettle();
    expect(find.text('Edit helper'), findsWidgets);
    expect(find.text('Change work'), findsOneWidget);
    expect(find.text('Maid'), findsNothing); // the grid is folded
    await t.tap(find.text('Change work'));
    await t.pumpAndSettle();
    expect(find.text('Maid'), findsOneWidget);
  });
}
