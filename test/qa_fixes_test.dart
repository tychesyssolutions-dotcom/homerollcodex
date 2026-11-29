// Gaps found in QA, each with a test so they stay fixed.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/vault.dart';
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

  test('a bill payment brought back from the bin marks the bill paid again', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 5, since: '2026-11-01'));
    final e = await s.payBill(s.bills.single, 15000);
    expect(s.bills.single.lastPaid, '2026-11-30');
    final bin = await s.deleteExpense(e);
    expect(s.bills.single.lastPaid, ''); // due again
    await s.restoreFromBin(bin);
    expect(s.expenses.single.amount, 15000);
    expect(s.bills.single.lastPaid, '2026-11-30'); // paid again
  });

  test('an overdue repeating to-do, done late, moves to its next future date', () async {
    final s = await fresh(DateTime(2026, 11, 30, 10));
    await s.saveTodo(Todo(title: 'Water plants', date: '2026-11-08', repeat: 'week'));
    await s.completeTodo(s.todos.single);
    // 8 Nov + weeks: 15, 22, 29 (past) → 6 Dec.
    expect(s.todos.single.date, '2026-12-06');
    expect(s.todosDue, isEmpty);
  });
}
