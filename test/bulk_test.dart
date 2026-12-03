import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/bulk.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

Future<AppDb> freshDb() => AppDb.openAt(
    inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
    singleInstance: false);

/// Every entry row, ids included, so "exactly as before" can be checked.
Future<String> entriesSnapshot(AppDb db) async =>
    jsonEncode([for (final e in await db.allEntries()) e.toMap()]);

void main() {
  sqfliteFfiInit();

  test('bulk marking clips to a stopped helper last day', () {
    final v = Vendor(id: 99, name: 'Milk', kind: VendorKind.delivery, rate: 60,
        startDate: '2026-11-01', endDate: '2026-11-10');
    final plan = planRange(vendor: v, from: DateTime(2026, 11, 9),
        to: DateTime(2026, 11, 12), today: DateTime(2026, 11, 20), status: DayStatus.skipped);
    expect(plan.map((e) => e.date), ['2026-11-09', '2026-11-10']);
  });

  final today = d(2026, 11, 26);

  const milk = Vendor(
      id: 1, name: 'Milk', kind: VendorKind.delivery, rate: 60,
      defaultQty: 1, unit: 'L', startDate: '2026-11-05');
  const maid = Vendor(
      id: 2, name: 'Maid', kind: VendorKind.staff, salary: 3000,
      weeklyOff: 7, startDate: '2026-10-01'); // Sundays off
  const dhobi = Vendor(
      id: 3, name: 'Dhobi', kind: VendorKind.dhobi, rate: 10,
      startDate: '2026-10-01');

  group('planRange', () {
    test('clips to the start date and to today', () {
      final p = planRange(vendor: milk, from: d(2026, 11, 1), to: d(2026, 12, 3),
          status: DayStatus.skipped, today: today);
      expect(p.first.date, '2026-11-05'); // helper started on the 5th
      expect(p.last.date, '2026-11-26'); // no future days
      expect(p.length, 22);
      expect(p.every((e) => e.status == DayStatus.skipped && e.qty == 0), true);
    });

    test('a reversed range works the same', () {
      final a = planRange(vendor: milk, from: d(2026, 11, 10), to: d(2026, 11, 12),
          status: DayStatus.skipped, today: today);
      final b = planRange(vendor: milk, from: d(2026, 11, 12), to: d(2026, 11, 10),
          status: DayStatus.skipped, today: today);
      expect([for (final e in b) e.date], [for (final e in a) e.date]);
    });

    test('came with a quantity', () {
      final p = planRange(vendor: milk, from: d(2026, 11, 10), to: d(2026, 11, 11),
          status: DayStatus.came, qty: 2.5, today: today);
      expect([for (final e in p) e.qty], [2.5, 2.5]);
    });

    test('staff weekly offs are left alone', () {
      // 16–22 Nov 2026 is Monday to Sunday.
      final p = planRange(vendor: maid, from: d(2026, 11, 16), to: d(2026, 11, 22),
          status: DayStatus.paidLeave, today: today);
      expect(p.length, 6);
      expect(p.any((e) => e.date == '2026-11-22'), false);
    });

    test('whole range in the future or before the start gives nothing', () {
      expect(planRange(vendor: milk, from: d(2026, 12, 1), to: d(2026, 12, 5),
          status: DayStatus.skipped, today: today), isEmpty);
      expect(planRange(vendor: milk, from: d(2026, 10, 1), to: d(2026, 11, 4),
          status: DayStatus.skipped, today: today), isEmpty);
      expect(planRange(vendor: dhobi, from: d(2026, 11, 1), to: d(2026, 11, 5),
          status: DayStatus.skipped, today: today), isEmpty);
    });
  });

  group('planAway', () {
    final vendors = [milk, maid, dhobi, milk.copyWith(id: 4, active: false)];

    test('only active deliveries unless staff are included', () {
      final p = planAway(vendors: vendors, from: d(2026, 11, 20),
          to: d(2026, 11, 21), today: today);
      expect({for (final e in p) e.vendorId}, {1});
      expect(p.length, 2);
    });

    test('staff included with the chosen status, weekly off skipped', () {
      final p = planAway(vendors: vendors, from: d(2026, 11, 21),
          to: d(2026, 11, 23), today: today,
          includeStaff: true, staffStatus: DayStatus.holiday);
      final staff = p.where((e) => e.vendorId == 2).toList();
      expect([for (final e in staff) e.date], ['2026-11-21', '2026-11-23']);
      expect(staff.every((e) => e.status == DayStatus.holiday), true);
      expect(p.where((e) => e.vendorId == 1).length, 3);
    });
  });

  group('saving a range and undo', () {
    late AppDb db;
    late int milkId;

    setUp(() async {
      db = await freshDb();
      milkId = await db.insertVendor(milk.copyWith(id: null));
      // Existing data: a recorded day inside the range, one outside it,
      // and another helper's entry on a day inside the range.
      await db.setDay(DayEntry(vendorId: milkId, date: '2026-11-11',
          status: DayStatus.came, qty: 3, note: 'guests'));
      await db.setDay(DayEntry(vendorId: milkId, date: '2026-11-20',
          status: DayStatus.skipped));
      await db.addEntry(const DayEntry(vendorId: 99, date: '2026-11-12',
          status: DayStatus.given, qty: 4));
    });
    tearDown(() => db.close());

    test('saves every day of the range, replacing what was there', () async {
      final plan = planRange(vendor: milk.copyWith(id: milkId),
          from: d(2026, 11, 10), to: d(2026, 11, 14),
          status: DayStatus.skipped, today: today);
      final undo = await db.setDays(plan);

      expect(undo.days, 5);
      expect(undo.previous.single.note, 'guests'); // the day it replaced
      final mine = (await db.entriesForVendor(milkId))
          .where((e) => e.date.compareTo('2026-11-15') < 0)
          .toList();
      expect([for (final e in mine) e.date],
          ['2026-11-10', '2026-11-11', '2026-11-12', '2026-11-13', '2026-11-14']);
      expect(mine.every((e) => e.status == DayStatus.skipped), true);
      // Untouched: the day outside the range and the other helper.
      expect((await db.entriesForVendor(milkId)).any((e) => e.date == '2026-11-20'), true);
      expect((await db.entriesForVendor(99)).single.qty, 4);
    });

    test('undo restores exactly what was there before', () async {
      final before = await entriesSnapshot(db);
      final undo = await db.setDays(planRange(vendor: milk.copyWith(id: milkId),
          from: d(2026, 11, 9), to: d(2026, 11, 21),
          status: DayStatus.came, qty: 2, today: today));
      expect(await entriesSnapshot(db), isNot(before));

      await db.undoDays(undo);
      expect(await entriesSnapshot(db), before); // same rows, same ids
    });

    test('the bill follows the saved range and returns after undo', () async {
      final v = milk.copyWith(id: milkId);
      Future<MonthBill> billNow() async => computeBill(
          vendor: v, year: 2026, month: 11,
          entries: await db.entriesForMonth('2026-11'),
          payments: const [], upTo: today);
      final before = await billNow();
      final undo = await db.setDays(planRange(vendor: v,
          from: d(2026, 11, 15), to: d(2026, 11, 19),
          status: DayStatus.skipped, today: today));
      final during = await billNow();
      expect(during.units, before.units - 5);
      expect(during.skippedDays, containsAll([15, 16, 17, 18, 19]));

      await db.undoDays(undo);
      expect((await billNow()).gross, before.gross);
    });
  });
}
