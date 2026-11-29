// Shows a person's name in the app's script: "సురేష్" ↔ "Suresh" ↔ "सुरेश".
// Pure Dart, offline, letter by letter. It is a good guess, not perfect, so
// the helper form lets the user correct each spelling once.

/// The script a text is written in: 'te', 'hi' or 'en' (Latin).
String scriptOf(String t) {
  for (final r in t.runes) {
    if (r >= 0x0C00 && r <= 0x0C7F) return 'te';
    if (r >= 0x0900 && r <= 0x097F) return 'hi';
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) return 'en';
  }
  return 'en';
}

/// [text] in the script of [lang]. Unchanged if already in it.
String transliterate(String text, String lang) {
  final from = scriptOf(text);
  if (text.trim().isEmpty || from == lang) return text;
  // Everything goes through Devanagari: Telugu and Devanagari letters sit
  // at the same places in their Unicode blocks (0x0C00 vs 0x0900).
  final deva = switch (from) {
    'te' => _teToDeva(text),
    'hi' => text,
    _ => _latinToDeva(text, forTelugu: lang == 'te'),
  };
  return switch (lang) {
    'te' => _devaToTe(deva),
    'hi' => deva,
    _ => _devaToLatin(deva, dropFinalA: from == 'hi' || from == 'en'),
  };
}

String _shift(String t, int from, int to) => String.fromCharCodes([
      for (final r in t.runes)
        (r >= from && r <= from + 0x7F) ? r - from + to : r,
    ]);

String _teToDeva(String t) => _shift(
    t
        .replaceAll('ఱ', 'ర') // old letters with no Hindi twin
        .replaceAll('ె', 'ే') // short e/o → long (Hindi has no common short ones)
        .replaceAll('ొ', 'ో')
        .replaceAll('ఎ', 'ఏ')
        .replaceAll('ఒ', 'ఓ'),
    0x0C00,
    0x0900);

String _devaToTe(String t) => _shift(t, 0x0900, 0x0C00);

const _cons = {
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n', 'च': 'ch', 'छ': 'chh',
  'ज': 'j', 'झ': 'jh', 'ञ': 'n', 'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh',
  'ण': 'n', 'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n', 'प': 'p',
  'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm', 'य': 'y', 'र': 'r', 'ल': 'l',
  'ळ': 'l', 'व': 'v', 'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h',
};
const _vowels = {
  'अ': 'a', 'आ': 'a', 'इ': 'i', 'ई': 'i', 'उ': 'u', 'ऊ': 'u', 'ऋ': 'ru',
  'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ऎ': 'e', 'ऒ': 'o',
};
const _matras = {
  'ा': 'a', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'u', 'ृ': 'ru', 'े': 'e',
  'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॆ': 'e', 'ॊ': 'o',
};

String _devaToLatin(String t, {required bool dropFinalA}) {
  final words = <String>[];
  for (final word in t.split(RegExp(r'\s+'))) {
    final b = StringBuffer();
    final chars = word.split('');
    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      final next = i + 1 < chars.length ? chars[i + 1] : '';
      if (_cons.containsKey(c)) {
        b.write(_cons[c]);
        if (next == '्') {
          i++; // no vowel
        } else if (_matras.containsKey(next)) {
          b.write(_matras[next]);
          i++;
        } else {
          // Inherent "a" (Hindi drops it at the end of a word: रमेश → Ramesh).
          final last = i + 1 >= chars.length || !_isLetter(next);
          if (!(last && dropFinalA && b.length > 1)) b.write('a');
        }
      } else if (_vowels.containsKey(c)) {
        b.write(_vowels[c]);
      } else if (c == 'ं' || c == 'ँ') {
        b.write(next == 'प' || next == 'ब' || next == 'म' ? 'm' : 'n');
      } else if (c == 'ः') {
        b.write('h');
      } else if (_matras.containsKey(c) || c == '्') {
        // stray mark: skip
      } else {
        b.write(c);
      }
    }
    final w = b.toString();
    words.add(w.isEmpty ? w : w[0].toUpperCase() + w.substring(1));
  }
  return words.join(' ');
}

bool _isLetter(String c) =>
    _cons.containsKey(c) || _vowels.containsKey(c) || _matras.containsKey(c) ||
    c == 'ं' || c == 'ँ' || c == 'ः' || c == '्';

// Latin → Devanagari, longest match first.
const _lCons = [
  ['ksh', 'क्ष'], ['chh', 'छ'], ['ch', 'च'], ['sh', 'श'], ['th', 'त'],
  ['dh', 'ध'], ['kh', 'ख'], ['gh', 'घ'], ['jh', 'झ'], ['ph', 'फ'],
  ['bh', 'भ'], ['k', 'क'], ['g', 'ग'], ['c', 'क'], ['j', 'ज'], ['t', 'ट'],
  ['d', 'ड'], ['n', 'न'], ['p', 'प'], ['b', 'ब'], ['m', 'म'], ['y', 'य'],
  ['r', 'र'], ['l', 'ल'], ['v', 'व'], ['w', 'व'], ['s', 'स'], ['h', 'ह'],
  ['f', 'फ'], ['z', 'ज'], ['q', 'क'], ['x', 'क्स'],
];
const _lVow = [
  ['aa', 'आ', 'ा'], ['ai', 'ऐ', 'ै'], ['au', 'औ', 'ौ'], ['ee', 'ई', 'ी'],
  ['ii', 'ई', 'ी'], ['oo', 'ऊ', 'ू'], ['uu', 'ऊ', 'ू'], ['a', 'अ', ''],
  ['i', 'इ', 'ि'], ['u', 'उ', 'ु'], ['e', 'ए', 'े'], ['o', 'ओ', 'ो'],
];

String _latinToDeva(String t, {required bool forTelugu}) {
  final out = <String>[];
  for (final raw in t.toLowerCase().split(RegExp(r'\s+'))) {
    final w = raw.replaceAll(RegExp('[^a-z]'), '');
    if (w.isEmpty) {
      out.add(raw);
      continue;
    }
    final b = StringBuffer();
    var i = 0;
    var afterCons = false;
    while (i < w.length) {
      List<String>? v;
      for (final x in _lVow) {
        if (w.startsWith(x[0], i)) { v = x; break; }
      }
      if (v != null) {
        final atEnd = i + v[0].length >= w.length;
        if (afterCons) {
          // Final "a" after a consonant is usually long: Radha → राधा.
          b.write(v[0] == 'a' && atEnd ? 'ा' : v[2]);
        } else {
          b.write(v[1]);
        }
        i += v[0].length;
        afterCons = false;
        continue;
      }
      List<String>? c;
      for (final x in _lCons) {
        if (w.startsWith(x[0], i)) { c = x; break; }
      }
      if (c == null) { i++; continue; }
      if (afterCons) b.write('्'); // two consonants together
      // Telugu names use ష for "sh" (Suresh → సురేష్).
      b.write(forTelugu && c[0] == 'sh' ? 'ष' : c[1]);
      i += c[0].length;
      afterCons = true;
    }
    // Telugu writes the silent end of a name: సురేష్. Hindi doesn't: सुरेश.
    if (afterCons && forTelugu) b.write('्');
    out.add(b.toString());
  }
  return out.join(' ');
}
