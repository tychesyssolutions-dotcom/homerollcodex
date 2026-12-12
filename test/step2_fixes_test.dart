// Step 2 of the second review: three slips in recent changes.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/attention.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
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

const cook = Vendor(name: 'Cook', presetKey: 'cook', kind: VendorKind.staff, salary: 9000,
    startDate: '2026-02-01', dayBase: 30);

void main() {
  sqfliteFfiInit();

  group('÷ 30 in a 31-day month: Reports match the bill', () {
    test('absent all 31 days: ₹0, never minus', () async {
      final s = await fresh(DateTime(2026, 3, 31));
      await s.addVendor(cook);
      final v = s.vendors.single;
      for (var d = 1; d <= 31; d++) {
        await s.setDay(v, DateTime(2026, 3, d), DayStatus.skipped);
      }
      expect(s.billFor(v, DateTime(2026, 3)).gross, 0);
      expect(s.helperSpend(v, DateTime(2026, 3)), 0);
      expect(s.totalSpend(DateTime(2026, 3)), 0);
    });

    test('one day off: ₹9,000 − ₹300 on both', () async {
      final s = await fresh(DateTime(2026, 3, 31));
      await s.addVendor(cook);
      final v = s.vendors.single;
      await s.setDay(v, DateTime(2026, 3, 10), DayStatus.skipped);
      expect(s.billFor(v, DateTime(2026, 3)).gross, 8700);
      expect(s.helperSpend(v, DateTime(2026, 3)), 8700);
    });
  });

  test('paid on delivery, bill from the 15th: April counts April\'s days', () async {
    final s = await fresh(DateTime(2026, 5, 20));
    await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-03-01', paysDaily: true, billStartDay: 15));
    final v = s.vendors.single;
    // 10 Apr is in calendar April but in the bill that began on 15 March.
    await s.setDayUnpaid(v, DateTime(2026, 4, 10), true);
    expect(s.helperPaidIn(DateTime(2026, 4)), 29 * 60);
    expect(s.paidOutIn(DateTime(2026, 4)), 29 * 60);
  });

  group('payday on a helper\'s last day', () {
    const maid = Vendor(name: 'Maid', kind: VendorKind.staff, salary: 3000,
        startDate: '2026-01-01', endDate: '2026-11-30');

    test('still counts at 10 in the morning of their last day', () {
      expect(paidMonthly(maid, DateTime(2026, 11, 30, 10)), isTrue);
      expect(paidMonthly(maid, DateTime(2026, 11, 30, 23, 59)), isTrue);
    });

    test('not the day after', () {
      expect(paidMonthly(maid, DateTime(2026, 12, 1, 0, 5)), isFalse);
    });
  });
}
