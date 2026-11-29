import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_lock.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/widget_sync.dart';

void main() {
  final today = DateTime(2026, 11, 26);

  group('backup reminder', () {
    test('after 14 days without a backup', () {
      expect(shouldNudgeBackup(today: today, lastBackup: DateTime(2026, 11, 20)), false);
      expect(shouldNudgeBackup(today: today, lastBackup: DateTime(2026, 11, 12)), true);
    });
    test('never backed up: counts from first use', () {
      expect(shouldNudgeBackup(today: today, firstUse: DateTime(2026, 11, 20)), false);
      expect(shouldNudgeBackup(today: today, firstUse: DateTime(2026, 11, 1)), true);
    });
    test('"Later" hides it until the snooze ends', () {
      expect(
          shouldNudgeBackup(today: today, lastBackup: DateTime(2026, 10, 1),
              snoozedUntil: DateTime(2026, 11, 30)),
          false);
      expect(
          shouldNudgeBackup(today: today, lastBackup: DateTime(2026, 10, 1),
              snoozedUntil: DateTime(2026, 11, 25)),
          true);
    });
  });

  test('app locks again only after a minute away', () {
    final t = DateTime(2026, 11, 26, 10);
    expect(AppLock.shouldRelock(null, t), false);
    expect(AppLock.shouldRelock(t.subtract(const Duration(seconds: 20)), t), false);
    expect(AppLock.shouldRelock(t.subtract(const Duration(minutes: 2)), t), true);
  });

  test('with the lock on, the widget hides money but keeps the buttons', () {
    const milk = Vendor(id: 1, name: 'Milk', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, startDate: '2026-11-01');
    final m = buildWidgetModel(vendors: const [milk], entries: const [],
        payments: const [], today: today, lang: 'en', hideAmounts: true);
    expect(m.total, 'Open the app to see amounts');
    expect(m.total.contains('₹'), false);
    expect(m.buttons.single.name, 'Milk');
  });
}
