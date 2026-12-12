import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'bulk.dart';
import 'contacts.dart';
import 'vault.dart';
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
      version: 25,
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
        // 14: money is kept as whole paise (₹48.50 → 4850), so sums never
        // drift by a fraction of a paisa. Converts what is already there.
        if (oldVersion < 14) {
          // Part payments: the bill's real total while it is being paid in
          // parts (bills made by _createExpenses above already have it).
          final cols = await db.rawQuery('PRAGMA table_info(bills)');
          if (!cols.any((c) => c['name'] == 'part_total')) {
            await db.execute('ALTER TABLE bills ADD COLUMN part_total REAL NOT NULL DEFAULT 0');
          }
          await _toPaise(db);
          await _createTrash(db);
        }
        if (oldVersion < 15) await _createContacts(db);
        if (oldVersion < 16) {
          await _createVault(db);
          final cols = await db.rawQuery('PRAGMA table_info(expenses)');
          if (!cols.any((c) => c['name'] == 'repeat_id')) {
            await db.execute('ALTER TABLE expenses ADD COLUMN repeat_id INTEGER');
          }
        }
        if (oldVersion < 17) await _createTodos(db);
        if (oldVersion < 18) {
          final cols = await db.rawQuery('PRAGMA table_info(bills)');
          if (!cols.any((c) => c['name'] == 'paid_due')) {
            await db.execute("ALTER TABLE bills ADD COLUMN paid_due TEXT NOT NULL DEFAULT ''");
          }
        }
        // 19: a helper's earlier usual quantity / leaves / days, so changing
        // them doesn't change bills already settled.
        if (oldVersion < 19) {
          final cols = await db.rawQuery('PRAGMA table_info(vendors)');
          if (!cols.any((c) => c['name'] == 'old_terms')) {
            await db.execute("ALTER TABLE vendors ADD COLUMN old_terms TEXT NOT NULL DEFAULT ''");
          }
        }
        // 20: bills that write themselves (rent, EMI), replacing "same every
        // month" expenses (moved over by the app on load).
        if (oldVersion < 20) {
          final cols = await db.rawQuery('PRAGMA table_info(bills)');
          if (!cols.any((c) => c['name'] == 'auto_pay')) {
            await db.execute('ALTER TABLE bills ADD COLUMN auto_pay INTEGER NOT NULL DEFAULT 0');
            await db.execute("ALTER TABLE bills ADD COLUMN method TEXT NOT NULL DEFAULT 'cash'");
          }
          for (final (name, type) in [
            ('ref', "TEXT NOT NULL DEFAULT ''"),
            ('bank', "TEXT NOT NULL DEFAULT ''"),
            ('stmt_day', 'INTEGER NOT NULL DEFAULT 0'),
            ('stmt_total', 'REAL NOT NULL DEFAULT 0'),
            ('min_due', 'REAL NOT NULL DEFAULT 0'),
            ('stmt_date', "TEXT NOT NULL DEFAULT ''"),
            ('counts', 'INTEGER NOT NULL DEFAULT 1'),
            ('loan_kind', "TEXT NOT NULL DEFAULT ''"),
            ('emi_total', 'INTEGER NOT NULL DEFAULT 0'),
            ('emi_before', 'INTEGER NOT NULL DEFAULT 0'),
            ('parent_id', 'INTEGER'),
          ]) {
            if (!cols.any((c) => c['name'] == name)) {
              await db.execute('ALTER TABLE bills ADD COLUMN $name $type');
            }
          }
        }
        if (oldVersion < 22) {
          final cols = await db.rawQuery('PRAGMA table_info(expenses)');
          if (!cols.any((c) => c['name'] == 'bill_due')) {
            await db.execute("ALTER TABLE expenses ADD COLUMN bill_due TEXT NOT NULL DEFAULT ''");
          }
          if (!cols.any((c) => c['name'] == 'bill_total')) {
            await db.execute('ALTER TABLE expenses ADD COLUMN bill_total REAL NOT NULL DEFAULT 0');
          }
        }
        if (oldVersion < 21) {
          final todoCols = await db.rawQuery('PRAGMA table_info(todos)');
          if (!todoCols.any((c) => c['name'] == 'anchor_day')) {
            await db.execute('ALTER TABLE todos ADD COLUMN anchor_day INTEGER NOT NULL DEFAULT 0');
            await db.execute('ALTER TABLE todos ADD COLUMN card_id INTEGER');
          }
          final cols = await db.rawQuery('PRAGMA table_info(bills)');
          if (!cols.any((c) => c['name'] == 'loan_closed')) {
            await db.execute('ALTER TABLE bills ADD COLUMN loan_closed INTEGER NOT NULL DEFAULT 0');
          }
        }
        if (oldVersion < 23) {
          final cols = await db.rawQuery('PRAGMA table_info(appliances)');
          if (!cols.any((c) => c['name'] == 'part_warranties')) {
            await db.execute(
                "ALTER TABLE appliances ADD COLUMN part_warranties TEXT NOT NULL DEFAULT ''");
          }
        }
        if (oldVersion < 24) {
          final cols = await db.rawQuery('PRAGMA table_info(entries)');
          if (!cols.any((c) => c['name'] == 'item_prices')) {
            await db.execute("ALTER TABLE entries ADD COLUMN item_prices TEXT NOT NULL DEFAULT ''");
          }
        }
        // 25: staff day salary ÷ 30 or ÷ the days in the bill.
        if (oldVersion < 25) {
          final cols = await db.rawQuery('PRAGMA table_info(vendors)');
          if (!cols.any((c) => c['name'] == 'day_base')) {
            await db.execute('ALTER TABLE vendors ADD COLUMN day_base INTEGER NOT NULL DEFAULT 0');
          }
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
            start_date TEXT NOT NULL,
            old_terms TEXT NOT NULL DEFAULT '',
            day_base INTEGER NOT NULL DEFAULT 0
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
            items TEXT NOT NULL DEFAULT '',
            item_prices TEXT NOT NULL DEFAULT ''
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
        await _createTrash(db);
        await _createContacts(db);
        await _createVault(db);
        await _createTodos(db);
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

  static Future<void> _createTodos(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS todos(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        date TEXT NOT NULL DEFAULT '',
        minutes INTEGER NOT NULL DEFAULT -1,
        repeat TEXT NOT NULL DEFAULT 'none',
        anchor_day INTEGER NOT NULL DEFAULT 0,
        card_id INTEGER,
        done_at TEXT NOT NULL DEFAULT ''
      )''');
  }

  Future<List<Todo>> todos() async =>
      (await _db.query('todos', orderBy: "date = '', date, minutes, id")).map(Todo.fromMap).toList();

  Future<int> saveTodo(Todo t) async {
    if (t.id == null) return _db.insert('todos', t.toMap());
    await _db.update('todos', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
    return t.id!;
  }

  /// My home: appliances and their service log, documents, repeating
  /// expenses.
  static Future<void> _createVault(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS appliances(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'other',
        brand TEXT NOT NULL DEFAULT '',
        bought TEXT NOT NULL DEFAULT '',
        price REAL NOT NULL DEFAULT 0,
        shop TEXT NOT NULL DEFAULT '',
        warranty_until TEXT NOT NULL DEFAULT '',
        service_months INTEGER NOT NULL DEFAULT 0,
        last_service TEXT NOT NULL DEFAULT '',
        photo TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        part_warranties TEXT NOT NULL DEFAULT '',
        since TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS appliance_logs(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        appliance_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        what TEXT NOT NULL DEFAULT '',
        cost REAL NOT NULL DEFAULT 0,
        by TEXT NOT NULL DEFAULT '',
        expense_id INTEGER
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS documents(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'other',
        photo TEXT NOT NULL DEFAULT '',
        renew_date TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS repeats(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        note TEXT NOT NULL DEFAULT '',
        method TEXT NOT NULL DEFAULT 'cash',
        last_month TEXT NOT NULL DEFAULT ''
      )''');
  }

  // ---- My home ----

  Future<List<Appliance>> appliances() async =>
      (await _db.query('appliances', orderBy: 'name COLLATE NOCASE'))
          .map((r) => Appliance.fromMap(_in('appliances', r)))
          .toList();

  Future<int> saveAppliance(Appliance a) async {
    if (a.id == null) return _db.insert('appliances', _out('appliances', a.toMap()));
    await _db.update('appliances', _out('appliances', a.toMap()), where: 'id = ?', whereArgs: [a.id]);
    return a.id!;
  }

  Future<List<ApplianceLog>> applianceLogs() async =>
      (await _db.query('appliance_logs', orderBy: 'date DESC, id DESC'))
          .map((r) => ApplianceLog.fromMap(_in('appliance_logs', r)))
          .toList();

  Future<int> saveApplianceLog(ApplianceLog g) async {
    if (g.id == null) return _db.insert('appliance_logs', _out('appliance_logs', g.toMap()));
    await _db.update('appliance_logs', _out('appliance_logs', g.toMap()),
        where: 'id = ?', whereArgs: [g.id]);
    return g.id!;
  }

  Future<void> deleteApplianceLog(int id) =>
      _db.delete('appliance_logs', where: 'id = ?', whereArgs: [id]);

  Future<List<HomeDoc>> documents() async =>
      (await _db.query('documents', orderBy: 'title COLLATE NOCASE')).map(HomeDoc.fromMap).toList();

  Future<int> saveDocument(HomeDoc d) async {
    if (d.id == null) return _db.insert('documents', d.toMap());
    await _db.update('documents', d.toMap(), where: 'id = ?', whereArgs: [d.id]);
    return d.id!;
  }

  Future<List<RepeatExpense>> repeats() async =>
      (await _db.query('repeats', orderBy: 'id'))
          .map((r) => RepeatExpense.fromMap(_in('repeats', r)))
          .toList();

  Future<int> saveRepeat(RepeatExpense r) async {
    if (r.id == null) return _db.insert('repeats', _out('repeats', r.toMap()));
    await _db.update('repeats', _out('repeats', r.toMap()), where: 'id = ?', whereArgs: [r.id]);
    return r.id!;
  }

  Future<void> deleteRepeat(int id) => _db.delete('repeats', where: 'id = ?', whereArgs: [id]);

  /// Photo files named in bin items deleted before [before] (or all), so
  /// they can be removed with them.
  /// Dhobi entries in the bin (the clothes-given ones may have a photo,
  /// named after the entry), deleted before [before] if given.
  Future<List<int>> trashDhobiEntryIds([DateTime? before]) async {
    final rows = before == null
        ? await _db.query('trash')
        : await _db.query('trash',
            where: 'deleted_at < ?', whereArgs: [before.toIso8601String()]);
    final out = <int>[];
    for (final r in rows) {
      final snap = jsonDecode(r['rows'] as String) as Map<String, dynamic>;
      for (final row in (snap['entries'] as List?) ?? const []) {
        final m = row as Map;
        if (m['status'] == 'given' && m['id'] is int) out.add(m['id'] as int);
      }
    }
    return out;
  }

  Future<List<String>> trashPhotos([DateTime? before]) async {
    final rows = before == null
        ? await _db.query('trash')
        : await _db.query('trash',
            where: 'deleted_at < ?', whereArgs: [before.toIso8601String()]);
    final out = <String>[];
    for (final r in rows) {
      final snap = jsonDecode(r['rows'] as String) as Map<String, dynamic>;
      for (final t in ['appliances', 'documents']) {
        for (final row in (snap[t] as List?) ?? const []) {
          final p = (row as Map)['photo'];
          if (p is String && p.isNotEmpty) out.add(p);
        }
      }
    }
    return out;
  }

  static Future<void> _createContacts(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS contacts(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL,
        grp TEXT NOT NULL DEFAULT 'other'
      )''');
  }

  // ---- Contacts ----

  Future<List<HomeContact>> contacts() async =>
      (await _db.query('contacts', orderBy: 'name COLLATE NOCASE')).map(HomeContact.fromMap).toList();

  Future<int> saveContact(HomeContact c) async {
    if (c.id == null) return _db.insert('contacts', c.toMap());
    await _db.update('contacts', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  /// Deleted things, kept 30 days: the exact rows, as JSON.
  static Future<void> _createTrash(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS trash(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        label TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        rows TEXT NOT NULL
      )''');
  }

  static Future<void> _createExpenses(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE expenses(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        method TEXT NOT NULL DEFAULT 'cash',
        bill_due TEXT NOT NULL DEFAULT '',
        bill_total REAL NOT NULL DEFAULT 0,
        bill_id INTEGER,
        repeat_id INTEGER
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
        since TEXT NOT NULL,
        part_total REAL NOT NULL DEFAULT 0,
        paid_due TEXT NOT NULL DEFAULT '',
        auto_pay INTEGER NOT NULL DEFAULT 0,
        method TEXT NOT NULL DEFAULT 'cash',
        ref TEXT NOT NULL DEFAULT '',
        bank TEXT NOT NULL DEFAULT '',
        stmt_day INTEGER NOT NULL DEFAULT 0,
        stmt_total REAL NOT NULL DEFAULT 0,
        min_due REAL NOT NULL DEFAULT 0,
        stmt_date TEXT NOT NULL DEFAULT '',
        counts INTEGER NOT NULL DEFAULT 1,
        loan_kind TEXT NOT NULL DEFAULT '',
        loan_closed INTEGER NOT NULL DEFAULT 0,
        emi_total INTEGER NOT NULL DEFAULT 0,
        emi_before INTEGER NOT NULL DEFAULT 0,
        parent_id INTEGER
      )''');
  }

  // ---- Expenses and monthly bills ----

  Future<List<Expense>> expenses() async =>
      (await _db.query('expenses', orderBy: 'date DESC, id DESC')).map((r) => Expense.fromMap(_in('expenses', r))).toList();

  Future<int> saveExpense(Expense e) async {
    if (e.id == null) return _db.insert('expenses', _out('expenses', e.toMap()));
    await _db.update('expenses', _out('expenses', e.toMap()), where: 'id = ?', whereArgs: [e.id]);
    return e.id!;
  }

  Future<void> deleteExpense(int id) => _db.delete('expenses', where: 'id = ?', whereArgs: [id]);

  Future<List<RecurringBill>> bills() async =>
      (await _db.query('bills', orderBy: 'id')).map((r) => RecurringBill.fromMap(_in('bills', r))).toList();

  Future<int> saveBill(RecurringBill b) async {
    if (b.id == null) return _db.insert('bills', _out('bills', b.toMap()));
    await _db.update('bills', _out('bills', b.toMap()), where: 'id = ?', whereArgs: [b.id]);
    return b.id!;
  }

  Future<int> recordBillPayment(RecurringBill b, Expense e) => _db.transaction((txn) async {
    final id = e.id ?? await txn.insert('expenses', _out('expenses', e.toMap()));
    if (e.id != null) await txn.update('expenses', _out('expenses', e.toMap()),
        where: 'id = ?', whereArgs: [id]);
    await txn.update('bills', _out('bills', b.toMap()), where: 'id = ?', whereArgs: [b.id]);
    return id;
  });

  Future<void> savePrepayment(RecurringBill b, Expense e) => _db.transaction((txn) async {
    await txn.update('bills', _out('bills', b.toMap()), where: 'id = ?', whereArgs: [b.id]);
    await txn.insert('expenses', _out('expenses', e.toMap()));
  });

  Future<void> deleteBill(int id) => _db.delete('bills', where: 'id = ?', whereArgs: [id]);

  // ---- Grocery lists ----

  Future<List<GroceryList>> groceryLists() async =>
      (await _db.query('grocery_lists', orderBy: 'date DESC, id DESC'))
          .map((r) => GroceryList.fromMap(_in('grocery_lists', r)))
          .toList();

  Future<int> saveGroceryList(GroceryList g) async {
    if (g.id == null) return _db.insert('grocery_lists', _out('grocery_lists', g.toMap()));
    await _db.update('grocery_lists', _out('grocery_lists', g.toMap()), where: 'id = ?', whereArgs: [g.id]);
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
          final v = Vendor.fromMap(_in('vendors', r));
          return v.copyWith(
              rateChanges: rates.where((c) => c.vendorId == v.id).toList());
        }(),
    ];
  }

  // ---- Price history ----

  Future<List<RateChange>> allRates() async =>
      (await _db.query('rates', orderBy: 'from_date, id'))
          .map((r) => RateChange.fromMap(_in('rates', r)))
          .toList();

  /// New price from [from] (replaces a change on the same day).
  Future<void> setRateFrom(int vendorId, String from, double value) =>
      _db.insert('rates', {'vendor_id': vendorId, 'from_date': from, 'value': _p(value)},
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteRate(int id) =>
      _db.delete('rates', where: 'id = ?', whereArgs: [id]);

  /// Sets the starting price and drops every later change: used when a
  /// price is changed "from the start".
  Future<void> resetRates(int vendorId) =>
      _db.delete('rates', where: 'vendor_id = ?', whereArgs: [vendorId]);

  Future<int> insertVendor(Vendor v) {
    final map = _out('vendors', v.toMap()..remove('id'));
    return _db.insert('vendors', map);
  }

  Future<void> updateVendor(Vendor v) =>
      _db.update('vendors', _out('vendors', v.toMap()), where: 'id = ?', whereArgs: [v.id]);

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
  Future<BulkUndo> setDays(List<DayEntry> entries, {String? earlierStart}) async {
    final slots = <({int vendorId, String date})>[];
    final starts = <int,String>{};
    final previous = <DayEntry>[];
    await _db.transaction((txn) async {
      if (earlierStart != null && entries.isNotEmpty) {
        final id = entries.first.vendorId;
        final row = (await txn.query('vendors', columns: ['start_date'], where: 'id = ?', whereArgs: [id])).single;
        final old = row['start_date'] as String;
        if (earlierStart.compareTo(old) < 0) {
          starts[id] = old;
          await txn.update('vendors', {'start_date': earlierStart}, where: 'id = ?', whereArgs: [id]);
        }
      }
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
    return BulkUndo(slots, previous, starts);
  }

  /// Puts back exactly what [setDays] replaced: clears every slot it touched
  /// and re-inserts the old rows with their original ids. One transaction.
  Future<void> undoDays(BulkUndo undo) async {
    await _db.transaction((txn) async {
      for (final start in undo.starts.entries) {
        await txn.update('vendors', {'start_date': start.value}, where: 'id = ?', whereArgs: [start.key]);
      }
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
    return rows.map((r) => Payment.fromMap(_in('payments', r))).toList();
  }

  Future<int> paymentCount(int vendorId) async {
    final rows = await _db.rawQuery(
        'SELECT COUNT(*) AS n FROM payments WHERE vendor_id = ?', [vendorId]);
    return rows.first['n'] as int;
  }

  /// Saves a payment and returns its id.
  Future<int> addPayment(Payment pmt) =>
      _db.insert('payments', _out('payments', pmt.toMap())..remove('id'));

  Future<void> deletePayment(int id) =>
      _db.delete('payments', where: 'id = ?', whereArgs: [id]);

  /// Rewrites a saved payment (amount, date, how it was paid).
  Future<void> updatePayment(Payment pmt) => _db.update(
      'payments', _out('payments', pmt.toMap())..remove('id'),
      where: 'id = ?', whereArgs: [pmt.id]);

  // ---- Backup ----

  Future<List<DayEntry>> allEntries() async =>
      (await _db.query('entries', orderBy: 'id')).map(DayEntry.fromMap).toList();

  Future<List<Payment>> allPayments() async =>
      (await _db.query('payments', orderBy: 'id')).map((r) => Payment.fromMap(_in('payments', r))).toList();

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
    List<HomeContact>? contacts,
    List<Appliance>? appliances,
    List<ApplianceLog>? applianceLogs,
    List<HomeDoc>? documents,
    List<RepeatExpense>? repeats,
    List<Todo>? todos,
  }) async {
    await _db.transaction((txn) async {
      // The bin refers to the old data: start it afresh.
      await txn.delete('trash');
      Future<void> put(String t, List<Map<String, Object?>>? rows) async {
        if (rows == null) return;
        await txn.delete(t);
        for (final r in rows) {
          await txn.insert(t, _out(t, r), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }

      await put('appliances', appliances?.map((x) => x.toMap()).toList());
      await put('appliance_logs', applianceLogs?.map((x) => x.toMap()).toList());
      await put('documents', documents?.map((x) => x.toMap()).toList());
      await put('repeats', repeats?.map((x) => x.toMap()).toList());
      await put('todos', todos?.map((x) => x.toMap()).toList());
      if (contacts != null) {
        await txn.delete('contacts');
        for (final c in contacts) {
          await txn.insert('contacts', c.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      if (expenses != null) {
        await txn.delete('expenses');
        for (final e in expenses) {
          await txn.insert('expenses', _out('expenses', e.toMap()), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      if (bills != null) {
        await txn.delete('bills');
        for (final b in bills) {
          await txn.insert('bills', _out('bills', b.toMap()), conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      if (groceries != null) {
        await txn.delete('grocery_lists');
        for (final g in groceries) {
          await txn.insert('grocery_lists', _out('grocery_lists', g.toMap()),
              conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
      await txn.delete('entries');
      await txn.delete('payments');
      await txn.delete('rates');
      await txn.delete('vendors');
      for (final v in vendors) {
        await txn.insert('vendors', _out('vendors', v.toMap()),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
      for (final e in entries) {
        await txn.insert('entries', e.toMap(),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
      for (final pmt in payments) {
        await txn.insert('payments', _out('payments', pmt.toMap()),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
      for (final r in rates) {
        await txn.insert('rates', _out('rates', r.toMap()),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
    });
  }

  Future<void> close() => _db.close();

  // ---- Money in paise ----

  /// Money columns, stored as whole paise. The app works in rupees: the
  /// conversion happens only here, going in and coming out.
  static const _money = {
    'vendors': ['rate', 'salary'],
    'payments': ['amount'],
    'rates': ['value'],
    'grocery_lists': ['total'],
    'expenses': ['amount'],
    'bills': ['amount', 'part_total', 'stmt_total', 'min_due'],
    'appliances': ['price'],
    'appliance_logs': ['cost'],
    'repeats': ['amount'],
  };

  static num _p(Object? v) => v is num ? (v * 100).round() : 0;
  static double _r(Object? v) => v is num ? v / 100 : 0;

  /// JSON text holding money: a helper's per-item prices, a grocery list's
  /// item prices. [f] converts each amount.
  static String _jsonMoney(String table, Object? text, num Function(num) f) {
    if (text is! String || text.isEmpty) return text is String ? text : '';
    final data = jsonDecode(text);
    if (table == 'vendors' && data is Map) {
      return jsonEncode({for (final e in data.entries) e.key: f(e.value as num)});
    }
    if (table == 'grocery_lists' && data is List) {
      return jsonEncode([
        for (final l in data)
          if (l is Map && l['price'] is num) {...l, 'price': f(l['price'] as num)} else l
      ]);
    }
    return text;
  }

  static String? _jsonKey(String table) => switch (table) {
        'vendors' => 'item_rates',
        'grocery_lists' => 'items',
        _ => null,
      };

  /// A row about to be written: rupees → paise.
  static Map<String, Object?> _out(String table, Map<String, Object?> m) {
    final out = Map<String, Object?>.of(m);
    for (final k in _money[table] ?? const <String>[]) {
      if (out.containsKey(k)) out[k] = _p(out[k]);
    }
    final j = _jsonKey(table);
    if (j != null && out.containsKey(j)) {
      out[j] = _jsonMoney(table, out[j], (x) => (x * 100).round());
    }
    return out;
  }

  /// A row just read: paise → rupees.
  static Map<String, Object?> _in(String table, Map<String, Object?> m) {
    final out = Map<String, Object?>.of(m);
    for (final k in _money[table] ?? const <String>[]) {
      if (out.containsKey(k)) out[k] = _r(out[k]);
    }
    final j = _jsonKey(table);
    if (j != null && out.containsKey(j)) {
      out[j] = _jsonMoney(table, out[j], (x) => x / 100);
    }
    return out;
  }

  /// One-time upgrade of an existing database from rupees to paise.
  static Future<void> _toPaise(DatabaseExecutor db) async {
    // Only tables that exist at this point of the upgrade (newer ones are
    // made later, already in paise).
    final have = {
      for (final r in await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
        r['name'] as String
    };
    for (final e in _money.entries) {
      if (!have.contains(e.key)) continue;
      // Columns added in later versions aren't there yet (made in paise).
      final cols = {
        for (final c in await db.rawQuery('PRAGMA table_info(${e.key})')) c['name'] as String
      };
      for (final col in e.value.where(cols.contains)) {
        await db.execute('UPDATE ${e.key} SET $col = ROUND($col * 100)');
      }
    }
    for (final t in ['vendors', 'grocery_lists']) {
      final j = _jsonKey(t)!;
      for (final row in await db.query(t, columns: ['id', j])) {
        final now = _jsonMoney(t, row[j], (x) => (x * 100).round());
        if (now != row[j]) {
          await db.update(t, {j: now}, where: 'id = ?', whereArgs: [row['id']]);
        }
      }
    }
  }

  // ---- Recycle bin ----

  /// Restore order: helpers before their days and payments.
  static const _trashOrder = [
    'vendors', 'entries', 'payments', 'rates', 'bills', 'expenses', 'grocery_lists', 'contacts',
    'appliances', 'appliance_logs', 'documents', 'repeats', 'todos'
  ];

  /// Moves the rows matched by [parts] (table, where, args) into the bin as
  /// one item. Returns the bin item's id.
  Future<int> trashRows(String kind, String label,
      List<(String, String, List<Object?>)> parts, {DateTime? at, RecurringBill? updatedBill, Expense? expenseSnapshot}) async {
    late int id;
    await _db.transaction((txn) async {
      if (expenseSnapshot != null) {
        await txn.update('expenses', _out('expenses', expenseSnapshot.toMap()),
            where: 'id = ?', whereArgs: [expenseSnapshot.id]);
      }
      final snap = <String, List<Map<String, Object?>>>{};
      for (final (t, where, args) in parts) {
        snap[t] = [...?snap[t], ...await txn.query(t, where: where, whereArgs: args)];
        await txn.delete(t, where: where, whereArgs: args);
      }
      if (updatedBill != null) {
        await txn.update('bills', _out('bills', updatedBill.toMap()),
            where: 'id = ?', whereArgs: [updatedBill.id]);
      }
      id = await txn.insert('trash', {
        'kind': kind,
        'label': label,
        'deleted_at': (at ?? DateTime.now()).toIso8601String(),
        'rows': jsonEncode(snap),
      });
    });
    return id;
  }

  /// Puts a bin item back exactly as it was (same ids).
  Future<void> restoreTrash(int id) async {
    await _db.transaction((txn) async {
      final rows = await txn.query('trash', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return;
      final snap = jsonDecode(rows.first['rows'] as String) as Map<String, dynamic>;
      for (final t in _trashOrder) {
        for (final r in (snap[t] as List?) ?? const []) {
          await txn.insert(t, Map<String, Object?>.from(r as Map),
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      await txn.delete('trash', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// The bin, newest first: (id, kind, label, deleted at).
  Future<List<({int id, String kind, String label, DateTime at})>> trashItems() async => [
        for (final r in await _db.query('trash', orderBy: 'deleted_at DESC, id DESC'))
          (
            id: r['id'] as int,
            kind: r['kind'] as String,
            label: r['label'] as String,
            at: DateTime.parse(r['deleted_at'] as String),
          ),
      ];

  /// Removes items deleted before [before] (or all, when null).
  Future<int> purgeTrash([DateTime? before]) => before == null
      ? _db.delete('trash')
      : _db.delete('trash', where: 'deleted_at < ?', whereArgs: [before.toIso8601String()]);

  Future<void> deleteTrash(int id) => _db.delete('trash', where: 'id = ?', whereArgs: [id]);
}
