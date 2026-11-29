import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_card.dart';
import 'package:ghar_hisab/strings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

MonthBill nov(Vendor v,
        {List<DayEntry> entries = const [], List<Payment> payments = const []}) =>
    computeBill(vendor: v, year: 2026, month: 11,
        entries: entries, payments: payments, upTo: d(2026, 11, 30));

void main() {
  group('price changes mid-month', () {
    const milk = Vendor(id: 1, name: 'Milk', kind: VendorKind.delivery, rate: 60,
        defaultQty: 1, unit: 'L', startDate: '2026-10-01',
        rateChanges: [RateChange(vendorId: 1, from: '2026-11-15', value: 64)]);

    test('days before keep the old price, days after use the new one', () {
      final b = nov(milk);
      expect(b.priceParts.length, 2);
      expect(b.priceParts[0].price, 60);
      expect(b.priceParts[0].units, 14); // 1–14 Nov
      expect(b.priceParts[1].price, 64);
      expect(b.priceParts[1].units, 16); // 15–30 Nov
      expect(b.gross, 14 * 60 + 16 * 64);
    });

    test('an earlier bill is not changed by a later price', () {
      final oct = computeBill(vendor: milk, year: 2026, month: 10,
          entries: const [], payments: const [], upTo: d(2026, 10, 31));
      expect(oct.gross, 31 * 60);
      expect(oct.priceParts.single.price, 60);
    });

    test('bill lines show both prices with their days', () {
      final rows = billRows(nov(milk), 'en');
      expect(rows[0].label, '14 L × ₹60 (1 Nov – 14 Nov)');
      expect(rows[1].label, '16 L × ₹64 (15 Nov – 30 Nov)');
    });

    test('salary raise from the 16th, with an absence', () {
      const maid = Vendor(id: 2, name: 'Maid', kind: VendorKind.staff, salary: 3000,
          startDate: '2026-10-01',
          rateChanges: [RateChange(vendorId: 2, from: '2026-11-16', value: 4500)]);
      final b = nov(maid, entries: const [
        DayEntry(vendorId: 2, date: '2026-11-20', status: DayStatus.skipped),
      ]);
      // 15 days × ₹100 + 15 days × ₹150, minus the absent day at ₹150.
      expect(b.gross, 1500 + 2250 - 150);
      expect(b.deduction, 150);
      expect(b.priceParts.map((p) => p.price), [3000, 4500]);
    });

    test('day amounts on the calendar follow the price too', () {
      final items = dayItems(vendor: milk, year: 2026, month: 11,
          entries: const [], upTo: d(2026, 11, 30));
      expect(items[14]!.amount, 60);
      expect(items[15]!.amount, 64);
    });

    test('priceOn picks the latest change on or before the date', () {
      expect(priceOn(milk, d(2026, 11, 14)), 60);
      expect(priceOn(milk, d(2026, 11, 15)), 64);
      expect(priceOn(milk, d(2027, 1, 1)), 64);
    });
  });

  group('paid on delivery', () {
    const water = Vendor(id: 3, name: 'Water', kind: VendorKind.delivery, rate: 40,
        defaultQty: 1, unit: 'can', startDate: '2026-11-01', paysDaily: true);

    test('nothing is due when every day was paid', () {
      final b = nov(water);
      expect(b.gross, 1200);
      expect(b.paidDaily, 1200);
      expect(b.due, 0);
    });

    test('a day marked "not paid yet" stays due', () {
      final b = nov(water, entries: const [
        DayEntry(vendorId: 3, date: '2026-11-10', status: DayStatus.came,
            qty: 2, unpaid: true),
        DayEntry(vendorId: 3, date: '2026-11-11', status: DayStatus.skipped),
      ]);
      expect(b.unpaidDates, [d(2026, 11, 10)]);
      expect(b.due, 80); // 2 cans on the 10th
    });

    test('"paid today" payments reduce a normal bill', () {
      final b = nov(water.copyWith(paysDaily: false), payments: const [
        Payment(vendorId: 3, date: '2026-11-05', amount: 200,
            kind: PaymentKind.settlement, month: '2026-11', note: 'daily'),
      ]);
      expect(b.due, 1000);
    });
  });

  group('names follow the app language', () {
    test('setup-list names translate; typed names stay', () {
      const milk = Vendor(name: 'పాలు', presetKey: 'milk',
          kind: VendorKind.delivery, startDate: '2026-11-01');
      expect(milk.displayName('en'), 'Milk');
      expect(milk.displayName('hi'), 'दूध');
      const ramu = Vendor(name: 'Ramu milk', kind: VendorKind.delivery,
          startDate: '2026-11-01');
      expect(ramu.displayName('te'), 'Ramu milk');
    });

    test('old names are recognised, units translate', () {
      expect(presetKeyForName('పాలు'), 'milk');
      expect(presetKeyForName('చాకలి'), 'dhobi'); // older wording
      expect(presetKeyForName('Ramu'), '');
      expect(unitLabel('L', 'te'), 'లీటర్');
      expect(unitLabel('can', 'hi'), 'कैन');
      expect(unitLabel('kg', 'te'), 'kg');
    });
  });

  test('upgrading from version 3 tags setup-list names and adds prices', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('gh_v3');
    final path = '${dir.path}/v3.db';
    final old = await databaseFactoryFfiNoIsolate.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 3,
            onCreate: (db, _) async {
              await db.execute('''CREATE TABLE vendors(
                id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
                kind TEXT NOT NULL, rate REAL NOT NULL DEFAULT 0,
                default_qty REAL NOT NULL DEFAULT 1, unit TEXT NOT NULL DEFAULT '',
                salary REAL NOT NULL DEFAULT 0, paid_leaves INTEGER NOT NULL DEFAULT 0,
                weekly_off INTEGER NOT NULL DEFAULT 0, phone TEXT NOT NULL DEFAULT '',
                upi_id TEXT NOT NULL DEFAULT '',
                bill_start_day INTEGER NOT NULL DEFAULT 1,
                active INTEGER NOT NULL DEFAULT 1, start_date TEXT NOT NULL)''');
              await db.execute('''CREATE TABLE entries(id INTEGER PRIMARY KEY
                AUTOINCREMENT, vendor_id INTEGER NOT NULL, date TEXT NOT NULL,
                status TEXT NOT NULL, qty REAL NOT NULL DEFAULT 0,
                note TEXT NOT NULL DEFAULT '')''');
              await db.execute('''CREATE TABLE payments(id INTEGER PRIMARY KEY
                AUTOINCREMENT, vendor_id INTEGER NOT NULL, date TEXT NOT NULL,
                amount REAL NOT NULL, kind TEXT NOT NULL, month TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '')''');
              for (final n in ['పాలు', 'Ramu']) {
                await db.insert('vendors',
                    {'name': n, 'kind': 'delivery', 'rate': 60, 'start_date': '2026-11-01'});
              }
            }));
    await old.close();

    final db = await AppDb.openAt(path, databaseFactoryFfiNoIsolate);
    final vs = await db.vendors();
    expect(vs[0].presetKey, 'milk');
    expect(vs[0].displayName('en'), 'Milk');
    expect(vs[1].presetKey, '');
    await db.setRateFrom(vs[0].id!, '2026-11-15', 64);
    expect((await db.vendors())[0].rateChanges.single.value, 64);
    await db.close();
    await dir.delete(recursive: true);
  });
}
