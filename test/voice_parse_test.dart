import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/voice_parse.dart';

void main() {
  const milk = Vendor(id: 1, name: 'పాలు', presetKey: 'milk', kind: VendorKind.delivery,
      rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01');
  const milk2 = Vendor(id: 2, name: 'Milk 2', kind: VendorKind.delivery,
      rate: 60, defaultQty: 1, startDate: '2026-11-01');
  const maid = Vendor(id: 3, name: 'పనిమనిషి', presetKey: 'maid', kind: VendorKind.staff,
      salary: 3000, startDate: '2026-11-01');
  const ramu = Vendor(id: 4, name: 'Ramu', kind: VendorKind.staff, salary: 2000,
      startDate: '2026-11-01');
  final all = [milk, milk2, maid, ramu];

  group('numbers', () {
    test('digits and words in te / hi / en', () {
      expect(parseNumber('500'), 500);
      expect(parseNumber('2.5 లీటర్లు'), 2.5);
      expect(parseNumber('ఐదు వందలు'), 500);
      expect(parseNumber('ఐదువందలు'), 500);
      expect(parseNumber('రెండు లీటర్లు'), 2);
      expect(parseNumber('ఒకటిన్నర'), 1.5);
      expect(parseNumber('पाँच सौ'), 500);
      expect(parseNumber('दो हज़ार'), 2000);
      expect(parseNumber('ढाई लीटर'), 2.5);
      expect(parseNumber('two hundred'), 200);
      expect(parseNumber('5 వందలు'), 500);
      expect(parseNumber('పనిమనిషి రాలేదు'), isNull);
    });
  });

  group('who', () {
    test('everyday words and typed names; longest name wins', () {
      expect(matchVendor('పనమ్మాయి రాలేదు', all), maid);
      expect(matchVendor('बाई नहीं आई', all), maid);
      expect(matchVendor('doodh', all), isNull);
      expect(matchVendor('दूध दो लीटर', all), milk);
      expect(matchVendor('milk 2 came', all), milk2);
      expect(matchVendor('ramu came', all), ramu);
    });
  });

  group('what', () {
    test('didn\'t come, today and yesterday', () {
      final a = parseVoice('పనిమనిషి ఈరోజు రాలేదు', all);
      expect(a.action, VoiceAction.mark);
      expect(a.vendor, maid);
      expect(a.status, DayStatus.skipped);
      expect(a.daysAgo, 0);
      final b = parseVoice('बाई कल नहीं आई', all);
      expect(b.status, DayStatus.skipped);
      expect(b.daysAgo, 1);
    });

    test('came, half day', () {
      expect(parseVoice('పనిమనిషి వచ్చింది', all).status, DayStatus.came);
      expect(parseVoice('పనిమనిషి సగం రోజు', all).status, DayStatus.halfDay);
    });

    test('milk quantity', () {
      final q = parseVoice('పాలు రెండు లీటర్లు', all);
      expect(q.action, VoiceAction.qty);
      expect(q.number, 2);
      expect(parseVoice('दूध ढाई लीटर आया', all).number, 2.5);
    });

    test('paid', () {
      final p = parseVoice('పనిమనిషికి ఐదు వందలు ఇచ్చాను', all);
      expect(p.action, VoiceAction.paid);
      expect(p.vendor, maid);
      expect(p.number, 500);
      expect(parseVoice('Ramu ko 1500 diye', all).action, isNot(VoiceAction.paid));
      expect(parseVoice('रामू को 1500 दिए', all).action, VoiceAction.unknown); // name in Hindi script unknown
    });

    test('how much is owed', () {
      expect(parseVoice('ఎంత ఇవ్వాలి?', all).action, VoiceAction.askDue);
      expect(parseVoice('పనిమనిషికి ఎంత ఇవ్వాలి', all).vendor, maid);
    });

    test('unclear speech is not acted on', () {
      expect(parseVoice('హలో', all).action, VoiceAction.unknown);
      expect(parseVoice('పాలు', all).action, VoiceAction.unknown);
    });
  });

  test('helper type from a spoken answer', () {
    expect(parseKind('నెల జీతం'), VendorKind.staff);
    expect(parseKind('రోజూ వచ్చేవి'), VendorKind.delivery);
    expect(parseKind('పేపర్'), VendorKind.fixed);
    expect(parseKind('ఇస్త్రీ'), VendorKind.dhobi);
    expect(parseKind('महीने की तनख्वाह'), VendorKind.staff);
    expect(parseKind('daily'), VendorKind.delivery);
    expect(parseKind('ఏమో'), isNull);
  });

  test('daily check-in: yes / no in three languages', () {
    for (final y in ['అవును', 'వచ్చారు', 'వచ్చాయి', 'హా', 'हाँ', 'आए थे', 'Yes', 'yes they came', 'haan']) {
      expect(parseYesNo(y), isTrue, reason: y);
    }
    for (final n in ['లేదు', 'రాలేదు', 'नहीं', 'नहीं आए', 'No', 'they did not come', 'nahi']) {
      expect(parseYesNo(n), isFalse, reason: n);
    }
    expect(parseYesNo('పాలు'), isNull);
  });
}
