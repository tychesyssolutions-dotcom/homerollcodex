import 'dart:convert';

// Data models for Homeroll. All amounts are in rupees (double).

import 'translit.dart';
import 'strings.dart';

/// How a helper is paid.
enum VendorKind {
  /// Daily deliveries priced per unit: milk, water cans, flowers.
  delivery,

  /// Staff on a monthly salary with attendance: maid, cook, driver.
  staff,

  /// Fixed monthly amount: newspaper, cable.
  fixed,

  /// Dhobi / ironing: pieces given and returned, priced per piece.
  dhobi,
}

/// Status of one day's entry.
enum DayStatus {
  came, // delivered / present
  skipped, // not delivered / absent
  halfDay, // staff only
  paidLeave, // staff only: absent but paid
  unpaidLeave, // staff only: absent and always cut (agreed unpaid)
  holiday, // staff only: off, paid (festival etc.)
  given, // dhobi: clothes given (qty = pieces)
  returned, // dhobi: clothes returned (qty = pieces)
}

class Vendor {
  final int? id;
  final String name;
  final VendorKind kind;

  /// Price per unit (delivery), per piece (dhobi) or the monthly amount (fixed).
  final double rate;

  /// Usual quantity per day for deliveries, e.g. 1.0 litre or 2 cans.
  final double defaultQty;

  /// Unit label shown to the user, e.g. "L", "can", "pc".
  final String unit;

  /// Monthly salary for staff.
  final double salary;

  /// Leaves per month that are not deducted from salary.
  final int paidLeaves;

  /// Weekly off day for staff: 1 = Monday ... 7 = Sunday, 0 = none.
  final int weeklyOff;

  /// Days of the week they come: bit (weekday - 1), Monday = bit 0.
  /// 0 means every day. Other days are off (never "absent", never charged).
  final int workDays;

  final String phone;

  /// Day of the month the bill period starts (1–28). 10 means the bill runs
  /// from the 10th to the 9th of the next month. 1 = calendar month.
  final int billStartDay;

  /// UPI ID (VPA) for paying this helper, e.g. name@okaxis. Optional.
  final String upiId;

  /// Set when the helper came from the setup list ('milk', 'maid'...): the
  /// name then follows the app language. Empty for names the user typed.
  final String presetKey;

  /// The person's name ("రమేష్"), optional. The card shows the work in
  /// big letters ([displayName]) and the person under it.
  final String person;

  /// Spellings of [person] the user corrected, by language ('en', 'te',
  /// 'hi'); others are converted automatically (see [personIn]).
  final Map<String, String> personAlt;

  /// Dhobi: price per type of clothing ('shirt': 10, 'saree': 30...).
  /// A type with no price uses the normal per-piece rate.
  final Map<String, double> itemRates;

  /// Paid on delivery: each day they come counts as paid, so nothing piles
  /// up for month end (a day can still be marked "not paid yet").
  final bool paysDaily;

  /// Staff: a day's salary is the salary ÷ 30 when 30, else ÷ the days in
  /// the bill (28–31). A full month always pays the full salary.
  final int dayBase;

  /// Price changes after the start date, oldest first. Not stored in the
  /// vendors table (see the `rates` table); [rate]/[salary] is the price
  /// from the start date until the first change.
  final List<RateChange> rateChanges;

  /// Usual quantity, paid leaves and working days as they were for earlier
  /// bills (oldest first), so changing them never changes a past bill.
  final List<VendorTerms> oldTerms;

  /// This helper as the bill period starting on [periodStart] saw them.
  Vendor termsFor(DateTime periodStart) {
    final k = ymd(periodStart);
    for (final t in oldTerms) {
      if (k.compareTo(t.until) <= 0) {
        return copyWith(
            defaultQty: t.defaultQty,
            paidLeaves: t.paidLeaves,
            weeklyOff: t.weeklyOff,
            workDays: t.workDays,
            paysDaily: t.paysDaily ?? paysDaily,
            dayBase: t.dayBase,
            // Kept, with today's quantity at the end, so [qtyOn] still
            // finds a quantity changed part way through this bill.
            oldTerms: [
              ...oldTerms,
              VendorTerms('9999-12-31', defaultQty, paidLeaves, weeklyOff, workDays,
                  paysDaily: paysDaily, dayBase: dayBase),
            ]);
      }
    }
    return this;
  }

