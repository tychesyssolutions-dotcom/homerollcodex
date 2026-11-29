import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/nudges.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> app(DateTime today) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => today;
  return s;
}

void main() {
  sqfliteFfiInit();
  final today = DateTime(2026, 11, 27);

  test('3 days missed in a row → "have they stopped?"; dismissing hides it', () async {
    final s = await app(today);
    await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', person: 'Ramesh',
        kind: VendorKind.delivery, rate: 60, defaultQty: 1, startDate: '2026-11-01'));
    final v = s.vendors.single;
    for (final d in [25, 26, 27]) {
      await s.setDay(v, DateTime(2026, 11, d), DayStatus.skipped);
    }
    final n = s.nudges.where((n) => n.id.startsWith('streak')).single;
    expect(n.text, contains('Ramesh'));
    expect(n.text, contains('3 days'));
    await s.dismissNudge(n.id);
    expect(s.nudges.where((n) => n.id.startsWith('streak')), isEmpty);
    // A fourth day is a new situation: it shows again.
    s.now = () => DateTime(2026, 11, 28);
    await s.setDay(v, DateTime(2026, 11, 28), DayStatus.skipped);
    expect(s.nudges.where((n) => n.id.startsWith('streak')), isNotEmpty);
  });

  test('paid leaves used up; price rise; bonus 2 weeks before; unpaid groceries', () async {
    final s = await app(today);
    await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, salary: 4000,
        paidLeaves: 2, startDate: '2026-01-01'));
    await s.addVendor(const Vendor(name: 'Water', kind: VendorKind.delivery, rate: 30,
        defaultQty: 1, startDate: '2026-01-01'));
    final maid = s.vendors.firstWhere((v) => v.name == 'Maid');
    final water = s.vendors.firstWhere((v) => v.name == 'Water');
    await s.ensureMonth(today);
    await s.setDay(maid, DateTime(2026, 11, 10), DayStatus.skipped);
    await s.setDay(maid, DateTime(2026, 11, 11), DayStatus.skipped);
    await s.setPrice(water, 40, DateTime(2026, 9, 1));
    await s.setBonusDate(DateTime(2026, 12, 5)); // 8 days away
    await s.saveGroceryList(GroceryList(date: '2026-11-10', lines: [], total: 900, paid: false));
    final ids = s.nudges.map((n) => n.id.split('-').first).toSet();
    expect(ids, containsAll(['leaves', 'price', 'bonus', 'grocery']));
    final price = s.nudges.firstWhere((n) => n.id.startsWith('price'));
    expect(price.text, contains('33%'));
    final bonus = s.nudges.firstWhere((n) => n.id.startsWith('bonus'));
    expect(bonus.amount, 4000);
    // Once a bonus (extra) is given this year, the bonus nudge goes away.
    await s.addPayment(maid, s.currentPeriodMonth(maid), 4000, PaymentKind.extra, note: 'bonus');
    expect(s.nudges.where((n) => n.id.startsWith('bonus')), isEmpty);
  });

  test('no nudges for a normal month', () {
    final n = computeNudges(NudgeInput(
      lang: 'en',
      today: today,
      vendors: const [],
      statusOn: (_, __) => DayStatus.came,
      bill: (_) => throw UnimplementedError(),
      groceries: const [],
    ));
    expect(n, isEmpty);
  });
}
