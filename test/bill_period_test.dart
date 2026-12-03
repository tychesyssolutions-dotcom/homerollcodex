import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/bill_screen.dart' show billMessage, billTitle;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

void main() {
  test('shared payable includes previous debt and credit in every language', () {
    const v = Vendor(id: 1, name: 'Maid', kind: VendorKind.staff,
        salary: 3000, startDate: '2026-11-01');
    final b = computeBill(vendor: v, year: 2026, month: 11, entries: [],
        payments: [], upTo: d(2026, 11, 30));
    for (final lang in ['en', 'te', 'hi']) {
      expect(billMessage(b, lang, previous: 500), contains('₹3,500'));
      expect(billMessage(b, lang, previous: -500), contains('₹2,500'));
      expect(billMessage(b, lang, previous: -4000).split('\n').where((x) => x.contains('₹0')), isNotEmpty);
    }
  });

  group('start day 1 (unchanged)', () {
    const maid = Vendor(
        id: 1, name: 'Maid', kind: VendorKind.staff, salary: 3000,
        startDate: '2026-11-01');

    test('period is the calendar month', () {
      final p = periodFor(maid, 2026, 11);
      expect(p.start, d(2026, 11, 1));
      expect(p.end, d(2026, 11, 30));
      expect(p.days, 30);
      expect(p.key, '2026-11');
      expect(periodMonthOf(maid, d(2026, 11, 1)), d(2026, 11, 1));
      expect(periodMonthOf(maid, d(2026, 11, 30)), d(2026, 11, 1));
    });

    test('bill and message as before', () {
      final entries = [
        const DayEntry(vendorId: 1, date: '2026-11-03', status: DayStatus.skipped),
        // Next month's entry must not count.
        const DayEntry(vendorId: 1, date: '2026-12-01', status: DayStatus.skipped),
      ];
      final b = computeBill(vendor: maid, year: 2026, month: 11,
          entries: entries, payments: const [], upTo: d(2026, 12, 5));
      expect(b.daysCounted, 30);
      expect(b.gross, 2900);
      expect(b.skippedDays, [3]);
      expect(billTitle(b, 'en'), 'November 2026');
      expect(billMessage(b, 'en').split('\n').first, 'Maid · November 2026 bill');
    });
  });

  group('start day 10 across a month boundary', () {
    const maid = Vendor(
        id: 1, name: 'Maid', kind: VendorKind.staff, salary: 3000,
        billStartDay: 10, startDate: '2026-10-01');
    const milk = Vendor(
        id: 2, name: 'Milk', kind: VendorKind.delivery, rate: 60,
        defaultQty: 1, unit: 'L', billStartDay: 10, startDate: '2026-10-01');

    test('period runs 10 Nov to 9 Dec', () {
      final p = periodFor(maid, 2026, 11);
      expect(p.start, d(2026, 11, 10));
      expect(p.end, d(2026, 12, 9));
      expect(p.days, 30);
      expect(periodMonthOf(maid, d(2026, 11, 9)), d(2026, 10, 1));
      expect(periodMonthOf(maid, d(2026, 11, 10)), d(2026, 11, 1));
      expect(periodMonthOf(maid, d(2026, 12, 9)), d(2026, 11, 1));
      expect(periodMonthOf(maid, d(2027, 1, 5)), d(2026, 12, 1));
    });

    test('salary: per-day rate uses the period length; boundary days', () {
      final entries = [
        // 9 Nov belongs to the previous period.
        const DayEntry(vendorId: 1, date: '2026-11-09', status: DayStatus.skipped),
        const DayEntry(vendorId: 1, date: '2026-12-03', status: DayStatus.skipped),
        // 10 Dec belongs to the next period.
        const DayEntry(vendorId: 1, date: '2026-12-10', status: DayStatus.skipped),
      ];
      final b = computeBill(vendor: maid, year: 2026, month: 11,
          entries: entries, payments: const [], upTo: d(2026, 12, 31));
      expect(b.daysCounted, 30);
      expect(b.absences, 1);
      expect(b.deduction, 100); // 3000 / 30 days
      expect(b.gross, 2900);
      expect(b.skippedDates, [d(2026, 12, 3)]);
    });

    test('running bill counts up to today only', () {
      final b = computeBill(vendor: maid, year: 2026, month: 11,
          entries: const [], payments: const [], upTo: d(2026, 11, 26));
      expect(b.daysCounted, 17); // 10..26 Nov
      expect(b.gross, 1700);
    });

    test('deliveries across the boundary and the WhatsApp message', () {
      final entries = [
        const DayEntry(vendorId: 2, date: '2026-11-09', status: DayStatus.came, qty: 5),
        const DayEntry(vendorId: 2, date: '2026-11-12', status: DayStatus.skipped),
        const DayEntry(vendorId: 2, date: '2026-12-09', status: DayStatus.came, qty: 2),
        const DayEntry(vendorId: 2, date: '2026-12-10', status: DayStatus.came, qty: 5),
      ];
      final b = computeBill(vendor: milk, year: 2026, month: 11,
          entries: entries, payments: const [], upTo: d(2026, 12, 31));
      expect(b.units, 30); // 28 days × 1 L + 2 L on 9 Dec
      expect(b.gross, 1800);
      expect(b.changedQtyDates, {d(2026, 12, 9): 2.0});
      expect(billTitle(b, 'en'), '10 Nov – 9 Dec');
      final msg = billMessage(b, 'en');
      expect(msg.split('\n').first, 'Milk · 10 Nov – 9 Dec bill');
      expect(msg, contains('12 Nov'));
      expect(msg, contains('9 Dec (2 L)'));
      expect(billTitle(b, 'te'), '10 నవంబర్ – 9 డిసెంబర్');
    });

    test('calendar month view takes each day from its own period', () {
      final items = dayItems(vendor: maid, year: 2026, month: 11,
          entries: const [], upTo: d(2026, 11, 30));
      expect(items.length, 30);
      expect(items[9]!.amount, closeTo(96.77, 0.01)); // 10 Oct – 9 Nov: 3000 / 31 days
      expect(items[10]!.amount, 100); // 10 Nov – 9 Dec: 3000 / 30 days
    });
  });

  group('February', () {
    test('10 Feb – 9 Mar has 28 days (29 in a leap year)', () {
      const v = Vendor(name: 'Maid', kind: VendorKind.staff, salary: 2800,
          billStartDay: 10, startDate: '2027-01-01');
      final p = periodFor(v, 2027, 2);
      expect(p.start, d(2027, 2, 10));
      expect(p.end, d(2027, 3, 9));
      expect(p.days, 28);
      expect(periodFor(v, 2028, 2).days, 29);
      expect(periodFor(v, 2027, 1).days, 31); // 10 Jan – 9 Feb

      final b = computeBill(vendor: v.copyWith(id: 1), year: 2027, month: 2,
          entries: const [
            DayEntry(vendorId: 1, date: '2027-03-01', status: DayStatus.skipped),
          ],
          payments: const [], upTo: d(2027, 4, 1));
      expect(b.deduction, 100); // 2800 / 28
      expect(b.gross, 2700);
    });

    test('start day 28 and calendar-month February', () {
      const v28 = Vendor(name: 'X', kind: VendorKind.staff, billStartDay: 28,
          startDate: '2027-01-01');
      expect(periodFor(v28, 2027, 1).end, d(2027, 2, 27));
      expect(periodFor(v28, 2027, 2).end, d(2027, 3, 27));
      expect(periodFor(v28, 2027, 2).days, 28);
      const v1 = Vendor(name: 'Y', kind: VendorKind.staff, startDate: '2027-01-01');
      expect(periodFor(v1, 2027, 2).end, d(2027, 2, 28));
      expect(periodFor(v1, 2028, 2).end, d(2028, 2, 29));
    });
  });

  group('advances fall in the right period', () {
    const maid = Vendor(
        id: 1, name: 'Maid', kind: VendorKind.staff, salary: 3000,
        billStartDay: 10, startDate: '2026-10-01');

    test('an advance on 5 Dec belongs to the 10 Nov – 9 Dec bill', () {
      final key = ym(periodMonthOf(maid, d(2026, 12, 5)));
      expect(key, '2026-11');
      // ...and one on 5 Nov to the 10 Oct – 9 Nov bill.
      expect(ym(periodMonthOf(maid, d(2026, 11, 5))), '2026-10');
    });

    test('each bill only subtracts its own period\'s payments', () {
      final payments = [
        Payment(vendorId: 1, date: '2026-11-05', amount: 500,
            kind: PaymentKind.advance, month: ym(periodMonthOf(maid, d(2026, 11, 5)))),
        Payment(vendorId: 1, date: '2026-12-05', amount: 1000,
            kind: PaymentKind.advance, month: ym(periodMonthOf(maid, d(2026, 12, 5)))),
        const Payment(vendorId: 1, date: '2026-12-10', amount: 2000,
            kind: PaymentKind.settlement, month: '2026-11'),
      ];
      final oct = computeBill(vendor: maid, year: 2026, month: 10,
          entries: const [], payments: payments, upTo: d(2026, 12, 31));
      final nov = computeBill(vendor: maid, year: 2026, month: 11,
          entries: const [], payments: payments, upTo: d(2026, 12, 31));
      expect(oct.advances, 500);
      expect(oct.settled, 0);
      expect(nov.advances, 1000);
      expect(nov.settled, 2000);
      expect(nov.due, 0); // 3000 - 1000 - 2000
    });
  });

  test('upgrading an existing database keeps helpers on day 1', () async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('gh_migrate');
    final path = '${dir.path}/old.db';
    // A database as the previous app version (schema 2) left it.
    final old = await databaseFactoryFfiNoIsolate.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 2,
            onCreate: (db, _) async {
              await db.execute('''CREATE TABLE vendors(
                id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
                kind TEXT NOT NULL, rate REAL NOT NULL DEFAULT 0,
                default_qty REAL NOT NULL DEFAULT 1, unit TEXT NOT NULL DEFAULT '',
                salary REAL NOT NULL DEFAULT 0, paid_leaves INTEGER NOT NULL DEFAULT 0,
                weekly_off INTEGER NOT NULL DEFAULT 0, phone TEXT NOT NULL DEFAULT '',
                upi_id TEXT NOT NULL DEFAULT '', active INTEGER NOT NULL DEFAULT 1,
                start_date TEXT NOT NULL)''');
              await db.execute('''CREATE TABLE entries(id INTEGER PRIMARY KEY
                AUTOINCREMENT, vendor_id INTEGER NOT NULL, date TEXT NOT NULL,
                status TEXT NOT NULL, qty REAL NOT NULL DEFAULT 0,
                note TEXT NOT NULL DEFAULT '')''');
              await db.execute('''CREATE TABLE payments(id INTEGER PRIMARY KEY
                AUTOINCREMENT, vendor_id INTEGER NOT NULL, date TEXT NOT NULL,
                amount REAL NOT NULL, kind TEXT NOT NULL, month TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '')''');
              await db.insert('vendors', {
                'name': 'Maid', 'kind': 'staff', 'salary': 3000,
                'start_date': '2026-01-01'
              });
            }));
    await old.close();

    final db = await AppDb.openAt(path, databaseFactoryFfiNoIsolate);
    final vendors = await db.vendors();
    expect(vendors.single.name, 'Maid');
    expect(vendors.single.billStartDay, 1);
    await db.close();
    await dir.delete(recursive: true);
  });
}
