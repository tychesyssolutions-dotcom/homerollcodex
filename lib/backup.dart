// Backup file format: one JSON file holding every helper, day entry and
// payment, plus the app language. Pure Dart, so it is unit tested.
//
// {
//   "app": "ghar_hisab",
//   "version": 1,
//   "exportedAt": "2026-11-26T13:05:00.000",
//   "settings": {"lang": "te"},
//   "vendors": [...], "entries": [...], "payments": [...]   // DB rows
// }
//
// The whole file is validated before anything is written to the database.

import 'dart:convert';

import 'db.dart';
import 'contacts.dart';
import 'vault.dart';
import 'expenses.dart';
import 'numbers.dart' show maxAmount;
import 'grocery.dart';
import 'models.dart';
import 'strings.dart' show supportedLangs;

const backupApp = 'ghar_hisab';
/// 2 adds the price history (`rates`), 3 the grocery lists. Older files
/// still restore (and keep the grocery lists already on the phone).
const backupVersion = 7; // 4 expenses and bills, 5 contacts, 6 My home, 7 to-dos

class BackupException implements Exception {
  BackupException(this.reason);
  final String reason;
  @override
  String toString() => 'BackupException: $reason';
}

class BackupData {
  BackupData({
    required this.version,
    required this.exportedAt,
    required this.lang,
    required this.vendors,
    required this.entries,
    required this.payments,
    this.rates = const [],
    this.groceries,
    this.prefs = const {},
    this.expenses,
    this.bills,
    this.contacts,
    this.appliances,
    this.applianceLogs,
    this.documents,
    this.repeats,
    this.todos,
  });
  final int version;
  final DateTime exportedAt;
  final String lang;
  final List<Vendor> vendors;
  final List<DayEntry> entries;
  final List<Payment> payments;
  final List<RateChange> rates;
  /// Null for files from before groceries existed.
  final List<GroceryList>? groceries;
  /// Other settings (name, Simple/Full, voice, shop number...). Only known
  /// keys with the right type are kept.
  final Map<String, Object> prefs;
  /// Null for files from before expenses existed (the phone's are kept).
  final List<Expense>? expenses;
  final List<RecurringBill>? bills;

  /// Null for files from before contacts existed (the phone's are kept).
  final List<HomeContact>? contacts;

  /// My home (null for files before version 6). Photos are not in backups.
  final List<Appliance>? appliances;
  final List<ApplianceLog>? applianceLogs;
  final List<HomeDoc>? documents;
  final List<RepeatExpense>? repeats;
  final List<Todo>? todos;
}

/// Settings carried in the backup, with their types.
const backupPrefKeys = <String, Type>{
  'userName': String,
  'homeName': String,
  'simpleMode': bool,
  'voiceOut': bool,
  'voiceIn': bool,
  'largeText': bool,
  'wholeRupees': bool,
  'groceryShopPhone': String,
  'bonusDate': String,
  'themeMode': String,
  'monthlyBudget': double,
  'categoryBudgets': String,
  'billAlerts': bool,
  'payAlerts': bool,
  'homeAlerts': bool,
  'reminderOn': bool,
  'reminderHour': int,
  'reminderMinute': int,
  'alertHour': int,
};

