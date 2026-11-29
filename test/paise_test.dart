// Money is stored as whole paise; an older database (rupees) is converted
// once when the app updates.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final f = databaseFactoryFfiNoIsolate;

  test('stored as paise, read back as the same rupees', () async {
    final dir = await Directory.systemTemp.createTemp('paise');
    final path = '${dir.path}/a.db';
    final db = await AppDb.openAt(path, f, singleInstance: false);
    final id = await db.insertVendor(const Vendor(name: 'Maid', kind: VendorKind.staff,
        salary: 4833.33, startDate: '2026-11-01', itemRates: {'shirt': 12.5}));
    await db.saveExpense(Expense(date: '2026-11-29', category: 'petrol', amount: 499.99));
    await db.saveGroceryList(GroceryList(date: '2026-11-29', total: 1840.5,
        lines: [GroceryLine(name: 'Rice', qty: '1 kg', price: 62.25)]));

    final raw = await f.openDatabase(path, options: OpenDatabaseOptions(singleInstance: false));
    expect((await raw.query('vendors')).single['salary'], 483333);
    expect((await raw.query('vendors')).single['item_rates'], '{"shirt":1250}');
    expect((await raw.query('expenses')).single['amount'], 49999);
    expect((await raw.query('grocery_lists')).single['total'], 184050);
    expect((await raw.query('grocery_lists')).single['items'], contains('"price":6225'));
    await raw.close();

    final v = (await db.vendors()).single;
    expect(v.id, id);
    expect(v.salary, 4833.33);
    expect(v.itemRates['shirt'], 12.5);
    expect((await db.expenses()).single.amount, 499.99);
    final g = (await db.groceryLists()).single;
    expect(g.total, 1840.5);
    expect(g.lines.single.price, 62.25);
  });

  test('an older database in rupees is converted once, nothing changes for the user', () async {
    final dir = await Directory.systemTemp.createTemp('paise');
    final path = '${dir.path}/old.db';
    await AppDb.openAt(path, f, singleInstance: false); // creates the tables
    // Pretend it is version 13 with rupees, as before this update.
    final raw = await f.openDatabase(path, options: OpenDatabaseOptions(singleInstance: false));
    await raw.insert('vendors', {
      'name': 'Milk', 'kind': 'delivery', 'rate': 62.5, 'salary': 0, 'start_date': '2026-11-01',
      'item_rates': '',
    });
    await raw.insert('payments', {'vendor_id': 1, 'date': '2026-11-29', 'month': '2026-11',
        'amount': 1234.56, 'kind': 'settlement', 'note': ''});
    await raw.insert('bills', {'category': 'rent', 'amount': 15000.0, 'due_day': 5,
        'every_days': 0, 'last_paid': '', 'since': '2026-11-01', 'name': ''});
    await raw.setVersion(13);
    await raw.close();

    final db = await AppDb.openAt(path, f, singleInstance: false); // upgrades
    expect((await db.vendors()).single.rate, 62.5);
    expect((await db.paymentsForMonth('2026-11')).single.amount, 1234.56);
    expect((await db.bills()).single.amount, 15000);
    final check = await f.openDatabase(path, options: OpenDatabaseOptions(singleInstance: false));
    expect((await check.query('payments')).single['amount'], 123456);
    await check.close();
  });
}
