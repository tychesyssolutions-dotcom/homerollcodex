// Household expenses (petrol, medicines, eating out...) and monthly bills
// (electricity, rent, gas...). Pure Dart, unit tested.

import 'models.dart' show ymd;
import 'strings.dart' show tr;

class ExpenseCat {
  const ExpenseCat(this.key, this.emoji, this.names, this.words);
  final String key;
  final String emoji;
  final Map<String, String> names;

  /// Words people say for it, any language ("petrol", "పెట్రోల్", "पेट्रोल").
  final List<String> words;
  String name(String lang) => names[lang] ?? names['en']!;
}

const expenseCats = [
  ExpenseCat('electricity', '⚡', {'en': 'Electricity', 'te': 'కరెంట్ బిల్లు', 'hi': 'बिजली'},
      ['electricity', 'current', 'power', 'కరెంట్', 'కరెంటు', 'విద్యుత్', 'बिजली', 'लाइट']),
  ExpenseCat('gas', '🔥', {'en': 'Gas', 'te': 'గ్యాస్', 'hi': 'गैस'},
      ['gas', 'cylinder', 'గ్యాస్', 'సిలిండర్', 'गैस', 'सिलेंडर']),
  ExpenseCat('petrol', '⛽', {'en': 'Petrol', 'te': 'పెట్రోల్', 'hi': 'पेट्रोल'},
      ['petrol', 'diesel', 'fuel', 'పెట్రోల్', 'పెట్రోలు', 'డీజిల్', 'पेट्रोल', 'डीज़ल', 'डीजल']),
  ExpenseCat('rent', '🏠', {'en': 'Rent', 'te': 'ఇంటి అద్దె', 'hi': 'किराया'},
      ['rent', 'అద్దె', 'किराया']),
  ExpenseCat('phone', '📶', {'en': 'Mobile, internet', 'te': 'మొబైల్, నెట్', 'hi': 'मोबाइल, नेट'},
      ['mobile', 'recharge', 'internet', 'wifi', 'broadband', 'రీఛార్జ్', 'నెట్', 'मोबाइल', 'रिचार्ज', 'इंटरनेट']),
  ExpenseCat('medicine', '💊', {'en': 'Medicines', 'te': 'మందులు', 'hi': 'दवाइयाँ'},
      ['medicine', 'medicines', 'doctor', 'hospital', 'మందులు', 'డాక్టర్', 'हॉस्पिटल', 'दवा', 'दवाई', 'डॉक्टर']),
  ExpenseCat('school', '🎒', {'en': 'School, fees', 'te': 'స్కూల్ ఫీజు', 'hi': 'स्कूल फ़ीस'},
      ['school', 'fees', 'tuition', 'స్కూల్', 'ఫీజు', 'ట్యూషన్', 'स्कूल', 'फ़ीस', 'फीस', 'ट्यूशन']),
  ExpenseCat('travel', '🚌', {'en': 'Travel', 'te': 'ప్రయాణం', 'hi': 'आना-जाना'},
      ['travel', 'auto', 'bus', 'cab', 'taxi', 'train', 'ఆటో', 'బస్సు', 'బస్', 'ప్రయాణం', 'ऑटो', 'बस', 'टैक्सी']),
  ExpenseCat('food', '🍽️', {'en': 'Eating out', 'te': 'బయట తిండి', 'hi': 'बाहर खाना'},
      ['hotel', 'restaurant', 'dinner', 'lunch', 'swiggy', 'zomato', 'హోటల్', 'బయట', 'होटल', 'खाना']),
  ExpenseCat('gifts', '🎁', {'en': 'Festivals, gifts', 'te': 'పండగ, బహుమతి', 'hi': 'त्योहार, तोहफ़े'},
      ['gift', 'gifts', 'festival', 'పండగ', 'బహుమతి', 'गिफ्ट', 'तोहफ़ा', 'त्योहार']),
  ExpenseCat('repairs', '🔧', {'en': 'Repairs', 'te': 'రిపేర్లు', 'hi': 'मरम्मत'},
      ['repair', 'plumber', 'electrician', 'service', 'రిపేర్', 'ప్లంబర్', 'मरम्मत', 'रिपेयर', 'प्लंबर']),
  ExpenseCat('emi', '🏦', {'en': 'EMI, insurance', 'te': 'EMI, ఇన్సూరెన్స్', 'hi': 'EMI, बीमा'},
      ['emi', 'loan', 'insurance', 'లోన్', 'ఇన్సూరెన్స్', 'बीमा', 'लोन']),
  ExpenseCat('society', '🏢', {'en': 'Society maintenance', 'te': 'సొసైటీ మెయింటెనెన్స్', 'hi': 'सोसाइटी मेंटेनेंस'},
      ['society', 'maintenance', 'apartment', 'association', 'సొసైటీ', 'మెయింటెనెన్స్', 'అపార్ట్‌మెంట్', 'सोसाइटी', 'मेंटेनेंस']),
  ExpenseCat('water', '💧', {'en': 'Water bill', 'te': 'నీటి బిల్లు', 'hi': 'पानी का बिल'},
      ['water bill', 'municipal', 'నీటి బిల్లు', 'నల్లా', 'पानी का बिल', 'नल']),
  ExpenseCat('card', '💳', {'en': 'Credit card bill', 'te': 'క్రెడిట్ కార్డు బిల్లు', 'hi': 'क्रेडिट कार्ड बिल'},
      ['credit card', 'card bill', 'క్రెడిట్ కార్డు', 'కార్డు బిల్లు', 'क्रेडिट कार्ड', 'कार्ड का बिल']),
  ExpenseCat('groceries', '🛒', {'en': 'Groceries', 'te': 'సరుకులు', 'hi': 'किराना'},
      ['grocery', 'groceries', 'kirana', 'dmart', 'సరుకులు', 'కిరాణా', 'किराना', 'राशन']),
  ExpenseCat('vegetables', '🥕', {'en': 'Vegetables, fruits', 'te': 'కూరగాయలు, పండ్లు', 'hi': 'सब्ज़ी, फल'},
      ['vegetables', 'veggies', 'fruits', 'కూరగాయలు', 'పండ్లు', 'सब्ज़ी', 'सब्जी', 'फल']),
  ExpenseCat('other', '🧾', {'en': 'Other', 'te': 'ఇతరాలు', 'hi': 'और'}, []),
];