  /// Usual quantity over time, oldest first: from which day (yyyy-MM-dd)
  /// each quantity applied. The first one is from the start date.
  List<({String from, double qty})> qtyHistory() {
    final out = <({String from, double qty})>[];
    var from = startDate;
    void add(String f, double q) {
      if (out.isNotEmpty && out.last.qty == q) return;
      out.add((from: f, qty: q));
    }

    for (final t in oldTerms) {
      if (t.until.compareTo(startDate) < 0) continue;
      add(from, t.defaultQty);
      final u = DateTime.parse(t.until);
      from = ymd(DateTime(u.year, u.month, u.day + 1));
    }
    add(from, defaultQty);
    return out;
  }

  /// The usual quantity on [day]: a quantity changed from a date applies
  /// from that date on; earlier days keep the one they had.
  double qtyOn(DateTime day) {
    final k = ymd(day);
    for (final t in oldTerms) {
      if (k.compareTo(t.until) <= 0) return t.defaultQty;
    }
    return defaultQty;
  }

  /// Last day the helper worked (yyyy-MM-dd), '' while they still come.
  /// Days after it are never counted, but the history and any money owed
  /// stay.
  final String endDate;
  final bool active;

  /// First day this helper is tracked (yyyy-MM-dd). Earlier days never count.
  final String startDate;

  const Vendor({
    required this.startDate,
    this.id,
    required this.name,
    required this.kind,
    this.rate = 0,
    this.defaultQty = 1,
    this.unit = '',
    this.salary = 0,
    this.paidLeaves = 0,
    this.weeklyOff = 0,
    this.workDays = 0,
    this.phone = '',
    this.upiId = '',
    this.billStartDay = 1,
    this.presetKey = '',
    this.person = '',
    this.personAlt = const {},
    this.itemRates = const {},
    this.paysDaily = false,
    this.dayBase = 0,
    this.rateChanges = const [],
    this.endDate = '',
    this.active = true,
    this.oldTerms = const [],
  }) : assert(billStartDay >= 1 && billStartDay <= 28);

  Vendor copyWith({
    int? id,
    String? name,
    VendorKind? kind,
    double? rate,
    double? defaultQty,
    String? unit,
    double? salary,
    int? paidLeaves,
    int? weeklyOff,
    int? workDays,
    String? phone,
    String? upiId,
    int? billStartDay,
    String? presetKey,
    String? person,
    Map<String, String>? personAlt,
    Map<String, double>? itemRates,
    bool? paysDaily,
    int? dayBase,
    List<RateChange>? rateChanges,
    String? endDate,
    bool? active,
    String? startDate,
    List<VendorTerms>? oldTerms,
  }) {
    return Vendor(
      startDate: startDate ?? this.startDate,
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      rate: rate ?? this.rate,
      defaultQty: defaultQty ?? this.defaultQty,
      unit: unit ?? this.unit,
      salary: salary ?? this.salary,
      paidLeaves: paidLeaves ?? this.paidLeaves,
      weeklyOff: weeklyOff ?? this.weeklyOff,
      workDays: workDays ?? this.workDays,
      phone: phone ?? this.phone,
      upiId: upiId ?? this.upiId,
      billStartDay: billStartDay ?? this.billStartDay,
      presetKey: presetKey ?? this.presetKey,
      person: person ?? this.person,
      personAlt: personAlt ?? this.personAlt,
      itemRates: itemRates ?? this.itemRates,
      paysDaily: paysDaily ?? this.paysDaily,
      dayBase: dayBase ?? this.dayBase,
      rateChanges: rateChanges ?? this.rateChanges,
      endDate: endDate ?? this.endDate,
      active: active ?? this.active,
      oldTerms: oldTerms ?? this.oldTerms,
    );
  }

