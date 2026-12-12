import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppDb> freshDb() => AppDb.openAt(
    inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
    singleInstance: false);

GroceryList sample() => GroceryList(date: '2026-11-26', lines: [
      GroceryLine(key: 'toor', qty: '1 కేజీ'),
      GroceryLine(key: 'sunflower', qty: '1 ప్యాకెట్'),
      GroceryLine(name: 'పూజ పూలు', qty: '2 మూరలు'),
    ]);

void main() {
  sqfliteFfiInit();

  test('catalogue: 100+ items, unique keys, every name in te/hi/en, valid category', () {
    expect(groceryCatalogue.length, greaterThanOrEqualTo(100));
    expect(groceryCatalogue.map((i) => i.key).toSet().length, groceryCatalogue.length);
    final cats = groceryCats.map((c) => c.key).toSet();
    for (final i in groceryCatalogue) {
      expect(cats, contains(i.cat));
      for (final l in ['en', 'te', 'hi']) {
        expect(i.names[l], isNotEmpty, reason: '${i.key} $l');
      }
    }
  });

  test('quick quantities use the app language; pieces have no unit word', () {
    expect(quickQtys(GUnit.kg, 'te'), contains('½ కేజీ'));
    expect(quickQtys(GUnit.g, 'hi'), contains('200 ग्राम'));
    expect(quickQtys(GUnit.l, 'en'), contains('½ L'));
    expect(quickQtys(GUnit.pc, 'te'), contains('12'));
  });

  test('WhatsApp message lists every item with its quantity', () {
    final m = groceryMessage(sample(), 'te', 'సరుకుల లిస్టు', '26 నవంబర్');
    expect(m, startsWith('🛒 సరుకుల లిస్టు · 26 నవంబర్\n'));
    expect(m, contains('1. కందిపప్పు – 1 కేజీ'));
    expect(m, contains('2. సన్‌ఫ్లవర్ నూనె – 1 ప్యాకెట్'));
    expect(m, contains('3. పూజ పూలు – 2 మూరలు'));
    // A box to tick on each line, and how to answer back.
    expect(m, contains('☐ 1. కందిపప్పు – 1 కేజీ'));
    expect(m, contains('☐ ని ✅'));
  });

  test('amount: the total wins; otherwise item prices add up', () {
    final g = sample();
    expect(g.amount, 0);
    g.lines[0].price = 160;
    g.lines[1].price = 145;
    expect(g.amount, 305);
    g.total = 1480;
    expect(g.amount, 1480);
  });

  test('unpaid lists add to what is owed; spend counts by month', () {
    final a = sample()..total = 500..paid = false;
    final b = sample()..total = 300;
    final c = sample()
      ..date = '2026-10-30'
      ..total = 200;
    expect(groceryUnpaid([a, b, c]), 500);
    expect(grocerySpend([a, b, c], DateTime(2026, 11)), 800);
    expect(grocerySpend([a, b, c], DateTime(2026, 10)), 200);
    // A list from 30 Oct whose bill was added on 2 Nov counts in November.
    c.billDate = '2026-11-02';
    expect(grocerySpend([a, b, c], DateTime(2026, 11)), 1000);
    expect(grocerySpend([a, b, c], DateTime(2026, 10)), 0);
  });

  test('typed items are remembered; "same as last time" drops prices', () {
    final g = sample()..lines[0].price = 160..total = 900;
    expect(rememberedItems([g]), ['పూజ పూలు']);
    final copy = g.copyFor(DateTime(2026, 12, 3));
    expect(copy.date, '2026-12-03');
    expect(copy.lines.length, 3);
    expect(copy.amount, 0);
    expect(copy.id, isNull);
  });

  test('saved in the database and in the backup (v3); a v2 backup keeps lists', () async {
    final db = await freshDb();
    final g = sample()..total = 1480..paid = false;
    g.id = await db.saveGroceryList(g);
    final back = (await db.groceryLists()).single;
    expect(back.lines[2].name, 'పూజ పూలు');
    expect(back.total, 1480);
    expect(back.paid, isFalse);

    final text = await exportBackup(db, lang: 'te', now: DateTime(2026, 11, 26));
    final data = parseBackup(text);
    expect(data.groceries!.single.lines.length, 3);

    final other = await freshDb();
    await restoreBackup(other, data);
    expect((await other.groceryLists()).single.total, 1480);

    // An older (v2) file has no groceries: the phone's lists stay.
    final v2 = jsonDecode(text) as Map<String, dynamic>
      ..['version'] = 2
      ..remove('groceries');
    await restoreBackup(other, parseBackup(jsonEncode(v2)));
    expect((await other.groceryLists()).length, 1);
  });

  test('search in any language or in English letters', () {
    bool f(String key, String q) => groceryMatches(groceryItemByKey(key)!, q);
    expect(f('toor', 'kandi'), isTrue);
    expect(f('toor', 'కంది'), isTrue);
    expect(f('sugar', 'panchadara'), isTrue);
    expect(f('sugar', 'चीनी'), isTrue);
    expect(f('sugar', 'పంచదార'), isTrue);
    expect(f('sugar', 'kandi'), isFalse);
  });

  test('voice: several items with their quantities in one sentence', () {
    final r = parseGrocerySpeech('కందిపప్పు ఒక కేజీ వేరుశనగ నూనె రెండు ప్యాకెట్లు చక్కెర');
    expect([for (final x in r) x.item.key], ['toor', 'groundnut_oil', 'sugar']);
    expect(r[0].qty, 'ఒక కేజీ');
    expect(r[1].qty, 'రెండు ప్యాకెట్లు');
    expect(r[2].qty, '');
    final te = parseGrocerySpeech('ఒక కేజీ కందిపప్పు రెండు ప్యాకెట్లు నూనె');
    expect(te[0].qty, 'ఒక కేజీ');
    expect(te[1].qty, 'రెండు ప్యాకెట్లు');
    final h = parseGrocerySpeech('आधा किलो चीनी और एक पैकेट दही', qtyFirst: true);
    expect([for (final x in h) x.item.key], ['sugar', 'curd']);
    expect(h[0].qty, 'आधा किलो');
    expect(h[1].qty, 'एक पैकेट');
  });

  test('backup carries settings (name, Simple, shop number); unknown keys are ignored', () async {
    final db = await freshDb();
    final text = await exportBackup(db, lang: 'te', now: DateTime(2026, 11, 27),
        prefs: {'userName': 'Lakshmi', 'simpleMode': true, 'groceryShopPhone': '9848012345'});
    final m = jsonDecode(text) as Map<String, dynamic>;
    (m['settings'] as Map)['evil'] = 'x';
    (m['settings'] as Map)['voiceOut'] = 'yes'; // wrong type: dropped
    final d = parseBackup(jsonEncode(m));
    expect(d.prefs, {'userName': 'Lakshmi', 'simpleMode': true, 'groceryShopPhone': '9848012345'});
  });

  test('deleting a helper can be undone with everything back', () async {
    final db = await freshDb();
    final id = await db.insertVendor(const Vendor(name: 'Maid', kind: VendorKind.staff,
        salary: 3000, startDate: '2026-11-01'));
    await db.addPayment(Payment(vendorId: id, date: '2026-11-10', amount: 500,
        kind: PaymentKind.advance, month: '2026-11'));
    final snap = await db.deleteVendorWithUndo(id);
    expect(await db.vendors(), isEmpty);
    await db.undoDeleteVendor(snap);
    expect((await db.vendors()).single.id, id);
    expect((await db.allPayments()).single.amount, 500);
  });

  test('weekly auto backup: due after 7 days; only the newest 5 are kept', () {
    expect(autoBackupDue(null, DateTime(2026, 11, 27)), isTrue);
    expect(autoBackupDue(DateTime(2026, 11, 22), DateTime(2026, 11, 27)), isFalse);
    expect(autoBackupDue(DateTime(2026, 11, 20), DateTime(2026, 11, 27)), isTrue);
    final names = [for (var d = 1; d <= 7; d++) 'ghar_hisab_auto_2026-11-0$d.json'];
    expect(autoBackupsToDelete(names),
        ['ghar_hisab_auto_2026-11-01.json', 'ghar_hisab_auto_2026-11-02.json']);
  });

  test('price memory: last price and the one before, newest first', () {
    GroceryList l(String d, double p, {int? id}) => GroceryList(id: id, date: d, lines: [
          GroceryLine(key: 'toor', qty: '1 కేజీ', price: p),
        ]);
    final lists = [l('2026-09-01', 145, id: 1), l('2026-11-01', 160, id: 2), l('2026-11-20', 0, id: 3)];
    final m = priceMemory(lists, key: 'toor')!;
    expect(m.price, 160);
    expect(m.before, 145);
    expect(m.date, '2026-11-01');
    expect(priceMemory(lists, key: 'toor', skipListId: 2)!.price, 145);
    expect(priceMemory(lists, key: 'sugar'), isNull);
  });
}
