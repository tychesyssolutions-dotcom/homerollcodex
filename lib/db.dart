import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'bulk.dart';
import 'expenses.dart';
import 'grocery.dart';
import 'models.dart';
import 'strings.dart' show presetKeyForName;

/// Local SQLite storage. Everything stays on the phone.
class AppDb {
  AppDb._(this._db);
  final Database _db;

  static Future<AppDb> open() async {
    final dir = await getDatabasesPath();
    return openAt(p.join(dir, 'ghar_hisab.db'), databaseFactory);
  }

  /// Opens the database at [path] with [factory] (tests use an in-memory
  /// FFI database).
  static Future<AppDb> openAt(String path, DatabaseFactory factory,
      {bool singleInstance = true}) async {
    final db = await factory.openDatabase(path,
        options: OpenDatabaseOptions(
      singleInstance: singleInstance,
      version: 13,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
              "ALTER TABLE vendors ADD COLUMN upi_id TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 3) {
          // Existing helpers keep calendar-month bills.
          await db.execute(
              'ALTER TABLE vendors ADD COLUMN bill_start_day INTEGER NOT NULL DEFAULT 1');
        }
        if (oldVersion < 4) {
          await db.execute(
              "ALTER TABLE vendors ADD COLUMN preset_key TEXT NOT NULL DEFAULT ''");
          await db.execute(
              'ALTER TABLE vendors ADD COLUMN pays_daily INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              'ALTER TABLE entries ADD COLUMN unpaid INTEGER NOT NULL DEFAULT 0');
          await _createRates(db);
          // Helpers made from the setup list now follow the app language.
          for (final row in await db.query('vendors', columns: ['id', 'name'])) {
            final key = presetKeyForName(row['name'] as String);
            if (key.isNotEmpty) {
              await db.update('vendors', {'preset_key': key},
                  where: 'id = ?', whereArgs: [row['id']]);
            }
          }
        }
        if (oldVersion < 5) {
          await db.execute(
              "ALTER TABLE vendors ADD COLUMN end_date TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 6) await _createGroceries(db);
        if (oldVersion < 7) {
          await db.execute(
              "ALTER TABLE vendors ADD COLUMN person TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 8 && oldVersion >= 6) {
          await db.execute(
              "ALTER TABLE grocery_lists ADD COLUMN kind TEXT NOT NULL DEFAULT 'grocery'");
        }
        if (oldVersion < 13) await _createExpenses(db);
        if (oldVersion < 12) {
          await db.execute(
              "ALTER TABLE vendors ADD COLUMN item_rates TEXT NOT NULL DEFAULT ''");
          await db.execute(
              "ALTER TABLE entries ADD COLUMN items TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 11) {
          await db.execute(
              "ALTER TABLE vendors ADD COLUMN person_alt TEXT NOT NULL DEFAULT ''");
        }
        if (oldVersion < 10) {
          await db.execute(
              'ALTER TABLE vendors ADD COLUMN work_days INTEGER NOT NULL DEFAULT 0');
        }
        if (oldVersion < 9 && oldVersion >= 6) {
          await db.execute(
              "ALTER TABLE grocery_lists ADD COLUMN bill_date TEXT NOT NULL DEFAULT ''");
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE vendors(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            kind TEXT NOT NULL,
            rate REAL NOT NULL DEFAULT 0,
            default_qty REAL NOT NULL DEFAULT 1,
            unit TEXT NOT NULL DEFAULT '',
            salary REAL NOT NULL DEFAULT 0,
            paid_leaves INTEGER NOT NULL DEFAULT 0,
            weekly_off INTEGER NOT NULL DEFAULT 0,
            work_days INTEGER NOT NULL DEFAULT 0,
            phone TEXT NOT NULL DEFAULT '',
            upi_id TEXT NOT NULL DEFAULT '',
            bill_start_day INTEGER NOT NULL DEFAULT 1,
            preset_key TEXT NOT NULL DEFAULT '',
            person TEXT NOT NULL DEFAULT '',
            person_alt TEXT NOT NULL DEFAULT '',
            item_rates TEXT NOT NULL DEFAULT '',
            pays_daily INTEGER NOT NULL DEFAULT 0,
            end_date TEXT NOT NULL DEFAULT '',
            active INTEGER NOT NULL DEFAULT 1,
            start_date TEXT NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE entries(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            vendor_id INTEGER NOT NULL,
            date TEXT NOT NULL,
            status TEXT NOT NULL,
            qty REAL NOT NULL DEFAULT 0,
            note TEXT NOT NULL DEFAULT '',
            unpaid INTEGER NOT NULL DEFAULT 0,
            items TEXT NOT NULL DEFAULT ''
          )''');
        await db.execute(
            'CREATE INDEX idx_entries_vendor_date ON entries(vendor_id, date)');
        await db.execute('''
          CREATE TABLE payments(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            vendor_id INTEGER NOT NULL,
            date TEXT NOT NULL,
            amount REAL NOT NULL,
            kind TEXT NOT NULL,
            month TEXT NOT NULL,
            note TEXT NOT NULL DEFAULT ''
          )''');
        await _createRates(db);
        await _createGroceries(db);
        await _createExpenses(db);
      },
    ));
    return AppDb._(db);
  }

  static Future<void> _createRates(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE rates(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        vendor_id INTEGER NOT NULL,
        from_date TEXT NOT NULL,
        value REAL NOT NULL
      )''');
    await db.execute(
        'CREATE UNIQUE INDEX idx_rates_vendor_from ON rates(vendor_id, from_date)');
  }

  static Future<void> _createGroceries(DatabaseExecutor db) => db.execute('''
      CREATE TABLE grocery_lists(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL DEFAULT 'grocery',
        date TEXT NOT NULL,
        items TEXT NOT NULL,
        total REAL NOT NULL DEFAULT 0,
        paid INTEGER NOT NULL DEFAULT 1,
        bill_date TEXT NOT NULL DEFAULT ''
      )''');

  static Future<void> _createExpenses(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        method TEXT NOT NULL DEFAULT 'cash',
        bill_id INTEGER
      )''');
    await db.execute('''
      CREATE TABLE bills(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        name TEXT NOT NULL DEFAULT '',
        amount REAL NOT NULL DEFAULT 0,
        due_day INTEGER NOT NULL DEFAULT 0,
        every_days INTEGER NOT NULL DEFAULT 0,
        last_paid TEXT NOT NULL DEFAULT '',
        since TEXT NOT NULL
      )''');
  }

  // ---- Expenses and monthly bills ----

  Future<List<Expense>> expenses() async =>
      (await _db.query('expenses', orderBy: 'date DESC, id DESC')).map(Expense.fromMap).toList();

  Future<int> saveExpense(Expense e) async {
    if (e.id == null) return _db.insert('expenses', e.toMap());
    await _db.update('expenses', e.toMap(), where: 'id = ?', whereArgs: [e.id]);
    return e.id!;
  }

  Future<void> deleteExpense(int id) => _db.delete('expenses', where: 'id = ?', whereArgs: [id]);

  Future<List<RecurringBill>> bills() async =>
      (await _db.query('bills', orderBy: 'id')).map(RecurringBill.fromMap).toList();

  Future<int> saveBill(RecurringBill b) async {
    if (b.id == null) return _db.insert('bills', b.toMap());
    await _db.update('bills', b.toMap(), where: 'id = ?', whereArgs: [b.id]);
    return b.id!;
  }

  Future<void> deleteBill(int id) => _db.delete('bills', where: 'id = ?', whereArgs: [id]);

  // ---- Grocery lists ----

  Future<List<GroceryList>> groceryLists() async =>
      (await _db.query('grocery_lists', orderBy: 'date DESC, id DESC'))
          .map(GroceryList.fromMap)
          .toList();

  Future<int> saveGroceryList(GroceryList g) async {
    if (g.id == null) return _db.insert('grocery_lists', g.toMap());
    await _db.update('grocery_lists', g.toMap(), where: 'id = ?', whereArgs: [g.id]);
    return g.id!;
  }

  Future<void> deleteGroceryList(int id) =>
      _db.delete('grocery_lists', where: 'id = ?', whereArgs: [id]);

  // ---- Vendors ----

  /// Helpers with their price history attached.
  Future<List<Vendor>> vendors() async {
    final rows = await _db.query('vendors', orderBy: 'id');
    final rates = await allRates();
    return [
      for (final r in rows)
        () {
          final v = Vendor.fromMap(r);
          return v.copyWith(
              rateChanges: rates.where((c) => c.vendorId == v.id).toList());
        }(),
    ];
  }

  // ---- Price history ----

  Future<List<RateChange>> allRates() async =>
      (await _db.query('rates', orderBy: 'from_date, id'))
          .map(RateChange.fromMap)
          .toList();

  /// New price from [from] (replaces a change on the same day).
  Future<void> setRateFrom(int vendorId, String from, double value) =>
      _db.insert('rates', {'vendor_id': vendorId, 'from_date': from, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteRate(int id) =>
      _db.delete('rates', where: 'id = ?', whereArgs: [id]);

  /// Sets the starting price and drops every later change: used when a
  /// price is changed "from the start".
  Future<void> resetRates(int vendorId) =>
      _db.delete('rates', where: 'vendor_id = ?', whereArgs: [vendorId]);

  Future<int> insertVendor(Vendor v) {
    final map = v.toMap()..remove('id');
    return _db.insert('vendors', map);
  }

  Future<void> updateVendor(Vendor v) =>
      _db.update('vendors', v.toMap(), where: 'id = ?', whereArgs: [v.id]);

  /// Deletes a helper and returns every row that was removed, so "Undo"
  /// can put them back exactly (same ids).
  Future<Map<String, List<Map<String, Object?>>>> deleteVendorWithUndo(int id) async {
    final snap = <String, List<Map<String, Object?>>>{};
    await _db.transaction((txn) async {
      for (final t in ['entries', 'payments', 'rates']) {
        snap[t] = await txn.query(t, where: 'vendor_id = ?', whereArgs: [id]);
        await txn.delete(t, where: 'vendor_id = ?', whereArgs: [id]);
      }
      snap['vendors'] = await txn.query('vendors', where: 'id = ?', whereArgs: [id]);
      await txn.delete('vendors', where: 'id = ?', whereArgs: [id]);
    });
    return snap;
  }

  /// Puts back what [deleteVendorWithUndo] removed.
  Future<void> undoDeleteVendor(Map<String, List<Map<String, Object?>>> snap) async {
    await _db.transaction((txn) async {
      for (final t in ['vendors', 'entries', 'payments', 'rates']) {
        for (final row in snap[t] ?? const []) {
          await txn.insert(t, row);
        }
      }
    });
  }

  Future<void> deleteVendor(int id) async {
    await _db.transaction((txn) async {
      await txn.delete('entries', where: 'vendor_id = ?', whereArgs: [id]);
      await txn.delete('payments', where: 'vendor_id = ?', whereArgs: [id]);
      await txn.delete('rates', where: 'vendor_id = ?', whereArgs: [id]);
      await txn.delete('vendors', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---- Day entries ----

  /// All entries whose date starts with [monthKey] (yyyy-MM).
  Future<List<DayEntry>> entriesForMonth(String monthKey) async {
    final rows = await _db.query('entries',
        where: 'date LIKE ?', whereArgs: ['$monthKey-%']);
    return rows.map(DayEntry.fromMap).toList();
  }

  Future<List<DayEntry>> entriesForVendor(int vendorId) async {
    final rows = await _db
        .query('entries', where: 'vendor_id = ?', whereArgs: [vendorId]);
    return rows.map(DayEntry.fromMap).toList();
  }

  /// Saves the single status for a day (replaces any earlier one).
  /// Not used for dhobi, which can have several entries per day.
  Future<void> setDay(DayEntry e) async {
    await _db.transaction((txn) async {
      await txn.delete('entries',
          where: 'vendor_id = ? AND date = ?', whereArgs: [e.vendorId, e.date]);
      await txn.insert('entries', e.toMap()..remove('id'));
    });
  }

  /// Saves many day entries in ONE transaction, replacing whatever each
  /// (helper, date) slot held. Returns what was there before, for Undo.
  /// If anything fails, nothing is saved.
  Future<BulkUndo> setDays(List<DayEntry> entries) async {
    final slots = <({int vendorId, String date})>[];
    final previous = <DayEntry>[];
    await _db.transaction((txn) async {
      final seen = <String>{};
      for (final e in entries) {
        if (!seen.add('${e.vendorId}|${e.date}')) continue;
        const where = 'vendor_id = ? AND date = ?';
        final args = [e.vendorId, e.date];
        final old = await txn.query('entries', where: where, whereArgs: args);
        previous.addAll(old.map(DayEntry.fromMap));
        await txn.delete('entries', where: where, whereArgs: args);
        await txn.insert('entries', e.toMap()..remove('id'));
        slots.add((vendorId: e.vendorId, date: e.date));
      }
    });
    return BulkUndo(slots, previous);
  }

  /// Puts back exactly what [setDays] replaced: clears every slot it touched
  /// and re-inserts the old rows with their original ids. One transaction.
  Future<void> undoDays(BulkUndo undo) async {
    await _db.transaction((txn) async {
      for (final s in undo.slots) {
        await txn.delete('entries',
            where: 'vendor_id = ? AND date = ?', whereArgs: [s.vendorId, s.date]);
      }
      for (final e in undo.previous) {
        await txn.insert('entries', e.toMap());
      }
    });
  }

  /// Removes a day's entry so it goes back to "as usual".
  Future<void> clearDay(int vendorId, String date) => _db.delete('entries',
      where: 'vendor_id = ? AND date = ?', whereArgs: [vendorId, date]);

  /// Adds an entry without replacing others (dhobi given/returned).
  Future<int> addEntry(DayEntry e) =>
      _db.insert('entries', e.toMap()..remove('id'));

  Future<void> deleteEntryById(int id) =>
      _db.delete('entries', where: 'id = ?', whereArgs: [id]);

  // ---- Payments ----

  Future<List<Payment>> paymentsForMonth(String monthKey) async {
    final rows = await _db
        .query('payments', where: 'month = ?', whereArgs: [monthKey]);
    return rows.map(Payment.fromMap).toList();
  }

  Future<int> paymentCount(int vendorId) async {
    final rows = await _db.rawQuery(
        'SELECT COUNT(*) AS n FROM payments WHERE vendor_id = ?', [vendorId]);
    return rows.first['n'] as int;
  }

  /// Saves a payment and returns its id.
  Future<int> addPayment(Payment pmt) =>
      _db.insert('payments', pmt.toMap()..remove('id'));

  Future<void> deletePayment(int id) =>
      _db.delete('payments', where: 'id = ?', whereArgs: [id]);

  // ---- Backup ----

  Future<List<DayEntry>> allEntries() async =>
      (await _db.query('entries', orderBy: 'id')).map(DayEntry.fromMap).toList();

  Future<List<Payment>> allPayments() async =>
      (await _db.query('payments', orderBy: 'id')).map(Payment.fromMap).toList();

  /// Replaces every helper, entry and payment in ONE transaction. Ids are
  /// kept so entries and payments still point at their helpers. If any
  /// insert fails the transaction rolls back and the old data stays.
  Future<void> replaceAll({
    required List<Vendor> vendors,
    required List<DayEntry> entries,
    required List<Payment> payments,
    List<RateChange> rates = const [],
    List<GroceryList>? groceries,
    List<Expense>? expenses,
    List<RecurringBill>? bills,
  }) async {
    await _db.transaction((txn) async {
      if (expenses != null) {
        await txn.delete('expenses');
        for (final e in expenses) {
          await txn.insert('expenses', e.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      if (bills != null) {
        await txn.delete('bills');
        for (final b in bills) {
          await txn.insert('bills', b.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      if (groceries != null) {
        await txn.delete('grocery_lists');
        for (final g in groceries) {
          await txn.insert('grocery_lists', g.toMap(),
              conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      await txn.delete('entries');
      await txn.delete('payments');
      await txn.delete('rates');
      await txn.delete('vendors');
      for (final v in vendors) {
        await txn.insert('vendors', v.toMap(),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
      for (final e in entries) {
        await txn.insert('entries', e.toMap(),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
      for (final pmt in payments) {
        await txn.insert('payments', pmt.toMap(),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
      for (final r in rates) {
        await txn.insert('rates', r.toMap(),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
    });
  }

  Future<void> close() => _db.close();
}
