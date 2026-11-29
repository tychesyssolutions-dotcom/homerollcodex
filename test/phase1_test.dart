import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

Future<AppState> appOn(DateTime today) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'te'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => today;
  return s;
}

void main() {
  sqfliteFfiInit();
  final today = d(2026, 11, 26);

  test('the water-can bug: first rate set "from today" covers every day', () async {
    final s = await appOn(today);
    // Added without a rate (₹0), counting from the 1st.
    await s.addVendor(const Vendor(name: 'Water', kind: VendorKind.delivery,
        defaultQty: 1, unit: 'can', startDate: '2026-11-01'));
    expect(s.currentBill(s.vendors.single).gross, 0);
    // Then the rate is added and "today" is chosen.
    await s.setPrice(s.vendors.single, 40, today);
    final v = s.vendors.single;
    expect(v.rate, 40); // became the starting price
    expect(v.rateChanges, isEmpty);
    expect(s.currentBill(v).gross, 26 * 40); // not just today's ₹40
  });

  test('₹0 start followed by a later price is repaired: no ₹0 days', () async {
    // The phone's data: water cans from 19 Nov at ₹0, then ₹25 from 26 Nov.
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'te'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final id = await db.insertVendor(const Vendor(name: 'Water', kind: VendorKind.delivery,
        defaultQty: 2, unit: 'can', startDate: '2026-11-19'));
    await db.setRateFrom(id, '2026-11-26', 25);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => today;
    await s.reloadFromDb();
    final v = s.vendors.single;
    expect(v.rate, 25);
    expect(v.rateChanges, isEmpty);
    expect(s.currentBill(v).gross, 8 * 2 * 25); // 19–26 Nov, 2 cans a day
  });

  test('moving a new price to an earlier date (same amount) works and tidies up', () async {
    final s = await appOn(today);
    await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery,
        rate: 25, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
    await s.setPrice(s.vendors.single, 90, today); // by mistake: from 27 Nov
    await s.setPrice(s.vendors.single, 90, d(2026, 11, 20)); // meant from 20 Nov
    final v = s.vendors.single;
    expect([for (final c in v.rateChanges) '${c.from} ${c.value}'], ['2026-11-20 90.0']);
    expect(priceOn(v, d(2026, 11, 19)), 25);
    expect(priceOn(v, d(2026, 11, 20)), 90);
  });

  test('a real change keeps old days at the old price', () async {
    final s = await appOn(today);
    await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
    await s.setPrice(s.vendors.single, 64, d(2026, 11, 20));
    final b = s.currentBill(s.vendors.single);
    expect(b.gross, 19 * 60 + 7 * 64);
  });

  test('removing a mistaken change brings the old price back', () async {
    final s = await appOn(today);
    await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, startDate: '2026-11-01'));
    await s.setPrice(s.vendors.single, 64, d(2026, 11, 20));
    await s.deletePriceChange(s.vendors.single.rateChanges.single);
    expect(s.currentBill(s.vendors.single).gross, 26 * 60);
  });

  group('one "I paid"', () {
    test('paid before month end works like an advance', () async {
      final s = await appOn(today);
      await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
      final v = s.vendors.single;
      await s.recordPaid(v, 1000);
      expect(s.outstandingFor(v), 2600 - 1000); // 26 days earned so far
    });

    test('paying more than owed becomes credit on the next bill', () async {
      final s = await appOn(d(2026, 11, 30));
      await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
      final v = s.vendors.single;
      await s.recordPaid(v, 3500);
      expect(s.outstandingFor(v), -500);
      expect(s.previousBalanceFor(v, d(2026, 12, 1)), -500);
    });

    test('"mistake, remove it" undoes the payment', () async {
      final s = await appOn(today);
      await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
      final v = s.vendors.single;
      final p = await s.recordPaid(v, 1000);
      expect(p.id, isNotNull);
      await s.deletePayment(p);
      expect(s.outstandingFor(v), 2600);
    });
  });
}
