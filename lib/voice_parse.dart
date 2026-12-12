// Understanding what was said, e.g.
//   "పనిమనిషి ఈరోజు రాలేదు"      → maid, today, didn't come
//   "పాలు రెండు లీటర్లు"          → milk, today, 2 litres
//   "పనిమనిషికి ఐదు వందలు ఇచ్చాను" → paid the maid ₹500
//   "ఎంత ఇవ్వాలి?"               → how much is owed
// Pure Dart (tested). Nothing is saved without the user confirming.

import 'models.dart';
import 'strings.dart';

enum VoiceAction { mark, qty, paid, askDue, askSpend, askWeek, remind, unknown }

class VoiceIntent {
  const VoiceIntent(this.action,
      {this.vendor, this.status, this.number, this.daysAgo = 0, this.reminder});
  final VoiceAction action;
  final Vendor? vendor;
  final DayStatus? status;
  final double? number;

  /// 0 = today, 1 = yesterday.
  final int daysAgo;

  /// "Remind me to…": what, which day, what time (minutes after midnight).
  final ({String title, DateTime date, int minutes})? reminder;
}

/// Everyday words people use for each kind of helper, in all languages.
const _synonyms = {
  'milk': ['పాలు', 'పాల', 'दूध', 'milk'],
  'maid': ['పనిమనిషి', 'పనమ్మాయి', 'పని మనిషి', 'కామ్వాలి', 'कामवाली', 'बाई', 'maid'],
  'cook': ['వంటమనిషి', 'వంట', 'खाना बनाने', 'रसोइया', 'cook'],
  'water': ['నీళ్లు', 'నీళ్ళు', 'నీళ్ల', 'క్యాన్', 'पानी', 'कैन', 'water', 'can'],
  'newspaper': ['పేపర్', 'अखबार', 'पेपर', 'paper', 'newspaper'],
  'dhobi': ['ఇస్త్రీ', 'చాకలి', 'దోబీ', 'धोबी', 'प्रेस', 'dhobi', 'iron'],
  'driver': ['డ్రైవర్', 'ड्राइवर', 'driver'],
  'flowers': ['పూలు', 'फूल', 'flowers'],
};