String encodeBackup({
  required List<Vendor> vendors,
  required List<DayEntry> entries,
  required List<Payment> payments,
  List<RateChange> rates = const [],
  List<GroceryList> groceries = const [],
  Map<String, Object> prefs = const {},
  List<Expense> expenses = const [],
  List<RecurringBill> bills = const [],
  List<HomeContact> contacts = const [],
  List<Appliance> appliances = const [],
  List<ApplianceLog> applianceLogs = const [],
  List<HomeDoc> documents = const [],
  List<RepeatExpense> repeats = const [],
  List<Todo> todos = const [],
  required String lang,
  required DateTime exportedAt,
}) {
  return const JsonEncoder.withIndent(' ').convert({
    'app': backupApp,
    'version': backupVersion,
    'exportedAt': exportedAt.toIso8601String(),
    'settings': {'lang': lang, ...prefs},
    'vendors': [for (final v in vendors) v.toMap()],
    'entries': [for (final e in entries) e.toMap()],
    'payments': [for (final p in payments) p.toMap()],
    'rates': [for (final r in rates) r.toMap()],
    'groceries': [for (final g in groceries) g.toMap()],
    'expenses': [for (final e in expenses) e.toMap()],
    'bills': [for (final b in bills) b.toMap()],
    'contacts': [for (final c in contacts) c.toMap()],
    'appliances': [for (final a in appliances) a.toMap()],
    'appliance_logs': [for (final g in applianceLogs) g.toMap()],
    'documents': [for (final d in documents) d.toMap()],
    'repeats': [for (final r in repeats) r.toMap()],
    'todos': [for (final t in todos) t.toMap()],
  });
}

/// Reads everything from [db] into a backup file's text.
Future<String> exportBackup(AppDb db,
    {required String lang, required DateTime now, Map<String, Object> prefs = const {}}) async {
  return encodeBackup(
    vendors: await db.vendors(),
    entries: await db.allEntries(),
    payments: await db.allPayments(),
    rates: await db.allRates(),
    groceries: await db.groceryLists(),
    expenses: await db.expenses(),
    bills: await db.bills(),
    contacts: await db.contacts(),
    appliances: await db.appliances(),
    applianceLogs: await db.applianceLogs(),
    documents: await db.documents(),
    repeats: await db.repeats(),
    todos: await db.todos(),
    prefs: prefs,
    lang: lang,
    exportedAt: now,
  );
}

final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _month = RegExp(r'^\d{4}-\d{2}$');

