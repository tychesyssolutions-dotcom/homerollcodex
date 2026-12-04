// "My home": appliances (warranty, service schedule, repairs), important
// documents, and expenses that repeat every month. Pure Dart, unit tested.

import 'dart:convert';

import 'models.dart' show ymd;

/// Kinds of appliance, with a picture.
const applianceKinds = {
  'ac': '❄️', 'fridge': '🧊', 'washer': '🧺', 'purifier': '💧', 'tv': '📺',
  'geyser': '🚿', 'fan': '🌀', 'mixer': '🥤', 'oven': '🍲', 'phone': '📱',
  'laptop': '💻', 'car': '🚗', 'bike': '🛵', 'other': '📦',
};

/// Kinds of document, with a picture.
const docKinds = {
  'gas': '🔥', 'rent': '📜', 'insurance': '🛡️', 'vehicle': '🚗', 'electricity': '⚡',
  'property': '🏠', 'id': '🆔', 'other': '📄',
};

DateTime? _date(String s) => s.isEmpty ? null : DateTime.tryParse(s);

DateTime _addMonths(DateTime d, int months, [int anchor = 0]) {
  final m = DateTime(d.year, d.month + months, 1);
  final last = DateTime(m.year, m.month + 1, 0).day;
  final day = anchor > 0 ? anchor : d.day;
  return DateTime(m.year, m.month, day > last ? last : day);
}

class PartWarranty {
  PartWarranty({required this.part, required this.until});
  final String part;
  final String until; // yyyy-MM-dd

  int? daysLeft(DateTime today) {
    final w = _date(until);
    if (w == null) return null;
    return w.difference(DateTime(today.year, today.month, today.day)).inDays;
  }

  Map<String, Object?> toMap() => {'part': part, 'until': until};

  factory PartWarranty.fromMap(Map<String, Object?> m) => PartWarranty(
        part: (m['part'] as String?) ?? '',
        until: (m['until'] as String?) ?? '',
      );
}

class Appliance {
  Appliance({
    this.id,
    required this.name,
    this.kind = 'other',
    this.brand = '',
    this.bought = '',
    this.price = 0,
    this.shop = '',
    this.warrantyUntil = '',
    this.serviceMonths = 0,
    this.lastService = '',
    this.photo = '',
    this.note = '',
    this.partWarranties = const [],
    required this.since,
  });
  int? id;
  String name;
  String kind;
  String brand;
  String bought; // yyyy-MM-dd or ''
  double price;
  String shop;
  String warrantyUntil; // yyyy-MM-dd or ''
  int serviceMonths; // 0 = no schedule
  String lastService; // yyyy-MM-dd or ''
  String photo; // file path of the bill photo, or ''
  String note;
  List<PartWarranty> partWarranties;
  String since; // when it was added

  String get emoji => applianceKinds[kind] ?? '📦';

  /// The next service date, or null without a schedule. Counts from the
  /// last service, else from when it was bought, else from when it was
  /// added.
  DateTime? nextService() {
    if (serviceMonths <= 0) return null;
    final from = _date(lastService) ?? _date(bought) ?? _date(since);
    return from == null ? null : _addMonths(from, serviceMonths);
  }

  /// Days of warranty left (negative: ended), or null when not known.
  int? warrantyDaysLeft(DateTime today) {
    final w = _date(warrantyUntil);
    if (w == null) return null;
    return w.difference(DateTime(today.year, today.month, today.day)).inDays;
  }

  /// How far through the warranty (0–1), for the bar.
  double warrantyUsed(DateTime today) {
    final w = _date(warrantyUntil), b = _date(bought) ?? _date(since);
    if (w == null || b == null) return 0;
    final total = w.difference(b).inDays;
    if (total <= 0) return 1;
    return (today.difference(b).inDays / total).clamp(0.0, 1.0);
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'kind': kind,
        'brand': brand,
        'bought': bought,
        'price': price,
        'shop': shop,
        'warranty_until': warrantyUntil,
        'service_months': serviceMonths,
        'last_service': lastService,
        'photo': photo,
        'note': note,
        'part_warranties':
            partWarranties.isEmpty ? '' : jsonEncode([for (final p in partWarranties) p.toMap()]),
        'since': since,
      };

  static List<PartWarranty> _decodeParts(Object? raw) {
    if (raw is! String || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return [
        for (final item in list)
          if (item is Map && ((item['part'] as String?) ?? '').trim().isNotEmpty)
            PartWarranty.fromMap(Map<String, Object?>.from(item)),
      ];
    } catch (_) {
      return [];
    }
  }

  factory Appliance.fromMap(Map<String, Object?> m) => Appliance(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'other',
        brand: (m['brand'] as String?) ?? '',
        bought: (m['bought'] as String?) ?? '',
        price: ((m['price'] as num?) ?? 0).toDouble(),
        shop: (m['shop'] as String?) ?? '',
        warrantyUntil: (m['warranty_until'] as String?) ?? '',
        serviceMonths: (m['service_months'] as int?) ?? 0,
        lastService: (m['last_service'] as String?) ?? '',
        photo: (m['photo'] as String?) ?? '',
        note: (m['note'] as String?) ?? '',
        partWarranties: _decodeParts(m['part_warranties']),
        since: m['since'] as String,
      );
}

