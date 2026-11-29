import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/translit.dart';

void main() {
  test('Telugu → English and Hindi', () {
    expect(transliterate('సురేష్', 'en'), 'Suresh');
    expect(transliterate('రమేష్', 'en'), 'Ramesh');
    expect(transliterate('లక్ష్మి', 'en'), 'Lakshmi');
    expect(transliterate('సీత', 'en'), 'Sita');
    expect(transliterate('సురేష్', 'hi'), 'सुरेष्');
  });

  test('Hindi → English drops the silent end', () {
    expect(transliterate('रमेश', 'en'), 'Ramesh');
    expect(transliterate('सीता', 'en'), 'Sita');
  });

  test('English → Telugu and Hindi', () {
    expect(transliterate('Suresh', 'te'), 'సురేష్');
    expect(transliterate('Ramesh', 'te'), 'రమేష్');
    expect(transliterate('Lakshmi', 'te'), 'లక్ష్మి');
    expect(transliterate('Suresh', 'hi'), 'सुरेश');
    expect(transliterate('Anil', 'hi'), 'अनिल');
    // English can't show long vowels (Radha → रधा): the form lets users fix it.
  });

  test('same script stays as typed; empty stays empty', () {
    expect(transliterate('Suresh', 'en'), 'Suresh');
    expect(transliterate('సురేష్', 'te'), 'సురేష్');
    expect(transliterate('', 'te'), '');
  });
}
