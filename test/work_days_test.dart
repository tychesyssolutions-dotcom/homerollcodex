import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const mon = 1 << 0, tue = 1 << 1, thu = 1 << 3, sun = 1 << 6;

void main() {
  sqfliteFfiInit();

  test('isOffDay: weekly off and chosen weekdays', () {
    const v = Vendor(name: 'Maid', kind: VendorKind.staff, startDate: '2026-11-01',
        workDays: mon | tue | thu | sun);
    expect(v.isOffDay(DateTime(2026, 11, 23)), isFalse); // Monday
    expect(v.isOffDay(DateTime(2026, 11, 25)), isTrue); // Wednesday
    expect(const Vendor(name: 'x', kind: VendorKind.staff, startDate: '2026-11-01')
        .isOffDay(DateTime(2026, 11, 25)), isFalse); // 0 = every day
  });

  test('water only Mon & Thu: charged only on those days; maid off-days never cut salary',
      () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'te'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => DateTime(2026, 11, 30);
    await s.addVendor(const Vendor(name: 'Water', kind: VendorKind.delivery, rate: 40,
        defaultQty: 1, unit: 'can', startDate: '2026-11-01', workDays: mon | thu));
    await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, salary: 3000,
        startDate: '2026-11-01', workDays: mon | tue | thu | sun));
    await s.ensureMonth(DateTime(2026, 11, 30));
    final water = s.vendors.firstWhere((v) => v.name == 'Water');
    final maid = s.vendors.firstWhere((v) => v.name == 'Maid');
    // November 2026: Mondays 2,9,16,23,30 and Thursdays 5,12,19,26 = 9 days.
    expect(s.currentBill(water).gross, 9 * 40);
    expect(s.currentBill(maid).gross, 3000);
    expect(s.currentBill(maid).absences, 0);
    // A missed working day is still an absence.
    await s.setDay(maid, DateTime(2026, 11, 23), DayStatus.skipped);
    expect(s.currentBill(maid).absences, 1);
  });
}