/// A card bill paid where each purchase is also written here: kept as a
/// record, never counted as spending again.
const cardRepay = 'cardpay';

ExpenseCat expenseCat(String key) => expenseCats.firstWhere(
    (c) => c.key == (key == cardRepay ? 'card' : key),
    orElse: () => expenseCats.last);

/// One amount spent.
class Expense {
  Expense({
    this.id,
    required this.date,
    required this.category,
    required this.amount,
    this.note = '',
    this.method = 'cash',
    this.billId,
    this.repeatId,
    this.billDue = '',
    this.billTotal = 0,
  });
  int? id;
  String date; // yyyy-MM-dd
  String category;
  double amount;
  String note;
  String method; // 'cash' or 'upi'
  /// Set when this paid a monthly bill.
  int? billId;

  /// Set when it was written automatically by a repeating expense (🔁).
  int? repeatId;
  String billDue;
  double billTotal;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'category': category,
        'amount': amount,
        'note': note,
        'method': method,
        'bill_id': billId,
        'repeat_id': repeatId,
        'bill_due': billDue,
        'bill_total': billTotal,
      };

  factory Expense.fromMap(Map<String, Object?> m) => Expense(
        id: m['id'] as int?,
        date: m['date'] as String,
        category: m['category'] as String,
        amount: (m['amount'] as num).toDouble(),
        note: (m['note'] as String?) ?? '',
        method: (m['method'] as String?) ?? 'cash',
        billId: m['bill_id'] as int?,
        repeatId: m['repeat_id'] as int?,
        billDue: m['bill_due'] as String? ?? '',
        billTotal: (m['bill_total'] as num? ?? 0).toDouble(),
      );
}

/// A bill that comes back: every month on [dueDay] (electricity, rent), or
/// every [everyDays] days (gas cylinder).
class RecurringBill {
  RecurringBill({
    this.id,
    required this.category,
    this.name = '',
    this.amount = 0,
    this.dueDay = 0,
    this.everyDays = 0,
    this.lastPaid = '',
    required this.since,
    this.partTotal = 0,
    this.paidDue = '',
    this.autoPay = false,
    this.method = 'cash',
    this.ref = '',
    this.bank = '',
    this.stmtDay = 0,
    this.stmtTotal = 0,
    this.minDue = 0,
    this.stmtDate = '',
    this.counts = true,
    this.loanKind = '',
    this.loanClosed = false,
    this.emiTotal = 0,
    this.emiBefore = 0,
    this.parentId,
  });
  int? id;
  String category;
  String name; // optional own name ("Airtel fiber")
  double amount; // the usual amount (the real one is asked when paying)
  int dueDay; // 1–31 (a short month uses its last day), or 0
  int everyDays; // e.g. 45, or 0
  String lastPaid; // yyyy-MM-dd or ''
  String since; // yyyy-MM-dd: first day it counts from

