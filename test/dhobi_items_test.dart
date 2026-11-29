import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('dhobi prices by type: shirt, saree; untyped pieces use the base rate', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => DateTime(2026, 11, 27);
    await s.addVendor(const Vendor(name: 'Dhobi', kind: VendorKind.dhobi, rate: 10,
        unit: 'pc', startDate: '2026-11-01', itemRates: {'saree': 40, 'pant': 15}));
    final v = s.vendors.single;
    await s.addDhobi(v, DayStatus.given, 6, items: {'shirt': 3, 'pant': 2, 'saree': 1});
    await s.addDhobi(v, DayStatus.given, 2); // just a number: base rate
    final b = s.currentBill(v);
    // 3×10 + 2×15 + 1×40 + 2×10 = 120
    expect(b.gross, 120);
    expect(b.units, 8);
    final rows = billRows(b, 'en').map((r) => r.label).join(' | ');
    expect(rows, contains('3 👔 Shirt × ₹10'));
    expect(rows, contains('1 🥻 Saree × ₹40'));
    expect(rows, contains('2 Pieces × ₹10'));
    // Deleting a mistaken entry fixes the bill.
    final wrong = s.dhobiEntriesFor(v).first;
    await s.deleteDhobiEntry(v, wrong);
    expect(s.currentBill(v).gross, anyOf(100, 20));
  });
}
