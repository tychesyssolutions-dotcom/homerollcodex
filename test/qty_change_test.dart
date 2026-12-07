// The usual quantity changes part way through a bill, like a price can:
// days before the change keep the old quantity.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/vendor_form_screen.dart';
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

const milk = Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery, rate: 60,
    defaultQty: 1, unit: 'L', startDate: '2026-10-01');

void main() {
  sqfliteFfiInit();

  test('milk goes from 1 L to 2 L on the 16th: the bill uses both quantities', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 16));
    final v = s.vendors.single;
    expect(v.defaultQty, 2);
    final b = s.billFor(v, DateTime(2026, 11));
    expect(b.units, 15 * 1 + 15 * 2);
    expect(b.gross, 15 * 60 + 15 * 2 * 60);
    // Days on the usual quantity of their own date are not "changed".
    expect(b.changedQtyDates, isEmpty);
    // The bill before is not touched.
    expect(s.billFor(v, DateTime(2026, 10)).gross, 31 * 60);
  });

  test('quantity and price both change mid-month', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setPrice(s.vendors.single, 64, DateTime(2026, 11, 11));
    await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 21));
    final b = s.billFor(s.vendors.single, DateTime(2026, 11));
    expect(b.gross, 10 * 60 + 10 * 64 + 10 * 2 * 64);
  });

  test('a recorded day keeps its own quantity', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setDay(s.vendors.single, DateTime(2026, 11, 20), DayStatus.came, qty: 0.5);
    await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 16));
    final b = s.billFor(s.vendors.single, DateTime(2026, 11));
    expect(b.units, 15 + 14 * 2 + 0.5);
    expect(b.changedQtyDates, {DateTime(2026, 11, 20): 0.5});
  });

  test('a later change replaces one from a later date', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 21));
    await s.setUsualQty(s.vendors.single, 3, DateTime(2026, 11, 11));
    expect(s.billFor(s.vendors.single, DateTime(2026, 11)).units, 10 + 20 * 3);
  });

  test('a date in a closed bill counts from the bill running now', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 10, 5));
    final v = s.vendors.single;
    expect(s.billFor(v, DateTime(2026, 10)).units, 31);
    expect(s.billFor(v, DateTime(2026, 11)).units, 60);
  });

  test('a new day marked came uses the quantity of its date', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 16));
    final v = s.vendors.single;
    await s.setDay(v, DateTime(2026, 11, 5), DayStatus.came);
    await s.setDay(v, DateTime(2026, 11, 25), DayStatus.came);
    expect(s.entryFor(v, DateTime(2026, 11, 5))!.qty, 1);
    expect(s.entryFor(v, DateTime(2026, 11, 25))!.qty, 2);
  });

  group('quantity history', () {
    test('lists each quantity with its start, oldest first', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(milk);
      await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 11));
      await s.setUsualQty(s.vendors.single, 1.5, DateTime(2026, 11, 21));
      expect(s.vendors.single.qtyHistory(), [
        (from: '2026-10-01', qty: 1.0),
        (from: '2026-11-11', qty: 2.0),
        (from: '2026-11-21', qty: 1.5),
      ]);
    });

    test('no change: one line from the start date', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(milk);
      expect(s.vendors.single.qtyHistory(), [(from: '2026-10-01', qty: 1.0)]);
    });

    test('removing the latest change: the earlier quantity applies again', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(milk);
      await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 16));
      await s.removeQtyChange(s.vendors.single, '2026-11-16');
      final v = s.vendors.single;
      expect(v.defaultQty, 1);
      expect(v.qtyHistory(), [(from: '2026-10-01', qty: 1.0)]);
      expect(s.billFor(v, DateTime(2026, 11)).units, 30);
    });

    test('removing a change in the middle: its days take the one before', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(milk);
      await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 11));
      await s.setUsualQty(s.vendors.single, 3, DateTime(2026, 11, 21));
      await s.removeQtyChange(s.vendors.single, '2026-11-11');
      final v = s.vendors.single;
      expect(v.qtyHistory(), [
        (from: '2026-10-01', qty: 1.0),
        (from: '2026-11-21', qty: 3.0),
      ]);
      expect(s.billFor(v, DateTime(2026, 11)).units, 20 + 10 * 3);
    });

    test('a change in a closed bill or the start quantity cannot be removed', () async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(milk);
      await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 10));
      s.now = () => DateTime(2026, 12, 5); // November's bill is closed now
      final v = s.vendors.single;
      expect(s.canRemoveQtyChange(v, '2026-11-10'), isFalse);
      expect(s.canRemoveQtyChange(v, '2026-10-01'), isFalse);
      await s.removeQtyChange(v, '2026-11-10');
      expect(s.vendors.single.defaultQty, 2);
    });

    test('leaves and days kept for an earlier bill survive a removal', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(milk.copyWith(workDays: 0x1F)); // weekdays only
      // Every day from November: an earlier bill keeps weekdays only.
      await s.updateVendor(s.vendors.single.copyWith(workDays: 0));
      await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 16));
      await s.removeQtyChange(s.vendors.single, '2026-11-16');
      final v = s.vendors.single;
      expect(s.billFor(v, DateTime(2026, 11)).units, 30);
      expect(s.billFor(v, DateTime(2026, 10)).units, 22); // Oct weekdays
    });

    testWidgets('the helper form lists quantities and removes a change', (t) async {
      late AppState s;
      await t.runAsync(() async {
        s = await fresh(DateTime(2026, 11, 30));
        await s.addVendor(milk);
        await s.setUsualQty(s.vendors.single, 2, DateTime(2026, 11, 16));
      });
      t.view.physicalSize = const Size(1080, 6000);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
              theme: buildTheme('en'),
              home: VendorFormScreen(vendor: s.vendors.single))));
      await t.pumpAndSettle();
      final card = find.byKey(const Key('qtyHistory'));
      expect(card, findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Quantity history')), findsOneWidget);
      // Only the change in this bill can be removed.
      final bin = find.descendant(of: card, matching: find.byIcon(Icons.delete_outline));
      expect(bin, findsOneWidget);
      await t.ensureVisible(bin);
      await t.tap(bin);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pumpAndSettle();
      expect(s.vendors.single.defaultQty, 1);
      expect(find.byKey(const Key('qtyHistory')), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  });
}