String _norm(String s) =>
    s
        .toLowerCase()
        .replaceAll(RegExp(r'(?<!\d)\.|\.(?!\d)'), ' ') // keep "2.5"
        .replaceAll(RegExp(r'[,!?।"“”]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

bool _has(String text, List<String> words) => words.any((w) => text.contains(w));

/// "can" as the water can, a whole word, and not "can you…", "can I…".
final _waterCan = RegExp(r'(^|\s)cans?(?=\s|$)(?!\s+(you|i|we|u|he|she|they|it)\b)');

/// The helper mentioned in [text] (the longest matching name wins, so
/// "Milk 2" beats "Milk"), or null.
Vendor? matchVendor(String text, List<Vendor> vendors) {
  final t = _norm(text);
  Vendor? best;
  var bestLen = 0;
  for (final v in vendors) {
    final names = <String>{
      _norm(v.name),
      for (final l in supportedLangs) _norm(v.displayName(l)),
      ...?_synonyms[v.presetKey],
    };
    for (final n in names) {
      if (n == 'can' && !_waterCan.hasMatch(t)) continue;
      if (n.isNotEmpty && t.contains(n) && n.length > bestLen) {
        best = v;
        bestLen = n.length;
      }
    }
    // The person's name picks one of two milkmen, so it wins.
    for (final lang in ['', ...supportedLangs]) {
      final p = _norm(lang.isEmpty ? v.person : v.personIn(lang));
      if (p.isNotEmpty && t.contains(p) && p.length + 1000 > bestLen) {
        best = v;
        bestLen = p.length + 1000;
      }
    }
  }
  return best;
}

const _units = {
  // Telugu
  'ఒకటి': 1, 'ఒక': 1, 'ఒక్క': 1, 'రెండు': 2, 'మూడు': 3, 'నాలుగు': 4,
  'ఐదు': 5, 'అయిదు': 5, 'ఆరు': 6, 'ఏడు': 7, 'ఎనిమిది': 8, 'తొమ్మిది': 9,
  'పది': 10, 'ఇరవై': 20, 'యాభై': 50, 'అర': 0.5, 'ఒకటిన్నర': 1.5, 'రెండున్నర': 2.5,
  // Hindi
  'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पांच': 5, 'पाँच': 5, 'छह': 6, 'छः': 6,
  'सात': 7, 'आठ': 8, 'नौ': 9, 'दस': 10, 'बीस': 20, 'पचास': 50, 'आधा': 0.5,
  'डेढ़': 1.5, 'ढाई': 2.5,
  // English
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7,
  'eight': 8, 'nine': 9, 'ten': 10, 'twenty': 20, 'fifty': 50, 'half': 0.5,
};
const _multipliers = {
  'వందలు': 100, 'వంద': 100, 'వేలు': 1000, 'వెయ్యి': 1000,
  'सौ': 100, 'हज़ार': 1000, 'हजार': 1000,
  'hundred': 100, 'thousand': 1000,
};

/// A number in [text]: digits ("500", "2.5") or words ("ఐదు వందలు",
/// "दो", "two hundred"). Null if none.
double? parseNumber(String text) {
  final t = _norm(text).replaceAll(',', '');
  // One connected run: "1 thousand 5 hundred", "ఐదు వందలు", "1/2", "2.5".
  // The first run wins, so "milk 2 … 500" reads 2.
  double total = 0, current = 0;
  var found = false;
  for (final tok in t.split(' ')) {
    num? unit = _units[tok];
    num? mult = _multipliers[tok];
    final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(tok);
    final digits = RegExp(r'^\D{0,2}(\d+(?:\.\d+)?)\D{0,3}$').firstMatch(tok);
    // Read as decimals: a long number can't overflow (and crash) like an int.
    if (frac != null && double.parse(frac.group(2)!) != 0) {
      unit = double.parse(frac.group(1)!) / double.parse(frac.group(2)!);
    } else if (digits != null && unit == null && mult == null) {
      unit = double.parse(digits.group(1)!);
    }
    if (unit == null && mult == null) {
      // Joined words like "ఐదువందలు": a unit followed by a multiplier.
      for (final m in _multipliers.entries) {
        if (tok.endsWith(m.key) && tok.length > m.key.length) {
          final u = _units[tok.substring(0, tok.length - m.key.length)];
          if (u != null) {
            unit = u * m.value;
            break;
          }
        }
      }
    }
    if (unit != null) {
      current += unit.toDouble();
      found = true;
    } else if (mult != null) {
      current = (current == 0 ? 1.0 : current) * mult.toDouble();
      total += current;
      current = 0;
      found = true;
    } else if (found) {
      break; // the number has ended
    }
  }
  if (found) return total + current;
  // Digits inside a word ("₹500/-").
  final d = RegExp(r'\d+(\.\d+)?').firstMatch(t);
  return d == null ? null : double.parse(d.group(0)!);
}

const _askSpend = ['spend', 'spent', 'spending', 'expense', 'ఖర్చు', 'ख़र्च', 'खर्च'];
const _askWeek = ['this week', 'next 7', 'due soon', "what's due", 'what is due', 'upcoming', 'when is',
  'ఈ వారం', 'రాబోయే', 'ఎప్పుడు కట్టాలి', 'इस हफ्ते', 'इस हफ़्ते', 'आने वाले', 'कब है', 'कब भरना'];
const _askWho = ['who do i', 'whom', 'pending', 'owe', 'to pay', 'ఎవరికి', 'किसको', 'किसे', 'किसको देना'];
const _askDue = ['ఎంత ఇవ్వాలి', 'ఎంత బాకీ', 'ఎంత ఇవ్వాల', 'कितना देना', 'कितने देने', 'कितना बाकी', 'how much'];
const _paid = ['ఇచ్చాను', 'ఇచ్చా', 'ఇచ్చేశా', 'ఇచ్చాం', 'दिए', 'दिया', 'दे दिए', 'paid', 'gave'];
const _absent = ['రాలేదు', 'రాలె', 'రాలేద', 'नहीं आ', 'नही आ', "didn't come", 'did not come', 'not come', 'absent'];
const _half = ['సగం', 'आधा दिन', 'half day'];
const _came = ['వచ్చారు', 'వచ్చింది', 'వచ్చాడు', 'వచ్చాయి', 'వచ్చా', 'आया', 'आई', 'आए', 'came'];
const _qtyUnits = ['లీటర్', 'లీటర్లు', 'క్యాన్', 'లీ', 'लीटर', 'कैन', 'litre', 'liter', 'can'];
const _yesterday = ['నిన్న', 'कल', 'yesterday'];

VoiceIntent parseVoice(String text, List<Vendor> vendors, {DateTime? today}) {
  final r = parseReminder(text, today ?? DateTime.now());
  if (r != null) return VoiceIntent(VoiceAction.remind, reminder: r);
  final t = _norm(text);
  final v = matchVendor(t, vendors);
  var numText = t;
  if (v != null) {
    for (final n in [v.name, v.person]) {
      final norm = _norm(n);
      if (norm.isNotEmpty) numText = numText.replaceFirst(norm, ' ');
    }
  }
  final n = parseNumber(numText);
  final ago = _has(t, _yesterday) ? 1 : 0;

  // Questions first: they only read out, never change anything.
  if (_has(t, _askSpend) && !_has(t, _paid)) return const VoiceIntent(VoiceAction.askSpend);
  if (_has(t, _askWeek)) return const VoiceIntent(VoiceAction.askWeek);
  if (_has(t, _askDue) || (_has(t, _askWho) && !_has(t, _paid))) {
    return VoiceIntent(VoiceAction.askDue, vendor: v);
  }
  if (_has(t, _paid) && n != null && n > 0 && v != null) {
    return VoiceIntent(VoiceAction.paid, vendor: v, number: n, daysAgo: ago);
  }
  if (v == null) return const VoiceIntent(VoiceAction.unknown);
  if (_has(t, _absent)) {
    return VoiceIntent(VoiceAction.mark, vendor: v, status: DayStatus.skipped, daysAgo: ago);
  }
  if (_has(t, _half) && v.kind == VendorKind.staff) {
    return VoiceIntent(VoiceAction.mark, vendor: v, status: DayStatus.halfDay, daysAgo: ago);
  }
  if (v.kind == VendorKind.delivery && n != null && (_has(t, _qtyUnits) || _has(t, _came))) {
    return VoiceIntent(VoiceAction.qty, vendor: v, number: n, daysAgo: ago);
  }
  if (_has(t, _came)) {
    return VoiceIntent(VoiceAction.mark, vendor: v, status: DayStatus.came, daysAgo: ago);
  }
  return VoiceIntent(VoiceAction.unknown, vendor: v);
}

/// Which kind of helper a spoken answer means (for "add helper by voice"):
/// daily deliveries, monthly salary, fixed monthly, or per piece.
VendorKind? parseKind(String text) {
  final t = _norm(text);
  if (_has(t, ['జీతం', 'నెల', 'పనిమనిషి', 'तनख्वाह', 'महीने', 'salary', 'monthly'])) {
    if (_has(t, ['పేపర్', 'ఫిక్స్', 'अखबार', 'फिक्स', 'paper', 'fixed'])) return VendorKind.fixed;
    return VendorKind.staff;
  }
  if (_has(t, ['ఇస్త్రీ', 'బట్ట', 'धोबी', 'कपड़', 'dhobi', 'piece'])) return VendorKind.dhobi;
  if (_has(t, ['పేపర్', 'ఫిక్స్', 'अखबार', 'फिक्स', 'paper', 'fixed'])) return VendorKind.fixed;
  if (_has(t, ['రోజూ', 'పాలు', 'నీళ్లు', 'रोज़', 'रोज', 'दूध', 'पानी', 'daily', 'milk', 'water'])) {
    return VendorKind.delivery;
  }
  return null;
}

/// Yes / no for the daily check-in, in Telugu, Hindi or English.
/// "No" is checked first: "नहीं आए" and "రాలేదు" must not count as came.
bool? parseYesNo(String text) {
  final t = ' ${text.toLowerCase().replaceAll(RegExp(r'[.,!?।]'), ' ')} ';
  const no = ['లేదు', 'రాలే', 'లే ', 'నో ', 'नहीं', 'नही', 'नहि', 'ना ', ' no ', ' nahi', ' nope', "didn't", 'did not', 'not '];
  const yes = ['అవును', 'వచ్చ', 'హా', ' ఆ ', 'ఔను', 'हाँ', 'हां', 'हा ', 'आए', 'आई', 'आया', 'जी', ' yes', ' haan', ' han ', ' came', ' yeah', ' ok'];
  if (no.any(t.contains)) return false;
  if (yes.any(t.contains)) return true;
  return null;
}

// ---- "Remind me to…" ----

final _qtyAfter = RegExp(
    r'^\s*(litres?|liters?|ltrs?|l|kgs?|kilos?|g|grams?|ml|packets?|packs?|bottles?|cans?|pieces?|pcs|dozen|rupees|rs|'
    r'లీటర్|లీటర్లు|కిలో|ప్యాకెట్|लीटर|किलो|पैकेट|दर्जन)(?=\s|$)');

const _remindWords = [
  'remind me to', 'remind me about', 'remind me', 'reminder to', 'set a reminder to', 'set a reminder',
  'గుర్తు చెయ్యి', 'గుర్తు చేయి', 'గుర్తు చేయండి', 'గుర్తుచెయ్యి', 'గుర్తు పెట్టు',
  'याद दिलाना', 'याद दिलाओ', 'याद दिलाइए', 'याद दिला देना', 'याद दिला',
];

const _weekdays = {
  1: ['monday', 'సోమవారం', 'सोमवार'],
  2: ['tuesday', 'మంగళవారం', 'मंगलवार'],
  3: ['wednesday', 'బుధవారం', 'बुधवार'],
  4: ['thursday', 'గురువారం', 'गुरुवार'],
  5: ['friday', 'శుక్రవారం', 'शुक्रवार'],
  6: ['saturday', 'శనివారం', 'शनिवार'],
  7: ['sunday', 'ఆదివారం', 'रविवार', 'इतवार'],
};

/// "Remind me to pay rent on the 5th at 6 pm", "రేపు గ్యాస్ బుక్ చేయాలని
/// గుర్తు చెయ్యి", "कल सुबह गैस बुक करना याद दिलाना": the task, the day and
/// the time (9 AM when no time is said). Null when it isn't a reminder.
({String title, DateTime date, int minutes})? parseReminder(String text, DateTime today) {
  var t = ' ${text.toLowerCase().replaceAll(RegExp(r'[,!?।"“”]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  final trigger = _remindWords.where((w) => t.contains(w)).fold<String?>(
      null, (a, w) => a == null || w.length > a.length ? w : a);
  if (trigger == null) return null;
  t = t.replaceAll(trigger, ' ');
  final day0 = DateTime(today.year, today.month, today.day);
  var date = day0;
  void cut(String w) => t = t.replaceAll(RegExp('(^|\\s)${RegExp.escape(w)}(?=\\s|\$)'), ' ');

  // "in the evening", "this morning": the words go with the time of day.
  t = t.replaceAllMapped(
      RegExp(r'(^|\s)(in the|in|this)\s+(evening|night|afternoon|morning)(?=\s|$)'), (m) => ' ${m[3]}');
  // The time first ("at 6:30 pm", "సాయంత్రం 6", "शाम 6 बजे").
  var minutes = 9 * 60;
  var pm = false, am = false;
  for (final w in ['evening', 'night', 'సాయంత్రం', 'రాత్రి', 'शाम', 'रात', 'afternoon', 'మధ్యాహ్నం', 'दोपहर']) {
    if (t.contains(w)) {
      pm = true;
      cut(w);
    }
  }
  for (final w in ['morning', 'ఉదయం', 'పొద్దున', 'सुबह']) {
    if (t.contains(w)) {
      am = true;
      cut(w);
    }
  }
  final matches = RegExp(r'(?:\bat\s+)?(?<!\d)(\d{1,2})(?!\d)(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?|o.?clock|గంటలకు|గంటకి|బజే|बजे)?')
      .allMatches(t)
      .where((m) =>
          m.group(3) != null ||
          m.group(2) != null ||
          m.group(0)!.trimLeft().startsWith('at') ||
          t.substring(0, m.start).trimRight().endsWith('at') ||
          pm || am)
      .where((m) => !RegExp(r'^\s*(st|nd|rd|th|వ|తేదీ|తారీఖు|तारीख)').hasMatch(t.substring(m.end)))
      // "2 litres", "1 kg", "3 packets": a quantity, not a time.
      .where((m) => m.group(3) != null || !_qtyAfter.hasMatch(t.substring(m.end)))
      .toList();
  final tm = matches
          .where((m) =>
              m.group(3) != null ||
              m.group(2) != null ||
              m.group(0)!.trimLeft().startsWith('at') ||
              t.substring(0, m.start).trimRight().endsWith('at'))
          .firstOrNull ??
      matches.firstOrNull;
  if (tm != null) {
    var h = int.parse(tm.group(1)!);
    final m = int.tryParse(tm.group(2) ?? '') ?? 0;
    final suffix = tm.group(3) ?? '';
    if (h <= 23 && m <= 59) {
      if (suffix.startsWith('p') || pm) {
        if (h < 12) h += 12;
      } else if (suffix.startsWith('a') || am) {
        if (h == 12) h = 0;
      } else if (h >= 1 && h <= 7) {
        h += 12; // "at 6": evening is likelier at home
      }
      minutes = h * 60 + m;
      t = t.replaceRange(tm.start, tm.end, ' ');
      t = t.replaceAll(RegExp(r'(^|\s)at(?=\s|$)'), ' ');
    }
  } else if (pm) {
    minutes = 18 * 60;
  }

  // The day.
  if (RegExp(r'day after tomorrow|ఎల్లుండి|परसों').hasMatch(t)) {
    date = day0.add(const Duration(days: 2));
    for (final w in ['day after tomorrow', 'ఎల్లుండి', 'परसों']) {
      cut(w);
    }
  } else if (RegExp(r'tomorrow|రేపు|कल').hasMatch(t)) {
    date = day0.add(const Duration(days: 1));
    for (final w in ['tomorrow', 'రేపు', 'कल']) {
      cut(w);
    }
  } else if (RegExp(r'today|ఈరోజు|ఈ రోజు|आज').hasMatch(t)) {
    for (final w in ['today', 'ఈరోజు', 'ఈ రోజు', 'आज']) {
      cut(w);
    }
  } else {
    var found = false;
    for (final e in _weekdays.entries) {
      for (final w in e.value) {
        if (!found && t.contains(w)) {
          var add = (e.key - day0.weekday) % 7;
          if (add == 0) add = 7;
          date = day0.add(Duration(days: add));
          t = t.replaceAll(w, ' ');
          found = true;
        }
      }
    }
    final dm = RegExp(r'(?:the\s+)?(\d{1,2})\s*(st|nd|rd|th|వ\s*తేదీ|వ తారీఖు|తేదీ|తారీఖు|తారీఖున|तारीख़?\s*(?:को)?)')
        .firstMatch(t);
    if (!found && dm != null) {
      final n = int.parse(dm.group(1)!);
      if (n >= 1 && n <= 31) {
        DateTime on(int y, int m) {
          final last = DateTime(y, m + 1, 0).day;
          return DateTime(y, m, n > last ? last : n);
        }
        final here = on(day0.year, day0.month);
        date = here.isBefore(day0) ? on(day0.year, day0.month + 1) : here;
        t = t.replaceRange(dm.start, dm.end, ' ');
      }
    }
  }

  // What is left is the task, minus little linking words.
  for (final w in ['on', 'to', 'the', 'about', 'that', 'కి', 'న', 'అని', 'कि', 'को', 'के लिए', 'है', 'please', 'ప్లీజ్']) {
    cut(w);
  }
  var title = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  // "చేయాలని" → "చేయాలి" (the "that" joined to the verb).
  title = title.replaceAll(RegExp(r'ాలని$'), 'ాలి').replaceAll(RegExp(r'అని$'), '').trim();
  if (title.isEmpty) return null;
  title = title[0].toUpperCase() + title.substring(1);
  return (title: title, date: date, minutes: minutes);
}
