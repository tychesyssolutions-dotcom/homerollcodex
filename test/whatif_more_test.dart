// What if for loans, cards and the year ahead: the arithmetic, checked
// against known values, and "Make it real" through the screens.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/whatif_more.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:ghar_hisab/whatif.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  await s.ensureMonth(t);
  return s;
}

void main() {
  sqfliteFfiInit();

  group('loan arithmetic', () {
    test('EMI: ₹5 lakh, 10.5%, 5 years = ₹10,747 (bank calculators agree)', () {
      expect(emiFor(500000, 10.5, 60), closeTo(10747, 1));
      expect(emiFor(500000, 10.5, 84), closeTo(8431, 1));
      expect(emiFor(120000, 0, 12), 10000);
    });

    test('what is left on a loan; paying it off at the EMI takes exactly the EMIs left', () {
      final bal = loanBalance(10747, 10.5, 60);
      expect(bal, closeTo(500000, 50));
      final r = payOff(bal, 10.5, payment: 10747);
      expect(r.months, 60);
      expect(r.interest, closeTo(144820, 100));
    });

    test('paying extra ends it sooner with less interest; too little never ends', () {
      final bal = loanBalance(8400, 9.5, 42);
      final normal = payOff(bal, 9.5, payment: 8400);
      final extra = payOff(bal, 9.5, payment: 10400);
      expect(extra.months, lessThan(normal.months));
      expect(extra.interest, lessThan(normal.interest));
      expect(payOff(100000, 24, payment: 1000).months, -1); // 2,000 interest a month
    });

    test('card: only the minimum takes years and costs far more', () {
      final min = payOff(18450, 42, minPct: 5, minFloor: 200);
      final plan = payOff(18450, 42, payment: 3000);
      expect(min.months, greaterThan(24));
      expect(plan.months, 8); // 3.5% a month: ₹3,000 clears ₹18,450 in 8 months
      expect(min.interest, greaterThan(plan.interest * 3));
    });
  });

  test('what if a bill goes up, or someone is let go', () {
    const maid = Vendor(id: 1, name: 'Maid', kind: VendorKind.staff, salary: 5000, startDate: '2026-01-01');
    final r = whatIf(const WiMonth(helpers: 5000, expenses: 3000), [
      const WiChange(WiKind.bill, 1380, billId: 1, was: 1200),
      const WiChange(WiKind.letGo, 0, vendorId: 1),
    ], [maid], DateTime(2026, 12, 1));
    expect(r.after.expenses, 3180);
    expect(r.after.helpers, 0);
    expect(r.perMonth, -4820);
  });

  test('next 12 months: usual costs, a loan ending, a renewal, last year high', () async {
    final s = await fresh(DateTime(2026, 12, 1));
    await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, salary: 5000, startDate: '2026-01-01'));
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1200, dueDay: 5, since: '2026-11-30'));
    await s.saveBill(RecurringBill(category: 'emi', loanKind: 'app', bank: 'KreditBee', amount: 2100,
        dueDay: 3, since: '2026-11-30', emiTotal: 3, emiBefore: 0));
    await s.saveDocument(HomeDoc(title: 'Health insurance', kind: 'insurance', renewDate: '2027-03-08'));
    for (final m in [9, 10, 11]) {
      await s.saveExpense(Expense(date: '2026-$m-10', category: 'food', amount: 2000));
    }
    await s.saveExpense(Expense(date: '2026-03-10', category: 'school', amount: 18000));
    final f = s.forecast();
    expect(f, hasLength(12));
    expect(f.first.month, DateTime(2027, 1));
    expect(f.first.usual, 5000 + 1200 + 2100 + 2000);
    expect(f[1].items.single.text, contains('KreditBee')); // Feb: last EMI
    expect(f[2].usual, 5000 + 1200 + 2000); // March: loan finished
    final mar = f[2].items.map((x) => x.text).join(' | ');
    expect(mar, contains('Health insurance'));
    expect(mar, contains('School, fees was high last March'));
    expect(f[2].extra, 16000);
  });

  Future<AppState> screen(WidgetTester t, Widget w, Future<void> Function(AppState) seed) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 12, 1, 10));
      await seed(s);
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: w)));
    await t.pump();
    return s;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f, warnIfMissed: false);
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    await t.pumpAndSettle();
  }

  testWidgets('typing loan amount refreshes EMI and action without another selection', (t) async {
    await screen(t, const LoanCalcScreen(), (_) async {});
    await t.enterText(find.byType(TextFormField).first, '100000');
    await t.pumpAndSettle();
    expect(find.text('₹2,149'), findsWidgets);
    expect(find.text('₹10,747'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('typing extra payment refreshes prepayment action', (t) async {
    await screen(t, const PrepayScreen(), (s) => s.saveBill(RecurringBill(
        category: 'emi', loanKind: 'car', bank: 'HDFC', amount: 8400, dueDay: 10,
        since: '2026-12-01', emiTotal: 60, emiBefore: 18)));
    await t.enterText(find.byType(TextFormField).first, '3000');
    await t.pumpAndSettle();
    expect(find.textContaining('Make it real: EMI ₹11,400'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('typing card balance and plan updates results and reminder action', (t) async {
    await screen(t, const CardMinScreen(), (_) async {});
    await t.enterText(find.byType(TextFormField).first, '12000');
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).last, '2000');
    await t.pumpAndSettle();
    expect(find.textContaining('Remind me to pay ₹2,000'), findsOneWidget);
    expect(find.textContaining('PAY IT ALL NOW · ₹12,000'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('take a loan: EMI shown; Make it real opens the EMI filled in', (t) async {
    final s = await screen(t, const LoanCalcScreen(), (_) async {});
    expect(find.text('₹10,747'), findsWidgets);
    await tap(t, find.text('✓ Make it real: add this EMI'));
    await t.enterText(find.byType(TextField).at(0), 'HDFC');
    await tap(t, find.text('Save'));
    final b = s.loans.single;
    expect((b.loanKind, b.amount, b.emiTotal), ('personal', 10747.0, 60));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('pay extra on the car loan: Make it real raises the EMI and shortens it', (t) async {
    final s = await screen(t, const PrepayScreen(), (s) => s.saveBill(RecurringBill(
        category: 'emi', loanKind: 'car', bank: 'HDFC', amount: 8400, dueDay: 10,
        since: '2026-12-01', emiTotal: 60, emiBefore: 18)));
    expect(find.textContaining('EMIs fewer'), findsOneWidget);
    await tap(t, find.textContaining('Make it real: EMI ₹10,400'));
    await tap(t, find.text('Save'));
    final b = s.loans.single;
    expect(b.amount, 10400);
    expect(b.emiTotal, lessThan(60));
    expect(b.emiTotal, greaterThan(18));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('card minimum: uses the real bill; Remind me sets a monthly to-do', (t) async {
    final s = await screen(t, const CardMinScreen(), (s) async {
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', ref: '1234', stmtDay: 25,
          dueDay: 13, since: '2026-11-01'));
      await s.setStatement(s.cards.single, 18450, 920);
    });
    await t.pumpAndSettle();
    expect(find.text('18450'), findsOneWidget);
    expect(find.text('₹0 interest'), findsOneWidget);
    await tap(t, find.textContaining('Remind me to pay'));
    expect(s.todos.single.repeat, 'month');
    expect(s.todos.single.title, contains('HDFC'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