  /// Being paid in parts: this time's real total (0 = not in parts). What
  /// is paid so far comes from the bill's expenses after [lastPaid].
  double partTotal;

  /// Monthly bills: the due date the last full payment was for
  /// (yyyy-MM-dd). Paying on 30 Nov for the bill due 1 Dec records 1 Dec, so
  /// the next one is 1 Jan. '' when not known (older data: worked out from
  /// [lastPaid]).
  String paidDue;

  /// "Write it for me": the same amount every month (rent, EMI), written in
  /// expenses on the due day without asking. Monthly bills only.
  bool autoPay;

  /// How an automatic payment is made ('cash' or 'upi').
  String method;

  /// Last digits of the number on the bill (consumer / connection number),
  /// to tell same-kind bills apart. Optional.
  String ref;

  // ---- Credit cards (category 'card') ----

  /// Card: the bank ("HDFC"); loan: the lender ("SBI", "KreditBee").
  String bank;

  /// Card: day of the month the bill (statement) comes. Its pay-by day is
  /// [dueDay].
  int stmtDay;

  /// Card: the latest bill's total and minimum, and its date (yyyy-MM-dd).
  double stmtTotal;
  double minDue;
  String stmtDate;

  /// Card: paying the bill counts as spending (false when each purchase on
  /// the card is written here, so the same money isn't counted twice).
  bool counts;

  // ---- Loans (category 'emi' with a [loanKind]) and card EMIs ----

  /// 'home', 'car', 'bike', 'personal', 'gold', 'education', 'app', 'other';
  /// '' for a plain EMI / insurance bill.
  String loanKind;

  /// How many EMIs in all, and how many were paid before it was added here.
  bool loanClosed;
  int emiTotal;
  int emiBefore;

  /// Card EMI (category 'card_emi'): the card it is billed on.
  int? parentId;

  bool get isCard => category == 'card';
  bool get isCardEmi => category == 'card_emi';
  bool get isLoan => category == 'emi' && loanKind.isNotEmpty;

  /// Shown in their own places (Cards, EMIs), not in the bills list.
  bool get ownScreen => isCard || isCardEmi || isLoan;

  /// Card: "HDFC Millennia ••1234".
  String get cardTitle =>
      [if (bank.isNotEmpty) bank, if (name.isNotEmpty) name, if (ref.isNotEmpty) refText].join(' ');

