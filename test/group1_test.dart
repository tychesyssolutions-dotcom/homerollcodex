import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

/// A real AppState over an in-memory database, with the clock fixed.
Future<AppState> appOn(DateTime today) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => today;
  return s;
}

void main() {
  sqfliteFfiInit();

  group('balances carry from bill to bill', () {
    const maid = Vendor(id: 1, name: 'Maid', kind: VendorKind.staff,
        salary: 3000, startDate: '2026-10-01');

    test('an unpaid October shows up in November', () {
      final prev = previousBalance(vendor: maid, periodMonth: d(2026, 11, 1),
          entries: const [], payments: const [], today: d(2026, 11, 26));
      expect(prev, 3000);
    });

    test('overpaying in October is credit in November', () {
      final prev = previousBalance(vendor: maid, periodMonth: d(2026, 11, 1),
          entries: const [],
          payments: const [
            Payment(vendorId: 1, date: '2026-10-05', amount: 5000,
                kind: PaymentKind.advance, month: '2026-10'),
          ],
          today: d(2026, 11, 26));
      expect(prev, -2000);
    });

    test('paying the full total on this bill clears everything', () async {
      final s = await appOn(d(2026, 11, 30));
      await s.addVendor(maid.copyWith(id: null));
      final v = s.vendors.single;
      expect(s.outstandingFor(v), 6000); // Oct + Nov
      await s.addPayment(v, d(2026, 11, 1), 6000, PaymentKind.settlement);
      expect(s.outstandingFor(v), 0);
      expect(s.totalDueNow(), 0);
    });

    test('"already paid outside the app" settles the earlier balance', () async {
      final s = await appOn(d(2026, 11, 30));
      await s.addVendor(maid.copyWith(id: null));
      final v = s.vendors.single;
      await s.settlePrevious(v, d(2026, 11, 1));
      expect(s.previousBalanceFor(v, d(2026, 11, 1)), 0);
      expect(s.outstandingFor(v), 3000); // only November left
    });

    test('credit on one helper does not lower another helper\'s due', () async {
      final s = await appOn(d(2026, 11, 30));
      await s.addVendor(maid.copyWith(id: null));
      await s.addVendor(maid.copyWith(id: null, name: 'Cook'));
      final a = s.vendors[0];
      await s.addPayment(a, d(2026, 10, 1), 10000, PaymentKind.advance);
      expect(s.outstandingFor(a), -4000);
      expect(s.totalDueNow(), 6000); // only the cook's two months
    });
  });

  group('stopped coming', () {
    test('no days after the last day; money owed stays', () async {
      final s = await appOn(d(2026, 11, 30));
      await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery,
          rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
      final v = s.vendors.single;
      await s.stopVendor(v, d(2026, 11, 20));
      final stopped = s.vendors.single;
      expect(s.billFor(stopped, d(2026, 11, 1)).units, 20);
      expect(s.activeVendors, isEmpty); // gone from Today and the widget
      expect(s.totalDueNow(), 1200); // still owed
    });

    test('started again: the days away count as not coming', () async {
      final s = await appOn(d(2026, 11, 30));
      await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery,
          rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
      await s.stopVendor(s.vendors.single, d(2026, 11, 10));
      await s.restartVendor(s.vendors.single, d(2026, 11, 21));
      final v = s.vendors.single;
      expect(v.endDate, '');
      final b = s.billFor(v, d(2026, 11, 1));
      expect(b.units, 10 + 10); // 1–10 and 21–30
      expect(b.skippedDays, [for (var i = 11; i <= 20; i++) i]);
    });
  });

  test('changing pay type clears the old price history', () async {
    final s = await appOn(d(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'X', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, startDate: '2026-11-01'));
    await s.setPrice(s.vendors.single, 64, d(2026, 11, 15));
    expect(s.vendors.single.rateChanges.length, 1);
    await s.updateVendor(s.vendors.single
        .copyWith(kind: VendorKind.staff, salary: 3000, rate: 0));
    final v = s.vendors.single;
    expect(v.rateChanges, isEmpty);
    expect(s.billFor(v, d(2026, 11, 1)).gross, 3000); // was ₹1,434 before
  });
}
