import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A snapshot of every table, for comparing databases.
Future<String> snapshot(AppDb db) async => jsonEncode({
      'v': [for (final v in await db.vendors()) v.toMap()],
      'e': [for (final e in await db.allEntries()) e.toMap()],
      'p': [for (final p in await db.allPayments()) p.toMap()],
      'r': [for (final r in await db.allRates()) r.toMap()],
    });

/// Each call is a separate, empty in-memory database.
Future<AppDb> freshDb() => AppDb.openAt(
    inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
    singleInstance: false);

Future<void> seed(AppDb db) async {
  final milk = await db.insertVendor(const Vendor(
      name: 'Milk', kind: VendorKind.delivery, rate: 60, defaultQty: 1.5,
      unit: 'L', startDate: '2026-10-01', phone: '9848012345'));
  final maid = await db.insertVendor(const Vendor(
      name: 'సరోజ', kind: VendorKind.staff, salary: 3000, paidLeaves: 2,
      weeklyOff: 7, startDate: '2026-10-01', upiId: 'saroja@okaxis'));
  await db.setDay(DayEntry(vendorId: milk, date: '2026-11-07', status: DayStatus.skipped));
  await db.setDay(DayEntry(vendorId: milk, date: '2026-11-14', status: DayStatus.came, qty: 2.5, note: 'guests'));
  await db.setDay(DayEntry(vendorId: maid, date: '2026-11-03', status: DayStatus.halfDay));
  await db.addPayment(Payment(vendorId: maid, date: '2026-11-12', amount: 1000,
      kind: PaymentKind.advance, month: '2026-11', note: 'అడ్వాన్స్'));
  await db.addPayment(Payment(vendorId: milk, date: '2026-11-01', amount: 1800,
      kind: PaymentKind.settlement, month: '2026-10'));
  await db.setRateFrom(milk, '2026-11-15', 64); // price history is backed up too
}

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 11, 26, 13, 5);

  test('export then restore into another database gives identical data', () async {
    final a = await freshDb();
    await seed(a);
    final text = await exportBackup(a, lang: 'te', now: now);

    final b = await freshDb();
    // b has different data that must be fully replaced.
    await b.insertVendor(const Vendor(
        name: 'Old', kind: VendorKind.fixed, rate: 250, startDate: '2026-01-01'));

    expect(await snapshot(b), isNot(await snapshot(a))); // really separate

    final data = parseBackup(text);
    expect(data.version, backupVersion);
    expect(data.lang, 'te');
    expect(data.exportedAt, now);
    await restoreBackup(b, data);

    expect(await snapshot(b), await snapshot(a));
    // And a second export round-trips to the same file.
    expect(await exportBackup(b, lang: 'te', now: now), text);
    await a.close();
    await b.close();
  });

  group('invalid files are rejected and data is unchanged', () {
    late AppDb db;
    late String before;
    late String good;

    setUp(() async {
      db = await freshDb();
      await seed(db);
      before = await snapshot(db);
      good = await exportBackup(db, lang: 'en', now: now);
    });
    tearDown(() => db.close());

    Map<String, dynamic> goodJson() => jsonDecode(good) as Map<String, dynamic>;

    final cases = <String, String Function(Map<String, dynamic>)>{
      'not JSON': (_) => 'hello',
      'wrong app': (j) => jsonEncode(j..['app'] = 'other'),
      'missing version': (j) => jsonEncode(j..remove('version')),
      'newer version': (j) => jsonEncode(j..['version'] = backupVersion + 1),
      'bad language': (j) => jsonEncode(j..['settings'] = {'lang': 'fr'}),
      'vendors not a list': (j) => jsonEncode(j..['vendors'] = {}),
      'bad status': (j) {
        (j['entries'] as List).first['status'] = 'flying';
        return jsonEncode(j);
      },
      'entry for missing helper': (j) {
        (j['entries'] as List).first['vendor_id'] = 999;
        return jsonEncode(j);
      },
      'duplicate ids': (j) {
        final p = j['payments'] as List;
        p.last['id'] = p.first['id'];
        return jsonEncode(j);
      },
      'amount is text': (j) {
        (j['payments'] as List).first['amount'] = 'lots';
        return jsonEncode(j);
      },
    };

    for (final c in cases.entries) {
      test(c.key, () async {
        final text = c.value(goodJson());
        expect(() => parseBackup(text), throwsA(isA<BackupException>()));
        expect(await snapshot(db), before);
      });
    }
  });

  test('a failure during restore rolls back and keeps the old data', () async {
    final db = await freshDb();
    await seed(db);
    final before = await snapshot(db);
    // Passes parsing, but the second vendor reuses an id, so the insert
    // fails half way through the transaction.
    final data = parseBackup(await exportBackup(db, lang: 'en', now: now));
    final bad = BackupData(
      version: data.version,
      exportedAt: data.exportedAt,
      lang: data.lang,
      vendors: [data.vendors.first, data.vendors.first],
      entries: data.entries,
      payments: data.payments,
    );
    await expectLater(restoreBackup(db, bad), throwsA(anything));
    expect(await snapshot(db), before);
    await db.close();
  });

  test('a version 1 backup (no price history) still restores', () async {
    final db = await freshDb();
    await seed(db);
    final j = jsonDecode(await exportBackup(db, lang: 'te', now: now))
        as Map<String, dynamic>;
    j['version'] = 1;
    j.remove('rates');
    final data = parseBackup(jsonEncode(j));
    expect(data.rates, isEmpty);
    final other = await freshDb();
    await restoreBackup(other, data);
    expect((await other.vendors()).length, 2);
    await db.close();
    await other.close();
  });

  test('paymentCount counts one helper\'s advances and payments', () async {
    final db = await freshDb();
    await seed(db);
    final ids = [for (final v in await db.vendors()) v.id!];
    expect(await db.paymentCount(ids[0]), 1); // milk: one settlement
    expect(await db.paymentCount(ids[1]), 1); // maid: one advance
    expect(await db.paymentCount(999), 0);
    await db.close();
  });

  test('a card EMI (no due day of its own) backs up and restores', () async {
    final a = await freshDb();
    await seed(a);
    final card = await a.saveBill(RecurringBill(
        category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-04-01'));
    await a.saveBill(RecurringBill(category: 'card_emi', since: '2026-04-01')
      ..parentId = card
      ..name = 'Phone'
      ..amount = 2500
      ..dueDay = 0
      ..everyDays = 0
      ..emiTotal = 12);
    final text = await exportBackup(a, lang: 'en', now: now);
    final data = parseBackup(text);
    final b = await freshDb();
    await restoreBackup(b, data);
    final bills = await b.bills();
    final emi = bills.singleWhere((x) => x.category == 'card_emi');
    expect(emi.parentId, card);
    expect(emi.amount, 2500);
    expect(await exportBackup(b, lang: 'en', now: now), text);
  });

  test('a card EMI without its card is still refused', () async {
    final a = await freshDb();
    await a.saveBill(RecurringBill(category: 'card_emi', since: '2026-04-01')
      ..name = 'Phone'
      ..amount = 2500);
    final text = await exportBackup(a, lang: 'en', now: now);
    expect(() => parseBackup(text), throwsA(isA<BackupException>()));
  });
}