/// Parses and fully checks a backup. Throws [BackupException] on anything
/// unexpected; never returns partly valid data.
BackupData parseBackup(String text) {
  Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw BackupException('not JSON');
  }
  if (root is! Map<String, dynamic>) throw BackupException('not an object');
  if (root['app'] != backupApp) throw BackupException('not a Homeroll backup');
  final version = root['version'];
  if (version is! int) throw BackupException('missing version');
  if (version < 1 || version > backupVersion) {
    throw BackupException('unsupported version $version');
  }
  final exportedAt = DateTime.tryParse('${root['exportedAt']}');
  if (exportedAt == null) throw BackupException('bad exportedAt');
  final settings = root['settings'];
  final lang = settings is Map ? settings['lang'] : null;
  if (lang is! String || !supportedLangs.contains(lang)) {
    throw BackupException('bad language');
  }

  List<T> rows<T>(String key, T Function(Map<String, Object?>) parse) {
    final list = root as Map<String, dynamic>;
    final raw = list[key];
    if (raw is! List) throw BackupException('missing $key');
    final out = <T>[];
    for (var i = 0; i < raw.length; i++) {
      final r = raw[i];
      if (r is! Map<String, dynamic>) throw BackupException('$key[$i] not an object');
      if (r['id'] is! int) throw BackupException('$key[$i] has no id');
      try {
        out.add(parse(r));
      } catch (e) {
        throw BackupException('$key[$i] is invalid');
      }
    }
    return out;
  }

  final vendors = rows('vendors', Vendor.fromMap);
  final entries = rows('entries', DayEntry.fromMap);
  final payments = rows('payments', Payment.fromMap);
  // Version 1 backups have no price history.
  final rates = version >= 2 ? rows('rates', RateChange.fromMap) : <RateChange>[];
  final groceries = version >= 3 ? rows('groceries', GroceryList.fromMap) : null;
  final expenses = version >= 4 ? rows('expenses', Expense.fromMap) : null;
  final bills = version >= 4 ? rows('bills', RecurringBill.fromMap) : null;
  final contacts = version >= 5 ? rows('contacts', HomeContact.fromMap) : null;
  final appliances = version >= 6 ? rows('appliances', Appliance.fromMap) : null;
  final applianceLogs = version >= 6 ? rows('appliance_logs', ApplianceLog.fromMap) : null;
  final documents = version >= 6 ? rows('documents', HomeDoc.fromMap) : null;
  final repeats = version >= 6 ? rows('repeats', RepeatExpense.fromMap) : null;
  final todos = version >= 7 ? rows('todos', Todo.fromMap) : null;
  if (todos != null) {
    unique0('todos', todos.map((t) => t.id));
    for (final t in todos) {
      if (t.title.trim().isEmpty ||
          (t.date.isNotEmpty && !_date.hasMatch(t.date)) ||
          t.minutes < -1 || t.minutes >= 24 * 60 ||
          !const ['none', 'week', 'month', 'quarter'].contains(t.repeat)) {
        throw BackupException('bad to-do');
      }
    }
  }
  if (appliances != null) {
    unique0('appliances', appliances.map((a) => a.id));
    for (final a in appliances) {
      for (final d in [a.bought, a.warrantyUntil, a.lastService]) {
        if (d.isNotEmpty && !_date.hasMatch(d)) throw BackupException('bad appliance date');
      }
      if (!_date.hasMatch(a.since) || a.serviceMonths < 0 || a.serviceMonths > 120) {
        throw BackupException('bad appliance');
      }
    }
    final ids = {for (final a in appliances) a.id};
    for (final g in applianceLogs ?? const <ApplianceLog>[]) {
      if (!ids.contains(g.applianceId) || !_date.hasMatch(g.date)) {
        throw BackupException('bad service record');
      }
    }
  }
  if (documents != null) unique0('documents', documents.map((d) => d.id));
  if (repeats != null) {
    unique0('repeats', repeats.map((r) => r.id));
    for (final r in repeats) {
      if (r.amount <= 0 ||
          r.amount > maxAmount ||
          (r.lastMonth.isNotEmpty && !_month.hasMatch(r.lastMonth))) {
        throw BackupException('bad repeating expense');
      }
    }
  }
  if (contacts != null) {
    unique0('contacts', contacts.map((c) => c.id));
    for (final c in contacts) {
      if (c.name.trim().isEmpty || dialable(c.phone) == null) {
        throw BackupException('bad contact');
      }
    }
  }
  if (expenses != null) {
    unique0('expenses', expenses.map((e) => e.id));
    for (final e in expenses) {
      if (!_date.hasMatch(e.date)) throw BackupException('bad expense date');
      if (e.amount < 0 || e.amount > maxAmount) throw BackupException('bad expense amount');
    }
  }
  if (bills != null) {
    unique0('bills', bills.map((b) => b.id));
    for (final b in bills) {
      if (!_date.hasMatch(b.since)) throw BackupException('bad bill date');
      if ((b.lastPaid.isNotEmpty && !_date.hasMatch(b.lastPaid)) ||
          (b.paidDue.isNotEmpty && !_date.hasMatch(b.paidDue))) {
        throw BackupException('bad bill paid date');
      }
      final monthly = b.everyDays == 0 && b.dueDay >= 1 && b.dueDay <= 31;
      final everyN = b.dueDay == 0 && b.everyDays >= 1 && b.everyDays <= 366;
      // A card EMI has no day of its own: it is paid with its card's bill.
      final onCard = b.category == 'card_emi' && b.dueDay == 0 && b.everyDays == 0 &&
          b.parentId != null;
      if (!monthly && !everyN && !onCard) throw BackupException('bad bill due day');
      if (b.amount < 0 || b.amount > maxAmount) throw BackupException('bad bill amount');
    }
  }
  if (groceries != null) {
    unique0('groceries', groceries.map((g) => g.id));
    for (final g in groceries) {
      if (!_date.hasMatch(g.date)) throw BackupException('bad grocery date');
    }
  }

  // Ids must be unique, and every entry/payment must belong to a helper.
  void unique(String key, Iterable<int?> ids) {
    final seen = <int>{};
    for (final id in ids) {
      if (!seen.add(id!)) throw BackupException('duplicate id $id in $key');
    }
  }

  unique('vendors', vendors.map((v) => v.id));
  unique('entries', entries.map((e) => e.id));
  unique('payments', payments.map((p) => p.id));
  unique('rates', rates.map((r) => r.id));
  final vendorIds = {for (final v in vendors) v.id};
  for (final v in vendors) {
    if (!_date.hasMatch(v.startDate)) throw BackupException('bad start date');
    if (v.endDate.isNotEmpty && !_date.hasMatch(v.endDate)) {
      throw BackupException('bad last day');
    }
  }
  for (final e in entries) {
    if (!vendorIds.contains(e.vendorId)) throw BackupException('entry for unknown helper');
    if (!_date.hasMatch(e.date)) throw BackupException('bad entry date');
  }
  for (final p in payments) {
    if (!vendorIds.contains(p.vendorId)) throw BackupException('payment for unknown helper');
    if (!_date.hasMatch(p.date) || !_month.hasMatch(p.month)) {
      throw BackupException('bad payment date');
    }
  }

  for (final r in rates) {
    if (!vendorIds.contains(r.vendorId)) throw BackupException('price for unknown helper');
    if (!_date.hasMatch(r.from)) throw BackupException('bad price date');
  }

  return BackupData(
    version: version,
    exportedAt: exportedAt,
    lang: lang,
    vendors: vendors,
    entries: entries,
    payments: payments,
    rates: rates,
    groceries: groceries,
    expenses: expenses,
    bills: bills,
    contacts: contacts,
    appliances: appliances,
    applianceLogs: applianceLogs,
    documents: documents,
    repeats: repeats,
    todos: todos,
    prefs: {
      if (settings is Map)
        for (final e in backupPrefKeys.entries)
          if (settings[e.key] != null && settings[e.key].runtimeType == e.value)
            e.key: settings[e.key] as Object,
    },
  );
}

