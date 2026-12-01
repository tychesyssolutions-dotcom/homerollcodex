import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/screens/reports_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<AppState> state(WidgetTester t, {required bool simple}) async {
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues(
          {'onboarded': true, 'lang': 'en', 'simpleMode': simple});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 26); // Thursday
      await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery,
          rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
      await s.addVendor(const Vendor(name: 'Water', kind: VendorKind.delivery,
          defaultQty: 1, startDate: '2026-11-01')); // no rate yet
    });
    return s;
  }

  Widget app(AppState s) => ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: const HomeShell()),
      );

  testWidgets('Simple version: 3 tabs, big cards, came / didn\'t come buttons', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final s = await state(t, simple: true);
    await t.pumpWidget(app(s));
    await t.pump();
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Came ✓'), findsOneWidget);
    // A helper without a rate asks for it instead of a toggle.
    expect(find.text('Add rate'), findsOneWidget);

    // Two clear buttons: tapping "Came" again keeps them as came.
    await t.tap(find.text('Came ✓'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    final milk = s.vendors.firstWhere((v) => v.name == 'Milk');
    expect(s.entryFor(milk, DateTime(2026, 11, 26)), isNull); // as usual = came
    await t.tap(find.text('Skip'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(s.entryFor(milk, DateTime(2026, 11, 26))?.status, DayStatus.skipped);
    expect(find.text('Skip ✓'), findsOneWidget);
    expect(find.text('Came'), findsOneWidget);
    // Back to came: today's quantity can be changed right on the card.
    await t.tap(find.text('Came'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(find.textContaining(RegExp(r'^1 ')), findsWidgets);
    await t.tap(find.byTooltip('More'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(s.entryFor(milk, DateTime(2026, 11, 26))?.qty, 1.25); // milk goes by ¼ L
    await t.pump(const Duration(seconds: 7)); // let the "Saved" message go
  });

  testWidgets('Full version keeps the 5 tabs; switching changes them', (t) async {
    final s = await state(t, simple: false);
    await t.pumpWidget(app(s));
    await t.pump();
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    await t.runAsync(() => s.setSimpleMode(true));
    await t.pump();
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('Reports: ring chart, colours and the month table render', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final s = await state(t, simple: false);
    await t.runAsync(() => s.ensureMonth(DateTime(2026, 11, 26)));
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: const ReportsScreen())));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('This month in detail'), findsOneWidget);
    expect(find.textContaining('₹1,560'), findsWidgets); // 26 days × ₹60
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 7)); // let the widget-refresh timer finish
  });

  for (final simple in [false, true]) {
    testWidgets('large text on a small phone: no overflow (simple: $simple)', (t) async {
      t.view.physicalSize = const Size(720, 1520); // 360 x 760 dp
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      final s = await state(t, simple: simple);
      await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme('en'),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.25)),
              child: child!),
          home: const HomeShell(),
        ),
      ));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.tap(find.byType(NavigationDestination).at(simple ? 1 : 3));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 7));
    });
  }
}
