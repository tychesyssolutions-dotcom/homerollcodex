// Step 4 of the second review: voice.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/billing.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/voice_parse.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const water = Vendor(id: 1, name: 'Water', presetKey: 'water', kind: VendorKind.delivery, startDate: '2026-01-01');
const maid = Vendor(id: 2, name: 'Maid', presetKey: 'maid', kind: VendorKind.staff, startDate: '2026-01-01');
const milk = Vendor(id: 3, name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery, startDate: '2026-01-01');

void main() {
  sqfliteFfiInit();

  group('"can" means the water can only', () {
    test('"can you tell me…" is not Water', () {
      expect(matchVendor('can you tell me what is due', [water, maid]), isNull);
      expect(matchVendor('Can I pay the maid', [water, maid])?.name, 'Maid');
    });

    test('the water can still is', () {
      expect(matchVendor('2 cans came today', [water, maid])?.name, 'Water');
      expect(matchVendor('one can came', [water, maid])?.name, 'Water');
      expect(matchVendor('water came', [water, maid])?.name, 'Water');
    });
  });

  group('spoken numbers', () {
    test('digits with words', () {
      expect(parseNumber('1 thousand 5 hundred'), 1500);
      expect(parseNumber('2 thousand'), 2000);
      expect(parseNumber('5 hundred'), 500);
    });

    test('halves', () {
      expect(parseNumber('1/2'), 0.5);
      expect(parseNumber('3/4 litre'), 0.75);
      expect(parseNumber('2.5'), 2.5);
    });

    test('what worked before still works', () {
      expect(parseNumber('one thousand five hundred'), 1500);
      expect(parseNumber('ఐదు వందలు'), 500);
      expect(parseNumber('दो सौ'), 200);
      expect(parseNumber('paid 500 to maid'), 500);
      expect(parseNumber('₹500'), 500);
      expect(parseNumber('no number here'), isNull);
    });

    test('the first number wins, as before', () {
      expect(parseNumber('2 litres and 500 rupees'), 2);
    });
  });

  group('reminders', () {
    final today = DateTime(2026, 12, 12, 9);

    test('"2 litres" is a quantity, not 2 PM', () {
      final r = parseReminder('Remind me to buy 2 litres milk in the evening', today)!;
      expect(r.minutes, 18 * 60);
      expect(r.title.toLowerCase(), contains('2 litres milk'));
      expect(r.title.toLowerCase(), isNot(endsWith(' in')));
    });

    test('a real time still reads as a time', () {
      expect(parseReminder('remind me to call amma in the evening at 7', today)!.minutes, 19 * 60);
      expect(parseReminder('remind me to pay rent at 6 pm', today)!.minutes, 18 * 60);
      expect(parseReminder('remind me to book gas tomorrow morning 8', today)!.minutes, 8 * 60);
    });
  });

  group('"paid maid 500 yesterday"', () {
    test('the intent says yesterday', () {
      final i = parseVoice('paid maid 500 yesterday', [water, maid, milk]);
      expect(i.action, VoiceAction.paid);
      expect(i.number, 500);
      expect(i.daysAgo, 1);
      expect(parseVoice('paid maid 500', [water, maid, milk]).daysAgo, 0);
    });

    test('the payment is dated yesterday, in that day\'s bill', () async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      final s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 12, 1, 10); // yesterday was in November's bill
      await s.ensureMonth(s.now());
      await s.addVendor(maid.copyWith(id: null));
      final v = s.vendors.single;
      final day = DateTime(2026, 11, 30);
      // What the voice screen does with daysAgo = 1.
      final p = await s.recordPaid(v, 500, paidOn: day, periodMonth: periodMonthOf(v, day));
      expect(p.date, '2026-11-30');
      expect(p.month, '2026-11');
    });
  });
}