  /// A day they don't come by arrangement: the weekly off, or a weekday
  /// outside [workDays].
  bool isOffDay(DateTime d) =>
      (weeklyOff != 0 && d.weekday == weeklyOff) ||
      (workDays != 0 && workDays & (1 << (d.weekday - 1)) == 0);

  /// True if the helper still comes on [day] (not after their last day).
  bool worksOn(DateTime day) =>
      endDate.isEmpty || ymd(day).compareTo(endDate) <= 0;

  /// The name to show: a setup-list helper follows the app language.
  String displayName(String lang) =>
      presetKey.isEmpty ? name : tr(lang, presetKey);

  /// The person's name in the script of [lang]: "Suresh" / "సురేష్" /
  /// "सुरेश" (the user's own spelling when they corrected it).
  String personIn(String lang) =>
      person.isEmpty ? '' : (personAlt[lang] ?? transliterate(person, lang));

  /// The person if there is one, else the work: who to speak about.
  String whoIn(String lang) => person.isNotEmpty ? personIn(lang) : displayName(lang);

  /// Work and person together, e.g. "పాలు · రమేష్" (for titles and lists).
  String fullName(String lang) =>
      person.isEmpty ? displayName(lang) : '${displayName(lang)} · ${personIn(lang)}';

  /// How much one − / + tap changes the day's amount. Milk and other things
  /// in litres or kilos go by a quarter (¼, ½, ¾, 1, 1¼ L); cans and pieces
  /// by one.
  /// Paid per visit (gardener, car wash): a daily delivery of one "visit".
  bool get isVisit => kind == VendorKind.delivery && unit.trim().toLowerCase() == 'visit';

  double get qtyStep {
    final u = unit.trim().toLowerCase();
    final half = const {'l', 'ltr', 'litre', 'liter', 'kg', 'లీటర్', 'लीटर', 'కేజీ', 'किलो'}
        .contains(u);
    final base = half ? 0.25 : 1.0;
    return defaultQty > 0 && defaultQty < base ? defaultQty : base;
  }

  /// The unit to show ("L" → "లీటర్"); units the user typed stay as typed.
  String unitText(String lang) => unitLabel(unit, lang);

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'rate': rate,
        'default_qty': defaultQty,
        'unit': unit,
        'salary': salary,
        'paid_leaves': paidLeaves,
        'weekly_off': weeklyOff,
        'work_days': workDays,
        'phone': phone,
        'upi_id': upiId,
        'bill_start_day': billStartDay,
        'preset_key': presetKey,
        'person': person,
        'person_alt': personAlt.isEmpty ? '' : jsonEncode(personAlt),
        'item_rates': itemRates.isEmpty ? '' : jsonEncode(itemRates),
        'pays_daily': paysDaily ? 1 : 0,
        'day_base': dayBase,
        'end_date': endDate,
        'active': active ? 1 : 0,
        'start_date': startDate,
        'old_terms': oldTerms.isEmpty ? '' : jsonEncode([for (final t in oldTerms) t.toJson()]),
      };

  factory Vendor.fromMap(Map<String, Object?> m) => Vendor(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: VendorKind.values.byName(m['kind'] as String),
        rate: (m['rate'] as num).toDouble(),
        defaultQty: (m['default_qty'] as num).toDouble(),
        unit: m['unit'] as String,
        salary: (m['salary'] as num).toDouble(),
        paidLeaves: m['paid_leaves'] as int,
        weeklyOff: m['weekly_off'] as int,
        workDays: (m['work_days'] as int?) ?? 0,
        phone: m['phone'] as String,
        upiId: (m['upi_id'] as String?) ?? '',
        billStartDay: _startDay(m['bill_start_day']),
        presetKey: (m['preset_key'] as String?) ?? '',
        person: (m['person'] as String?) ?? '',
        personAlt: _altFrom(m['person_alt']),
        itemRates: _numMap(m['item_rates']),
        paysDaily: ((m['pays_daily'] as int?) ?? 0) == 1,
        dayBase: (m['day_base'] as int?) ?? 0,
        endDate: (m['end_date'] as String?) ?? '',
        active: (m['active'] as int) == 1,
        startDate: m['start_date'] as String,
        oldTerms: VendorTerms.listFrom(m['old_terms']),
      );
}