  /// Card: the bill date that the pay-by date [due] belongs to (the last
  /// statement day before it).
  DateTime statementFor(DateTime due) {
    DateTime on(int y, int m) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, stmtDay > last ? last : stmtDay);
    }

    final same = on(due.year, due.month);
    return same.isBefore(due) ? same : on(due.year, due.month - 1);
  }

  /// The day of a month [y]/[m] for day-of-month [d] (31 → last day).
  static DateTime _onDay(int y, int m, int d) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d > last ? last : d);
  }

  /// Monthly: the first due date on or after [d].
  DateTime firstDueFrom(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    final same = _onDay(day.year, day.month, dueDay);
    return same.isBefore(day) ? _onDay(day.year, day.month + 1, dueDay) : same;
  }

  /// Monthly: the due date one month before [d]'s.
  DateTime dueMonthBefore(DateTime d) => _onDay(d.year, d.month - 1, dueDay);

  /// Card: the latest bill date on or before [today].
  DateTime lastStatement(DateTime today) {
    final t = DateTime(today.year, today.month, today.day);
    final same = _onDay(t.year, t.month, stmtDay);
    return same.isAfter(t) ? _onDay(t.year, t.month - 1, stmtDay) : same;
  }

  /// Card: the pay-by date of the bill made on [stmt] (the first [dueDay]
  /// after it).
  DateTime dueAfter(DateTime stmt) {
    final same = _onDay(stmt.year, stmt.month, dueDay);
    return same.isAfter(stmt) ? same : _onDay(stmt.year, stmt.month + 1, dueDay);
  }

  /// Writes itself: nothing for the user to tap.
  bool get writesItself => autoPay && everyDays == 0;

  String title(String lang) => isCard
      ? cardTitle
      : name.isNotEmpty
          ? name
          : bank.isNotEmpty
              ? bank
              : expenseCat(category).name(lang);

  /// The kind and its own name ("Electricity · Home"): for places that don't
  /// already show the kind (reminders, Today, calendar).
  String fullTitle(String lang) => isCard
      ? cardTitle
      : isCardEmi
          ? [if (name.isNotEmpty) name, 'EMI'].join(' ')
      : isLoan
          ? [
              tr(lang, 'loan_$loanKind'),
              bank,
              // "For what" that only repeats the kind ("Car loan") adds nothing.
              if (name.trim().toLowerCase() != tr(lang, 'loan_$loanKind').toLowerCase()) name,
            ].where((x) => x.isNotEmpty).join(' · ')
          : name.isEmpty
              ? expenseCat(category).name(lang)
              : '${expenseCat(category).name(lang)} · $name';

  /// "••4821", or ''.
  String get refText =>
      ref.isEmpty ? '' : '••${ref.length > 8 ? ref.substring(ref.length - 6) : ref}';

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'category': category,
        'name': name,
        'amount': amount,
        'due_day': dueDay,
        'every_days': everyDays,
        'last_paid': lastPaid,
        'since': since,
        'part_total': partTotal,
        'paid_due': paidDue,
        'auto_pay': autoPay ? 1 : 0,
        'method': method,
        'ref': ref,
        'bank': bank,
        'stmt_day': stmtDay,
        'stmt_total': stmtTotal,
        'min_due': minDue,
        'stmt_date': stmtDate,
        'counts': counts ? 1 : 0,
        'loan_kind': loanKind,
        'loan_closed': loanClosed ? 1 : 0,
        'emi_total': emiTotal,
        'emi_before': emiBefore,
        'parent_id': parentId,
      };

  factory RecurringBill.fromMap(Map<String, Object?> m) => RecurringBill(
        id: m['id'] as int?,
        category: m['category'] as String,
        name: (m['name'] as String?) ?? '',
        amount: ((m['amount'] as num?) ?? 0).toDouble(),
        dueDay: (m['due_day'] as int?) ?? 0,
        everyDays: (m['every_days'] as int?) ?? 0,
        lastPaid: (m['last_paid'] as String?) ?? '',
        since: m['since'] as String,
        partTotal: ((m['part_total'] as num?) ?? 0).toDouble(),
        paidDue: (m['paid_due'] as String?) ?? '',
        autoPay: ((m['auto_pay'] as int?) ?? 0) == 1,
        method: (m['method'] as String?) ?? 'cash',
        ref: (m['ref'] as String?) ?? '',
        bank: (m['bank'] as String?) ?? '',
        stmtDay: (m['stmt_day'] as int?) ?? 0,
        stmtTotal: ((m['stmt_total'] as num?) ?? 0).toDouble(),
        minDue: ((m['min_due'] as num?) ?? 0).toDouble(),
        stmtDate: (m['stmt_date'] as String?) ?? '',
        counts: ((m['counts'] as int?) ?? 1) == 1,
        loanKind: (m['loan_kind'] as String?) ?? '',
        loanClosed: m['loan_closed'] == 1,
        emiTotal: (m['emi_total'] as int?) ?? 0,
        emiBefore: (m['emi_before'] as int?) ?? 0,
        parentId: m['parent_id'] as int?,
      );

  /// Monthly: the due date covered by a payment on [paid] (within half a month
  /// before or after: paid 30 Nov → 1 Dec bill; paid 3 Nov → 1 Nov bill).
  DateTime _monthlyCovered(DateTime paid) {
    final from = DateTime(paid.year, paid.month, paid.day - 15);
    final same = _onDay(from.year, from.month, dueDay);
    return same.isBefore(from) ? _onDay(from.year, from.month + 1, dueDay) : same;
  }

  /// Infers the bill occurrence (`yyyy-MM-dd`) covered by a payment on
  /// [paidDate] when `billDue` was not recorded on older expenses.
  String coveredDueForDate(String paidDate) {
    final paid = DateTime.tryParse(paidDate);
    if (paid == null) return '';
    if (everyDays > 0) return paidDate;
    if (isCard && stmtDay > 0) return ymd(dueAfter(lastStatement(paid)));
    if (dueDay <= 0) return paidDate;
    return ymd(_monthlyCovered(paid));
  }

  /// The next day this bill is due, given [today].
  /// Monthly: this month's due day, unless already paid this month (then
  /// next month's). Every N days: last paid + N (or since + N).
  DateTime nextDue(DateTime today) {
    final t = DateTime(today.year, today.month, today.day);
    if (everyDays > 0) {
      final from = DateTime.parse(lastPaid.isNotEmpty ? lastPaid : since);
      return DateTime(from.year, from.month, from.day + everyDays);
    }
    // Due on the 31st: in a shorter month, its last day (not the 1st of next).
    DateTime on(int y, int m) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, dueDay > last ? last : dueDay);
    }

    // Paid: the one after the due date that payment was for.
    final pd = DateTime.tryParse(paidDue);
    if (pd != null) return on(pd.year, pd.month + 1);
    // Older data (only the payment day known): a payment covers the due date
    // within half a month of it, before or after (paid 30 Nov → the 1 Dec
    // bill; paid 3 Nov → the 1 Nov bill).
    final paid = DateTime.tryParse(lastPaid);
    if (paid != null) {
      final covered = _monthlyCovered(paid);
      return on(covered.year, covered.month + 1);
    }
    // Never paid: this month's, unless the bill was added after it (added on
    // the 29th for a bill due on the 1st: the first one is next month's).
    final first = DateTime.parse(since);
    if (first.isAfter(t)) return firstDueFrom(first);
    final thisOne = on(t.year, t.month);
    return thisOne.isBefore(DateTime(first.year, first.month, first.day))
        ? on(t.year, t.month + 1)
        : thisOne;
  }


  /// Days until due (negative = late).
  int daysLeft(DateTime today) =>
      nextDue(today).difference(DateTime(today.year, today.month, today.day)).inDays;
}

