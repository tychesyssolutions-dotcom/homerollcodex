import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/reminder.dart';
import 'package:ghar_hisab/widget_sync.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  test('widget total includes unpaid groceries', () {
    final model = buildWidgetModel(vendors: [], entries: [], payments: [],
        today: DateTime(2026, 12, 3), lang: 'en',
        groceries: [GroceryList(date: '2026-12-03', lines: [], total: 300, paid: false)]);
    expect(model.total, contains('300'));
  });

  final today = DateTime(2026, 11, 26); // Thursday
  const milk = Vendor(id: 1, name: 'Milk', kind: VendorKind.delivery, rate: 60,
      defaultQty: 1, unit: 'L', startDate: '2026-11-01');
  const maid = Vendor(id: 2, name: 'సరోజ', kind: VendorKind.staff, salary: 3000,
      weeklyOff: 4, startDate: '2026-11-01'); // Thursdays off
  const cook = Vendor(id: 3, name: 'Cook', kind: VendorKind.staff, salary: 3000,
      startDate: '2026-11-01');
  const paper = Vendor(id: 4, name: 'Paper', kind: VendorKind.fixed, rate: 250,
      startDate: '2026-11-01');

  DayEntry e(int id, DayStatus st) =>
      DayEntry(vendorId: id, date: '2026-11-26', status: st);

  group('widgetToggle', () {
    test('delivery: as usual (came) → skipped → back to as usual', () {
      expect(widgetToggle(milk, null, today), (clear: false, set: DayStatus.skipped));
      expect(widgetToggle(milk, e(1, DayStatus.skipped), today),
          (clear: true, set: null));
    });

    test('staff: present → absent → present', () {
      expect(widgetToggle(cook, null, today), (clear: false, set: DayStatus.skipped));
      expect(widgetToggle(cook, e(3, DayStatus.skipped), today),
          (clear: true, set: null));
      // Paid leave or half day also go to present on the next tap.
      expect(widgetToggle(cook, e(3, DayStatus.paidLeave), today),
          (clear: true, set: null));
    });

    test('staff on the weekly off: came on the off day ↔ off, never absent', () {
      expect(widgetToggle(maid, null, today), (clear: false, set: DayStatus.came));
      expect(widgetToggle(maid, e(2, DayStatus.came), today),
          (clear: true, set: null));
    });
  });

  group('buildWidgetModel', () {
    test('buttons, statuses and total in the app language', () {
      final m = buildWidgetModel(
        vendors: [milk, maid, cook, paper],
        entries: [e(1, DayStatus.skipped)],
        payments: const [],
        today: today,
        lang: 'te',
      );
      expect(m.date, '2026-11-26');
      expect(m.title, 'హోమ్‌రోల్ · ఈరోజు');
      // Fixed amounts (newspaper) have nothing to mark.
      expect([for (final b in m.buttons) b.name], ['Milk', 'సరోజ', 'Cook']);
      expect([for (final b in m.buttons) b.done], [false, false, true]);
      expect(m.buttons[2].status, 'వచ్చారు ✓');
      expect(m.buttons[0].status, 'నొక్కి మార్క్ చేయండి');
      expect(m.empty, isNull);
      // Milk 25 days × ₹60, maid and cook 26 days × ₹100, paper ₹250.
      expect(m.total, contains('₹6,950'));
    });

    test('at most 4 buttons; inactive and not-yet-started helpers left out', () {
      final many = [
        for (var i = 1; i <= 6; i++)
          milk.copyWith(id: i, name: 'H$i'),
      ];
      many[1] = many[1].copyWith(active: false);
      many[2] = many[2].copyWith(startDate: '2026-12-01');
      final m = buildWidgetModel(vendors: many, entries: const [],
          payments: const [], today: today, lang: 'en');
      expect([for (final b in m.buttons) b.name], ['H1', 'H4', 'H5', 'H6']);
    });

    test('no helpers: shows "Open app to add helpers"', () {
      final m = buildWidgetModel(vendors: const [paper], entries: const [],
          payments: const [], today: today, lang: 'hi');
      expect(m.buttons, isEmpty);
      expect(m.empty, 'नाम जोड़ने के लिए ऐप खोलें');
    });
  });

  test('reminder fires at the next 8:30 PM', () {
    tzdata.initializeTimeZones();
    final kolkata = tz.getLocation('Asia/Kolkata');
    final before = tz.TZDateTime(kolkata, 2026, 11, 26, 13, 0);
    final after = tz.TZDateTime(kolkata, 2026, 11, 26, 21, 0);
    expect(Reminder.nextAt(20, 30, before), tz.TZDateTime(kolkata, 2026, 11, 26, 20, 30));
    expect(Reminder.nextAt(20, 30, after), tz.TZDateTime(kolkata, 2026, 11, 27, 20, 30));
  });
}