/// A helper's usual quantity, paid leaves and working days, as they were
/// up to [until] (yyyy-MM-dd, inclusive).
class VendorTerms {
  const VendorTerms(this.until, this.defaultQty, this.paidLeaves, this.weeklyOff, this.workDays,
      {this.paysDaily, this.dayBase = 0});
  final String until;
  final double defaultQty;
  final int paidLeaves;
  final int weeklyOff;
  final int workDays;
  final bool? paysDaily;

  /// [Vendor.dayBase] then (0 for terms kept before it existed).
  final int dayBase;

  Map<String, Object> toJson() => {
        'until': until,
        'qty': defaultQty,
        'leaves': paidLeaves,
        'off': weeklyOff,
        'days': workDays,
        if (paysDaily != null) 'daily': paysDaily!,
        if (dayBase != 0) 'base': dayBase,
      };

  static List<VendorTerms> listFrom(Object? v) {
    if (v is! String || v.isEmpty) return const [];
    try {
      return [
        for (final m in jsonDecode(v) as List)
          VendorTerms(m['until'] as String, (m['qty'] as num).toDouble(), m['leaves'] as int,
              m['off'] as int, m['days'] as int,
              paysDaily: m['daily'] as bool?, dayBase: (m['base'] as int?) ?? 0),
      ]..sort((a, b) => a.until.compareTo(b.until));
    } catch (_) {
      return const [];
    }
  }
}

Map<String, double> _numMap(Object? v) {
  if (v is! String || v.isEmpty) return const {};
  try {
    return (jsonDecode(v) as Map).map((k, x) => MapEntry('$k', (x as num).toDouble()));
  } catch (_) {
    return const {};
  }
}

Map<String, String> _altFrom(Object? v) {
  if (v is! String || v.isEmpty) return const {};
  try {
    return (jsonDecode(v) as Map).map((k, x) => MapEntry('$k', '$x'));
  } catch (_) {
    return const {};
  }
}

int _startDay(Object? v) {
  if (v == null) return 1; // rows and backups from before bill periods
  final d = v as int;
  if (d < 1 || d > 28) throw FormatException('bill_start_day $d');
  return d;
}

/// One recorded day for one vendor. Days with no entry follow the
/// "as usual" default (see billing.dart).
class DayEntry {
  final int? id;
  final int vendorId;

  /// Date as yyyy-MM-dd.
  final String date;
  final DayStatus status;
  final double qty;
  final String note;

  /// For helpers paid on delivery: this day was NOT paid on the spot.
  final bool unpaid;

  /// Dhobi "given": how many of each type ('shirt': 3, 'saree': 1).
  /// Empty for entries saved as just a number of pieces.
  final Map<String, double> items;

  /// Snapshot of Dhobi item/piece prices at the time this entry was saved.
  final Map<String, double> itemPrices;