/// A service or repair done on an appliance.
class ApplianceLog {
  ApplianceLog({this.id, required this.applianceId, required this.date, this.what = '',
      this.cost = 0, this.by = '', this.expenseId});
  int? id;
  int applianceId;
  String date;
  String what;
  double cost;
  String by; // who did it
  /// The expense it was written as (Repairs), when it cost something.
  int? expenseId;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'appliance_id': applianceId,
        'date': date,
        'what': what,
        'cost': cost,
        'by': by,
        'expense_id': expenseId,
      };

  factory ApplianceLog.fromMap(Map<String, Object?> m) => ApplianceLog(
        id: m['id'] as int?,
        applianceId: m['appliance_id'] as int,
        date: m['date'] as String,
        what: (m['what'] as String?) ?? '',
        cost: ((m['cost'] as num?) ?? 0).toDouble(),
        by: (m['by'] as String?) ?? '',
        expenseId: m['expense_id'] as int?,
      );
}

/// A photo of an important paper: gas book, rent agreement, insurance.
class HomeDoc {
  HomeDoc({this.id, required this.title, this.kind = 'other', this.photo = '',
      this.renewDate = '', this.note = ''});
  int? id;
  String title;
  String kind;
  String photo;
  String renewDate; // yyyy-MM-dd or '' (insurance, agreement end)
  String note;

  String get emoji => docKinds[kind] ?? '📄';

  int? renewDaysLeft(DateTime today) {
    final r = _date(renewDate);
    if (r == null) return null;
    return r.difference(DateTime(today.year, today.month, today.day)).inDays;
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'kind': kind,
        'photo': photo,
        'renew_date': renewDate,
        'note': note,
      };

  factory HomeDoc.fromMap(Map<String, Object?> m) => HomeDoc(
        id: m['id'] as int?,
        title: m['title'] as String,
        kind: (m['kind'] as String?) ?? 'other',
        photo: (m['photo'] as String?) ?? '',
        renewDate: (m['renew_date'] as String?) ?? '',
        note: (m['note'] as String?) ?? '',
      );
}

/// An expense written automatically every month (school van, tea money).
class RepeatExpense {
  RepeatExpense({this.id, required this.category, required this.amount, this.note = '',
      this.method = 'cash', this.lastMonth = ''});
  int? id;
  String category;
  double amount;
  String note;
  String method;

  /// yyyy-MM of the last month it was written for.
  String lastMonth;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category': category,
        'amount': amount,
        'note': note,
        'method': method,
        'last_month': lastMonth,
      };

  factory RepeatExpense.fromMap(Map<String, Object?> m) => RepeatExpense(
        id: m['id'] as int?,
        category: m['category'] as String,
        amount: ((m['amount'] as num?) ?? 0).toDouble(),
        note: (m['note'] as String?) ?? '',
        method: (m['method'] as String?) ?? 'cash',
        lastMonth: (m['last_month'] as String?) ?? '',
      );
}

/// The months (1st of each) a repeating expense still has to be written
/// for, up to [today]'s month. At most 12, so a long-unopened phone does not
/// flood the list.
List<DateTime> repeatMonthsDue(RepeatExpense r, DateTime today) {
  if (r.lastMonth.isEmpty) return const [];
  final p = r.lastMonth.split('-');
  var m = DateTime(int.parse(p[0]), int.parse(p[1]) + 1);
  final now = DateTime(today.year, today.month);
  final out = <DateTime>[];
  while (!m.isAfter(now) && out.length < 12) {
    out.add(m);
    m = DateTime(m.year, m.month + 1);
  }
  return out;
}

String ymKey(DateTime d) => ymd(d).substring(0, 7);

/// Something to remember for the home ("Book gas"), with an optional date,
/// reminder time and repeat.
class Todo {
  Todo({this.id, required this.title, this.date = '', this.minutes = -1,
      this.repeat = 'none', this.doneAt = '', this.anchorDay = 0, this.cardId});
  int? id;
  String title;
  String date; // yyyy-MM-dd or '' (no date)
  /// Reminder time in minutes after midnight (9 AM = 540), or -1 for none.
  int minutes;
  /// 'none', 'week', 'month' or 'quarter'.
  String repeat;
  int anchorDay;
  int? cardId;
  String doneAt; // yyyy-MM-dd when done (repeating ones move on instead)

  bool get done => doneAt.isNotEmpty;
  DateTime? get day => date.isEmpty ? null : DateTime.tryParse(date);

  /// The next date for a repeating to-do after [d].
  DateTime? nextAfter(DateTime d) => switch (repeat) {
        'week' => DateTime(d.year, d.month, d.day + 7),
        'month' => _addMonths(d, 1, anchorDay),
        'quarter' => _addMonths(d, 3, anchorDay),
        _ => null,
      };

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'date': date,
        'minutes': minutes,
        'repeat': repeat,
        'done_at': doneAt,
        'anchor_day': anchorDay,
        'card_id': cardId,
      };

  factory Todo.fromMap(Map<String, Object?> m) => Todo(
        id: m['id'] as int?,
        title: m['title'] as String,
        date: (m['date'] as String?) ?? '',
        minutes: (m['minutes'] as int?) ?? -1,
        repeat: (m['repeat'] as String?) ?? 'none',
        anchorDay: m['anchor_day'] as int? ?? 0,
        cardId: m['card_id'] as int?,
        doneAt: (m['done_at'] as String?) ?? '',
      );
}
