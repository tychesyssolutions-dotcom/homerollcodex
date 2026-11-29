import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/voice_parse.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final today = DateTime(2026, 11, 27);

  test('monthly bill: due this month until paid, then next month', () {
    final b = RecurringBill(category: 'electricity', dueDay: 30, since: '2026-11-01');
    expect(b.nextDue(today), DateTime(2026, 11, 30));
    expect(b.daysLeft(today), 3);
    b.lastPaid = '2026-11-27';
    expect(b.nextDue(today), DateTime(2026, 12, 30));
  });

  test('gas every 45 days counts from the last payment', () {
    final g = RecurringBill(category: 'gas', everyDays: 45, lastPaid: '2026-10-21', since: '2026-10-01');
    expect(g.nextDue(today), DateTime(2026, 12, 5));
    expect(billsDueSoon([g], today), isEmpty); // 8 days away
    expect(billsDueSoon([g], DateTime(2026, 11, 30)).single, g);
  });

  test('spend by category for a month', () {
    final all = [
      Expense(date: '2026-11-27', category: 'petrol', amount: 500),
      Expense(date: '2026-11-02', category: 'petrol', amount: 400),
      Expense(date: '2026-10-30', category: 'petrol', amount: 999),
      Expense(date: '2026-11-10', category: 'food', amount: 1250),
    ];
    expect(spendByCategory(all, DateTime(2026, 11)), {'petrol': 900, 'food': 1250});
    expect(expenseSpend(all, DateTime(2026, 11)), 2150);
  });

  test('speech: category and amount in any language', () {
    var r = parseExpenseSpeech('పెట్రోల్ ఐదు వందలు', parseNumber);
    expect(r.category, 'petrol');
    expect(r.amount, 500);
    r = parseExpenseSpeech('बिजली बिल 1240', parseNumber);
    expect(r.category, 'electricity');
    expect(r.amount, 1240);
    r = parseExpenseSpeech('auto 120', parseNumber);
    expect(r.category, 'travel');
  });

  test('paying a bill records the expense, counts in spend, undo puts it back; backup keeps both', () async {
    SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => today;
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 30, since: '2026-11-01'));
    expect(s.billsDue.length, 1);
    final b = s.bills.single;
    final e = await s.payBill(b, 1240);
    expect(s.billsDue, isEmpty);
    expect(s.totalSpend(DateTime(2026, 11)), 1240);
    await s.undoPayBill(b, e);
    expect(s.billsDue.length, 1);
    expect(s.expenses, isEmpty);

    await s.saveExpense(Expense(date: '2026-11-27', category: 'petrol', amount: 500));
    final text = await exportBackup(db, lang: 'en', now: today);
    final data = parseBackup(text);
    expect(data.expenses!.single.amount, 500);
    expect(data.bills!.single.dueDay, 30);
  });
}