  const DayEntry({
    this.id,
    required this.vendorId,
    required this.date,
    required this.status,
    this.qty = 0,
    this.note = '',
    this.unpaid = false,
    this.items = const {},
    this.itemPrices = const {},
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'vendor_id': vendorId,
        'date': date,
        'status': status.name,
        'qty': qty,
        'note': note,
        'unpaid': unpaid ? 1 : 0,
        'items': items.isEmpty ? '' : jsonEncode(items),
        'item_prices': itemPrices.isEmpty ? '' : jsonEncode(itemPrices),
      };

  factory DayEntry.fromMap(Map<String, Object?> m) => DayEntry(
        id: m['id'] as int?,
        vendorId: m['vendor_id'] as int,
        date: m['date'] as String,
        status: DayStatus.values.byName(m['status'] as String),
        qty: (m['qty'] as num).toDouble(),
        note: m['note'] as String,
        unpaid: ((m['unpaid'] as int?) ?? 0) == 1,
        items: _numMap(m['items']),
        itemPrices: _numMap(m['item_prices']),
      );
}

/// Types of clothing for the dhobi, in the order they're shown.
const dhobiItemTypes = ['shirt', 'pant', 'saree', 'bedsheet', 'other'];
const dhobiItemPics = {'shirt': '👔', 'pant': '👖', 'saree': '🥻', 'bedsheet': '🛏️', 'other': '👕'};

List<String> dhobiItemsFor(Vendor v) => [
      ...dhobiItemTypes,
      for (final k in v.itemRates.keys)
        if (!dhobiItemTypes.contains(k)) k,
    ];

String dhobiItemPic(String type) => dhobiItemPics[type] ?? '👕';

/// The price of one [type] on [day]: its own price, else the per-piece rate.
double dhobiRate(Vendor v, String type, DateTime day) =>
    (type != 'other' ? v.itemRates[type] : null) ?? priceOn(v, day);

/// What one "given" entry costs: by type when the types were entered.
/// Uses the entry's frozen [DayEntry.itemPrices] snapshot when present.
double dhobiEntryAmount(Vendor v, DayEntry e, DateTime day) => e.items.isEmpty
    ? e.qty * (e.itemPrices[''] ?? priceOn(v, day))
    : e.items.entries.fold(
        0.0, (a, x) => a + x.value * (e.itemPrices[x.key] ?? dhobiRate(v, x.key, day)));

/// advance: paid before the bill. settlement: paying the bill.
/// extra: a one-off amount ADDED to the bill (Diwali bonus, extra curd...).
enum PaymentKind { advance, settlement, extra }

class Payment {
  final int? id;
  final int vendorId;
  final String date; // yyyy-MM-dd
  final double amount;
  final PaymentKind kind;
  final String note;

  /// The month this payment belongs to, as yyyy-MM.
  final String month;

  const Payment({
    this.id,
    required this.vendorId,
    required this.date,
    required this.amount,
    required this.kind,
    required this.month,
    this.note = '',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'vendor_id': vendorId,
        'date': date,
        'amount': amount,
        'kind': kind.name,
        'month': month,
        'note': note,
      };

  factory Payment.fromMap(Map<String, Object?> m) => Payment(
        id: m['id'] as int?,
        vendorId: m['vendor_id'] as int,
        date: m['date'] as String,
        amount: (m['amount'] as num).toDouble(),
        kind: PaymentKind.values.byName(m['kind'] as String),
        month: m['month'] as String,
        note: m['note'] as String,
      );
}

/// A new price for a helper from [from] (yyyy-MM-dd) onwards: the per-unit
/// rate, per-piece rate or fixed amount, or the monthly salary for staff.
class RateChange {
  final int? id;
  final int vendorId;
  final String from;
  final double value;

  const RateChange({
    this.id,
    required this.vendorId,
    required this.from,
    required this.value,
  });

  Map<String, Object?> toMap() =>
      {'id': id, 'vendor_id': vendorId, 'from_date': from, 'value': value};

  factory RateChange.fromMap(Map<String, Object?> m) => RateChange(
        id: m['id'] as int?,
        vendorId: m['vendor_id'] as int,
        from: m['from_date'] as String,
        value: (m['value'] as num).toDouble(),
      );
}

/// [v]'s price on [date]: rate (deliveries, dhobi, fixed) or salary (staff).
double priceOn(Vendor v, DateTime date) {
  final key = ymd(date);
  var price = v.kind == VendorKind.staff ? v.salary : v.rate;
  for (final c in v.rateChanges) {
    if (c.from.compareTo(key) <= 0) price = c.value;
  }
  return price;
}

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String ym(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
