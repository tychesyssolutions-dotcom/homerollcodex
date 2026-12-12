// Store screenshots only: fills a demo household on the first launch, then
// starts the real app. Not part of the app (outside lib/), so release builds
// never include it.
//
//   flutter run -t tool/screenshots/demo_main.dart --dart-define=DEMO_LANG=te
//
// Data is placed around today's date so the screens look current.
import 'package:flutter/widgets.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/main.dart' as app;
import 'package:ghar_hisab/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lang = String.fromEnvironment('DEMO_LANG', defaultValue: 'en');
const _simple = bool.fromEnvironment('DEMO_SIMPLE');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final t = DateTime.now();
  String d(int day, [int back = 0]) => ymd(DateTime(t.year, t.month - back, day));
  await prefs.setString('lang', _lang);
  await prefs.setBool('simpleMode', _simple);
  if (prefs.getBool('demoSeeded') != true) {
    await prefs.setBool('onboarded', true);
    await prefs.setString('userName', 'Lakshmi');
    await prefs.setString('homeName', 'Sharma family');
    await prefs.setBool('voiceOut', false);
    await prefs.setBool('alertPermAsked', true); // no reminder prompt in the pictures
    await prefs.setString('lastBackup', t.toIso8601String());
    await prefs.setString('firstUse', DateTime(t.year, t.month - 1, 1).toIso8601String());
    await prefs.setDouble('monthlyBudget', 95000);
    final s = await AppState.openWith(await AppDb.open(), prefs);
    final start = d(1, 1);
    await s.addVendor(Vendor(name: 'Milk', presetKey: 'milk', person: 'Suresh',
        kind: VendorKind.delivery, rate: 64, defaultQty: 1, unit: 'L', startDate: start,
        phone: '9848012345', upiId: 'suresh@okaxis'));
    await s.addVendor(Vendor(name: 'Maid', presetKey: 'maid', person: 'Kamala',
        kind: VendorKind.staff, salary: 5000, paidLeaves: 2, weeklyOff: 7, startDate: start));
    await s.addVendor(Vendor(name: 'Driver', presetKey: 'driver', person: 'Ramesh',
        kind: VendorKind.staff, salary: 15000, paidLeaves: 2, startDate: start));
    await s.addVendor(Vendor(name: 'Water', presetKey: 'water', kind: VendorKind.delivery,
        rate: 30, defaultQty: 1, unit: 'can', workDays: 2 | 8 | 32, startDate: start));
    await s.addVendor(Vendor(name: 'Newspaper', presetKey: 'newspaper', kind: VendorKind.fixed,
        rate: 320, startDate: start));
    await s.addVendor(Vendor(name: 'Dhobi', presetKey: 'dhobi', kind: VendorKind.dhobi,
        rate: 12, unit: 'pc', startDate: start));
    final milk = s.vendors.firstWhere((v) => v.presetKey == 'milk');
    final maid = s.vendors.firstWhere((v) => v.presetKey == 'maid');
    final driver = s.vendors.firstWhere((v) => v.presetKey == 'driver');
    final dhobi = s.vendors.firstWhere((v) => v.presetKey == 'dhobi');
    // Last month: settled.
    for (final day in [6, 19]) {
      await s.setDay(milk, DateTime(t.year, t.month - 1, day), DayStatus.skipped);
    }
    await s.setDay(maid, DateTime(t.year, t.month - 1, 12), DayStatus.skipped);
    // This month so far.
    await s.setDay(milk, DateTime(t.year, t.month, 4), DayStatus.came, qty: 2);
    if (t.day > 8) await s.setDay(milk, DateTime(t.year, t.month, 8), DayStatus.skipped);
    if (t.day > 3) await s.setDay(maid, DateTime(t.year, t.month, 3), DayStatus.skipped);
    await s.setDay(driver, t, DayStatus.skipped);
    for (final (day, n) in [(2, 14), (9, 11)]) {
      if (t.day >= day) await s.setDay(dhobi, DateTime(t.year, t.month, day), DayStatus.given, qty: n.toDouble());
    }
    final lastMonth = DateTime(t.year, t.month - 1);
    for (final v in s.vendors) {
      final b = s.billFor(v, lastMonth);
      final due = b.gross + b.extrasTotal;
      if (due > 0) {
        await s.addPayment(v, lastMonth, due, PaymentKind.settlement,
            note: v.presetKey == 'milk' ? 'UPI' : '', paidOn: DateTime(t.year, t.month, 0));
      }
    }
    await s.addPayment(maid, DateTime(t.year, t.month), 1000, PaymentKind.advance,
        paidOn: DateTime(t.year, t.month, 5));
    // Bills, a card and a loan.
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1450, dueDay: 18, since: start));
    await s.saveBill(RecurringBill(category: 'rent', amount: 18000, dueDay: 5, since: start, autoPay: true));
    await s.saveBill(RecurringBill(category: 'phone', name: 'Airtel fiber', amount: 799, dueDay: 22, since: start));
    await s.saveBill(RecurringBill(category: 'gas', amount: 905, everyDays: 45, since: start));
    await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', name: 'Millennia', ref: '4821',
        stmtDay: 3, dueDay: 23, since: start));
    await s.saveBill(RecurringBill(category: 'emi', loanKind: 'car', bank: 'SBI', name: 'Car loan',
        amount: 12400, dueDay: 10, since: start, autoPay: true, emiTotal: 60, emiBefore: 14));
    // Last month's bills and expenses were paid, so this month compares
    // with a normal month.
    for (final b in s.bills.where((b) => !b.isCard && b.category != 'gas').toList()) {
      await s.payBill(b, b.amount, method: 'upi',
          paidOn: DateTime(t.year, t.month - 1, b.dueDay.clamp(1, 28)));
    }
    for (final (day, cat, amt) in [(3, 'petrol', 1300.0), (9, 'medicine', 820.0), (14, 'food', 2200.0),
        (18, 'phone', 299.0), (21, 'petrol', 900.0), (25, 'travel', 3400.0)]) {
      await s.saveExpense(Expense(date: d(day, 1), category: cat, amount: amt, method: 'upi'));
    }
    final card = s.bills.firstWhere((b) => b.isCard);
    await s.setStatement(card, 14860, 743);
    // Expenses.
    for (final (day, cat, amt, note) in [
      (2, 'petrol', 500.0, ''), (4, 'medicine', 640.0, 'Apollo'), (6, 'food', 1850.0, 'Sunday lunch'),
      (7, 'phone', 299.0, ''), (9, 'petrol', 800.0, ''), (10, 'school', 2400.0, 'Books'),
    ]) {
      if (t.day >= day) {
        await s.saveExpense(Expense(date: d(day), category: cat, amount: amt, note: note,
            method: day.isEven ? 'upi' : 'cash'));
      }
    }
    await s.saveGroceryList(GroceryList(date: d(3), total: 2380, paid: true, lines: [
      GroceryLine(key: 'toor', qty: '1 kg', price: 168),
      GroceryLine(key: 'sunflower', qty: '1 L', price: 155),
      GroceryLine(name: 'Basmati rice', qty: '5 kg', price: 640),
    ]));
    await prefs.setBool('demoSeeded', true);
  }
  await app.main();
}
