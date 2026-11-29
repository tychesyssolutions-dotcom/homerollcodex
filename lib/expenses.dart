// Household expenses (petrol, medicines, eating out...) and monthly bills
// (electricity, rent, gas...). Pure Dart, unit tested.

import 'models.dart' show ymd;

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
  ExpenseCat('other', '🧾', {'en': 'Other', 'te': 'ఇతరాలు', 'hi': 'और'}, []),
];

ExpenseCat expenseCat(String key) =>
    expenseCats.firstWhere((c) => c.key == key, orElse: () => expenseCats.last);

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

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'category': category,
        'amount': amount,
        'note': note,
        'method': method,
        'bill_id': billId,
        'repeat_id': repeatId,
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

  String title(String lang) => name.isNotEmpty ? name : expenseCat(category).name(lang);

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
      );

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
      final from = DateTime(paid.year, paid.month, paid.day - 15);
      final covered = on(from.year, from.month).isBefore(from)
          ? on(from.year, from.month + 1)
          : on(from.year, from.month);
      return on(covered.year, covered.month + 1);
    }
    // Never paid: this month's, unless the bill was added after it (added on
    // the 29th for a bill due on the 1st: the first one is next month's).
    final first = DateTime.parse(since);
    final thisOne = on(t.year, t.month);
    return thisOne.isBefore(DateTime(first.year, first.month, first.day))
        ? on(t.year, t.month + 1)
        : thisOne;
  }


  /// Days until due (negative = late).
  int daysLeft(DateTime today) =>
      nextDue(today).difference(DateTime(today.year, today.month, today.day)).inDays;
}

/// Bills due within [days] (or already late), soonest first.
List<RecurringBill> billsDueSoon(List<RecurringBill> bills, DateTime today, {int days = 7}) =>
    [for (final b in bills) if (b.daysLeft(today) <= days) b]
      ..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today)));

/// What was spent in [month] per category.
Map<String, double> spendByCategory(List<Expense> all, DateTime month) {
  final key = ymd(DateTime(month.year, month.month, 1)).substring(0, 7);
  final out = <String, double>{};
  for (final e in all) {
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