/// Bills due within [days] (or already late), soonest first. Bills that
/// write themselves need nothing from the user, so they are left out.
List<RecurringBill> billsDueSoon(List<RecurringBill> bills, DateTime today, {int days = 7}) =>
    [
      for (final b in bills)
        if (!b.writesItself && !b.isCard && !b.isCardEmi && b.daysLeft(today) <= days) b
    ]
      ..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today)));

/// What was spent in [month] per category.
Map<String, double> spendByCategory(List<Expense> all, DateTime month) {
  final key = ymd(DateTime(month.year, month.month, 1)).substring(0, 7);
  final out = <String, double>{};
  for (final e in all) {
    if (e.category == cardRepay) continue; // purchases already counted
    if (e.date.startsWith(key)) out[e.category] = (out[e.category] ?? 0) + e.amount;
  }
  return out;
}

double expenseSpend(List<Expense> all, DateTime month) =>
    spendByCategory(all, month).values.fold(0.0, (a, x) => a + x);

/// "పెట్రోల్ 500", "petrol five hundred", "बिजली बिल 1240": the category
/// and the amount, if found. [parseNumber] reads spoken numbers.
({String? category, double? amount}) parseExpenseSpeech(
    String text, double? Function(String) parseNumber) {
  final t = text.toLowerCase();
  String? cat;
  var best = 0;
  for (final c in expenseCats) {
    for (final w in c.words) {
      if (t.contains(w.toLowerCase()) && w.length > best) {
        cat = c.key;
        best = w.length;
      }
    }
  }
  return (category: cat, amount: parseNumber(text));
}

/// Where a credit card's bill stands.
enum CardState {
  /// The bill hasn't come yet this month.
  waiting,

  /// The bill came: note its total and minimum.
  noteAmount,

  /// Noted, still to pay ([CardNow.left]).
  due,

  /// Paid in full (or nothing was due).
  paid,
}

class CardNow {
  const CardNow(this.state, this.due, this.stmt, this.left, this.paid, this.daysLeft);
  final CardState state;

  /// Pay-by date, and the bill date it belongs to.
  final DateTime due;
  final DateTime stmt;

  /// Still to pay, and paid so far, on this bill.
  final double left;
  final double paid;
  final int daysLeft;
}