void unique0(String key, Iterable<int?> ids) {
  final seen = <int>{};
  for (final id in ids) {
    if (id == null || !seen.add(id)) throw BackupException('duplicate id $id in $key');
  }
}

/// Replaces all data in [db] with [data] in one transaction.
Future<void> restoreBackup(AppDb db, BackupData data) => db.replaceAll(
      vendors: data.vendors,
      entries: data.entries,
      payments: data.payments,
      rates: data.rates,
      groceries: data.groceries,
      expenses: data.expenses,
      bills: data.bills,
      contacts: data.contacts,
      appliances: data.appliances,
      applianceLogs: data.applianceLogs,
      documents: data.documents,
      repeats: data.repeats,
      todos: data.todos,
    );

/// Whether to remind about a backup on the Today screen: [days] or more since
/// the last backup (or since the app was first used, if never), unless the
/// reminder was snoozed until after [today].
bool shouldNudgeBackup({
  required DateTime today,
  DateTime? lastBackup,
  DateTime? firstUse,
  DateTime? snoozedUntil,
  int days = 14,
}) {
  if (snoozedUntil != null && today.isBefore(snoozedUntil)) return false;
  final since = lastBackup ?? firstUse;
  if (since == null) return false;
  return today.difference(since).inDays >= days;
}


/// Weekly automatic backup: due when there is none yet, or the last one is
/// [days] or more old.
bool autoBackupDue(DateTime? last, DateTime today, {int days = 7}) =>
    last == null || today.difference(last).inDays >= days;

/// Of the automatic backup file names (they sort by date), the ones to
/// delete so only the newest [keep] stay.
List<String> autoBackupsToDelete(List<String> names, {int keep = 5}) {
  final sorted = [...names]..sort();
  return sorted.length <= keep ? [] : sorted.sublist(0, sorted.length - keep);
}
