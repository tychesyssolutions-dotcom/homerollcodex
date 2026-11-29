// To-dos, remind me by voice, category budgets, calendar events.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:ghar_hisab/voice_parse.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': false, 'lang': 'en'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  return s;
}

void main() {
  sqfliteFfiInit();
  final mon = DateTime(2026, 11, 30, 10); // a Monday

  group('remind me by voice', () {
    test('English: date and time', () {
      var r = parseReminder('Remind me to pay rent on the 5th', mon)!;
      expect(r.title, 'Pay rent');
      expect(r.date, DateTime(2026, 12, 5));
      expect(r.minutes, 9 * 60);
      r = parseReminder('remind me to call the plumber tomorrow at 6', mon)!;
      expect(r.title, 'Call plumber');
      expect(r.date, DateTime(2026, 12, 1));
      expect(r.minutes, 18 * 60);
      r = parseReminder('Remind me to water the plants on Sunday at 7:30 am', mon)!;
      expect(r.date, DateTime(2026, 12, 6));
      expect(r.minutes, 7 * 60 + 30);
      r = parseReminder('remind me to book gas in the evening', mon)!;
      expect(r.minutes, 18 * 60);
      expect(r.date, DateTime(2026, 11, 30));
    });
    test('Telugu and Hindi', () {
      var r = parseReminder('రేపు గ్యాస్ బుక్ చేయాలని గుర్తు చెయ్యి', mon)!;
      expect(r.title, 'గ్యాస్ బుక్ చేయాలి');
      expect(r.date, DateTime(2026, 12, 1));
      r = parseReminder('ఆదివారం సాయంత్రం 5 గంటలకు మొక్కలకు నీళ్లు పోయాలని గుర్తు చెయ్యి', mon)!;
      expect(r.date, DateTime(2026, 12, 6));
      expect(r.minutes, 17 * 60);
      r = parseReminder('कल सुबह 8 बजे गैस बुक करना याद दिलाना', mon)!;
      expect(r.title, 'गैस बुक करना');
      expect(r.date, DateTime(2026, 12, 1));
      expect(r.minutes, 8 * 60);
      r = parseReminder('10 तारीख को किराया देना याद दिलाना', mon)!;
      expect(r.date, DateTime(2026, 12, 10));
    });
    test('not a reminder: other commands still work', () {
      expect(parseReminder('maid did not come', mon), isNull);
      expect(parseReminder('remind me', mon), isNull); // nothing to remind
      expect(parseVoice('Gave the maid five hundred',
          [const Vendor(id: 1, name: 'Maid', presetKey: 'maid', kind: VendorKind.staff, startDate: '2026-11-01')],
          today: mon).action, VoiceAction.paid);
      expect(parseVoice('remind me to book gas tomorrow', const [], today: mon).action, VoiceAction.remind);
    });
  });

  group('to-dos', () {
    test('done; a repeating one moves on; undo', () async {
      final s = await fresh(mon);
      await s.saveTodo(Todo(title: 'Book gas', date: '2026-11-30', minutes: 540));
      await s.saveTodo(Todo(title: 'School fees', date: '2026-11-30', minutes: 1080, repeat: 'quarter'));
      expect(s.todosDue.length, 2);
      final a = s.todos.firstWhere((x) => x.title == 'Book gas');
      final before = await s.completeTodo(a);
      expect(s.todos.firstWhere((x) => x.title == 'Book gas').done, isTrue);
      await s.restoreTodo(before);
      expect(s.todos.firstWhere((x) => x.title == 'Book gas').done, isFalse);
      await s.completeTodo(s.todos.firstWhere((x) => x.title == 'School fees'));
      final fees = s.todos.firstWhere((x) => x.title == 'School fees');
      expect(fees.done, isFalse);
      expect(fees.date, '2027-02-28'); // 3 months on, short month
      expect(s.todosDue.single.title, 'Book gas');
    });
    test('reminders at their time; deleted to the bin; in backups', () async {
      final s = await fresh(mon);
      await s.saveTodo(Todo(title: 'Call plumber', date: '2026-12-01', minutes: 18 * 60));
      await s.saveTodo(Todo(title: 'Someday', date: ''));
      final alerts = s.alertsNow().where((x) => x.title.contains('Call plumber')).toList();
      expect(alerts.single.when, DateTime(2026, 12, 1, 18));
      expect(s.upcoming.map((u) => u.title), contains('Call plumber'));
      final file = encodeBackup(vendors: const [], entries: const [], payments: const [],
          todos: s.todos, lang: 'en', exportedAt: mon);
      expect(parseBackup(file).todos!.length, 2);
      final bin = await s.deleteTodo(s.todos.first);
      expect(s.todos.length, 1);
      await s.restoreFromBin(bin);
      expect(s.todos.length, 2);
    });
  });

  group('category budgets', () {
    test('spent per kind; 80% and crossed; dismissed for the month', () async {
      final s = await fresh(DateTime(2026, 11, 23));
      await s.setCategoryBudget('food', 3000);
      await s.setCategoryBudget('groceries', 5000);
      await s.saveExpense(Expense(date: '2026-11-10', category: 'food', amount: 2450));
      await s.saveGroceryList(GroceryList(date: '2026-11-12', lines: [], total: 1000));
      expect(s.spentOn('food', s.now()), 2450);
      expect(s.spentOn('groceries', s.now()), 1000);
      final near = s.budgetsNearLimit;
      expect(near.single.$1, 'food'); // 82%; groceries only 20%
      await s.dismissNudge('budget-food-2026-11-80');
      expect(s.budgetsNearLimit, isEmpty);
      await s.saveExpense(Expense(date: '2026-11-20', category: 'food', amount: 700));
      expect(s.budgetsNearLimit.single.$2, 3150); // crossed: shows again
      await s.setCategoryBudget('food', 0);
      expect(s.categoryBudgets.containsKey('food'), isFalse);
    });
  });

  test('calendar events by day', () async {
    final s = await fresh(mon);
    await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
        salary: 5000, startDate: '2026-11-01'));
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 28, since: '2026-11-01'));
    await s.saveBill(RecurringBill(category: 'gas', everyDays: 10, lastPaid: '2026-11-25', since: '2026-11-01'));
    await s.saveAppliance(Appliance(name: 'AC', serviceMonths: 6, lastService: '2026-06-15', since: '2026-01-01'));
    await s.saveTodo(Todo(title: 'Book gas', date: '2026-12-02'));
    final dec = s.eventsIn(DateTime(2026, 12));
    expect(dec[1]!.map((e) => e.kind), contains('pay'));
    expect(dec[28]!.single.kind, 'billLater'); // November's is still unpaid: this one is next
    expect(dec[5]!.single.title, 'Gas'); // every 10 days: 5, 15, 25
    expect(dec[15]!.map((e) => e.kind), containsAll(['billLater', 'service']));
    expect(dec[25]!.first.kind, 'billLater');
    expect(dec[5]!.single.kind, 'bill'); // the gas refill due now
    expect(dec[2]!.single.title, 'Book gas');
  });
}
