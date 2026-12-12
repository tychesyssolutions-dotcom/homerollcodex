// Upgrading a real old database: test/fixtures/homeroll_v13.db was made by
// the first release's own code (version 13, the oldest in git), with
// helpers, days, payments, a price change, bills, expenses and groceries.
// Opening it runs every upgrade step, 14 to today.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<String> copyFixture() async {
  final dir = await Directory.systemTemp.createTemp('homeroll_upgrade');
  final path = '${dir.path}/ghar_hisab.db';
  File('test/fixtures/homeroll_v13.db').copySync(path);
  return path;
}

/// Each table's columns: name → type and default.
Future<Map<String, Map<String, String>>> schema(Database db) async {
  final out = <String, Map<String, String>>{};
  final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' "
      "AND name NOT LIKE 'android_%' ORDER BY name");
  for (final t in tables) {
    final name = t['name'] as String;
    out[name] = {
      for (final c in await db.rawQuery('PRAGMA table_info($name)'))
        c['name'] as String: '${c['type']} ${c['notnull']} ${c['dflt_value']}',
    };
  }
  return out;
}

void main() {
  sqfliteFfiInit();
  final f = databaseFactoryFfiNoIsolate;

  test('the old database starts at version 13', () async {
    final db = await f.openDatabase(await copyFixture());
    expect(await db.getVersion(), 13);
    await db.close();
  });

  test('upgraded tables have exactly the columns of a new install', () async {
    final path = await copyFixture();
    await (await AppDb.openAt(path, f, singleInstance: false)).close();
    final upgraded = await f.openDatabase(path);
    expect(await upgraded.getVersion(), 25);
    final dir = await Directory.systemTemp.createTemp('homeroll_new');
    await (await AppDb.openAt('${dir.path}/new.db', f, singleInstance: false)).close();
    final fresh = await f.openDatabase('${dir.path}/new.db');
    final a = await schema(upgraded), b = await schema(fresh);
    expect(a.keys.toSet(), b.keys.toSet());
    for (final t in b.keys) {
      expect(a[t]!.keys.toSet(), b[t]!.keys.toSet(), reason: 'columns of $t');
    }
    await upgraded.close();
    await fresh.close();
  });

  test('every record survives and the bills still add up', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
    final db = await AppDb.openAt(await copyFixture(), f, singleInstance: false);
    final s = await AppState.openWith(db, await SharedPreferences.getInstance(),
        now: () => DateTime(2026, 11, 30));
    expect(s.vendors.map((v) => v.name), unorderedEquals(['Milk', 'Maid', 'Dhobi']));
    final milk = s.vendors.firstWhere((v) => v.name == 'Milk');
    final maid = s.vendors.firstWhere((v) => v.name == 'Maid');
    final dhobi = s.vendors.firstWhere((v) => v.name == 'Dhobi');
    expect(maid.phone, '9848012345');
    expect(maid.billStartDay, 1); // old helpers keep calendar-month bills
    // Milk: 1 L a day, skipped 7 Nov, 2 L on 14 Nov, ₹60 then ₹64 from 15 Nov.
    final mb = s.billFor(milk, DateTime(2026, 11));
    expect(mb.gross, 14 * 60 + 16 * 64); // 1–14 Nov: 13 days at 1 L + 2 L on the 14th
    final kb = s.billFor(dhobi, DateTime(2026, 11));
    expect(kb.gross, 120);
    final b = s.billFor(maid, DateTime(2026, 11));
    expect(b.gross, greaterThan(0));
    expect(s.paymentsFor(maid, DateTime(2026, 11)).single.amount, 1000);
    expect(s.bills.map((x) => x.category), unorderedEquals(['rent', 'gas']));
    expect(s.expenses.map((x) => x.amount), unorderedEquals([15000.0, 500.0]));
    expect(s.groceries.single.lines.map((l) => l.qty), ['1 kg', '2']);
    // And the upgraded data backs up and restores cleanly.
    final text = await exportBackup(db, lang: 'en', now: DateTime(2026, 11, 30));
    final copy = await AppDb.openAt(inMemoryDatabasePath, f, singleInstance: false);
    await restoreBackup(copy, parseBackup(text));
    expect((await copy.vendors()).length, 3);
  });

  test('opening an upgraded database again changes nothing', () async {
    final path = await copyFixture();
    await (await AppDb.openAt(path, f, singleInstance: false)).close();
    final once = await f.openDatabase(path);
    final first = await schema(once);
    await once.close();
    await (await AppDb.openAt(path, f, singleInstance: false)).close();
    final twice = await f.openDatabase(path);
    expect(await schema(twice), first);
    await twice.close();
  });
}
