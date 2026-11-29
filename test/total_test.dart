import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('marking today changes the total and today\'s amount', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'te'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    final today = DateTime(2026, 11, 27);
    s.now = () => today;
    await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery, rate: 80,
        defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
    await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, salary: 3000,
        startDate: '2026-11-01'));
    await s.ensureMonth(today);
    final milk = s.vendors.firstWhere((v) => v.name == 'Milk');
    final maid = s.vendors.firstWhere((v) => v.name == 'Maid');
    final t0 = s.totalDueNow();
    expect(s.todayAmount(milk), 80);
    await s.setDay(milk, today, DayStatus.skipped);
    expect(s.todayAmount(milk), 0);
    expect(s.totalDueNow(), t0 - 80);
    await s.clearDay(milk, today);
    expect(s.totalDueNow(), t0);
    final m0 = s.todayAmount(maid);
    await s.setDay(maid, today, DayStatus.skipped);
    expect(s.todayAmount(maid), 0);
    expect(m0, greaterThan(0));
  });
}
