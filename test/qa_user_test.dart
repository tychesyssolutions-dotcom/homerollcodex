// A family's everyday use, checked the way they would check it: is the
// money right, does it come back the same, is nothing counted twice?
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/backup.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

late AppDb lastDb;

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = lastDb = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  await s.ensureMonth(t);
  return s;
}

const maid = Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff, salary: 3000,
    paidLeaves: 2, startDate: '2026-10-01');
const milk = Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery, rate: 60,
    defaultQty: 1, unit: 'L', startDate: '2026-11-01');

void main() {
  sqfliteFfiInit();

  test('deleting and restoring final instalment reopens then settles its bill', () async {
    final s = await fresh(DateTime(2026, 12, 3));
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1240,
        dueDay: 3, since: '2026-12-01'));
    await s.payBill(s.bills.single, 500, billTotal: 1240);
    final finalPayment = await s.payBill(s.bills.single, 740, billTotal: 1240);
    final bin = await s.deleteExpense(finalPayment);
    expect(s.billLeft(s.bills.single), 740);
    expect(s.bills.single.nextDue(s.now()), DateTime(2026, 12, 3));
    await s.restoreFromBin(bin);
    expect(s.billLeft(s.bills.single), 0);
    expect(s.bills.single.nextDue(s.now()), DateTime(2027, 1, 3));
  });

  test('editing settled payment amount updates the recurring balance', () async {
    final s = await fresh(DateTime(2026, 12, 3));
    await s.saveBill(RecurringBill(category: 'rent', amount: 1200,
        dueDay: 3, since: '2026-12-01'));
    final paid = await s.payBill(s.bills.single, 1200);
    paid.amount = 500;
    await s.saveExpense(paid);
    expect(s.billLeft(s.bills.single), 700);
  });

  test('editing counted card repayment keeps its spending exclusion', () async {
    final s = await fresh(DateTime(2026, 12, 3));
    await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', ref: '1234',
        counts: false, stmtDay: 1, dueDay: 20, since: '2026-11-01'));
    await s.setStatement(s.cards.single, 1200, 100);
    final paid = await s.payCard(s.cards.single, 1200);
    paid.amount = 500;
    paid.category = 'card';
    await s.saveExpense(paid);
    expect(s.expenses.single.category, cardRepay);
    expect(s.cardNow(s.cards.single).left, 700);
  });

  test('quantity and note edits preserve daily unpaid status', () async {
    final s = await fresh(DateTime(2026, 12, 3));
    await s.addVendor(milk.copyWith(paysDaily: true));
    final v = s.vendors.single;
    await s.setDay(v, s.now(), DayStatus.came);
    await s.setDayUnpaid(v, s.now(), true);
    await s.setDay(v, s.now(), DayStatus.came, qty: 2, note: 'Extra');
    expect(s.entryFor(v, s.now())!.unpaid, isTrue);
  });


  test('link an existing electricity expense and undo without losing the original', () async {
    final s = await fresh(DateTime(2026, 12, 2));
    await s.saveExpense(Expense(date: '2026-12-01', category: 'electricity',
        amount: 1240, method: 'upi', note: 'Original'));
    final original = s.expenses.single;
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1240,
        dueDay: 2, since: '2026-12-01'));
    final bill = s.bills.single;
    final payment = await s.payBill(bill, 1240, existing: original);
    expect(s.expenses.length, 1);
    expect(s.expenses.single.billId, bill.id);
    expect(s.expenses.single.date, original.date);
    await s.undoPayBill(bill, payment);
    expect(s.expenses.length, 1);
    expect(s.expenses.single.billId, isNull);
    expect(s.expenses.single.note, 'Original');
  });


  test('partial bill payment preserves its date and remaining balance after reload', () async {
    final s = await fresh(DateTime(2026, 12, 2));
    await s.saveBill(RecurringBill(category: 'electricity', amount: 1240,
        dueDay: 15, since: '2026-12-01'));
    await s.payBill(s.bills.single, 500, billTotal: 1240,
        paidOn: DateTime(2026, 12, 1), method: 'upi');
    await s.reloadFromDb();
    expect(s.expenses.single.date, '2026-12-01');
    expect(s.billLeft(s.bills.single), 740);
    expect(s.bills.single.lastPaid, isEmpty);
  });

  test('a recurring bill starts in the selected future month', () {
    final b = RecurringBill(category: 'rent', amount: 12000,
        dueDay: 1, since: '2027-03-01');
    expect(b.nextDue(DateTime(2026, 12, 1)), DateTime(2027, 3, 1));
  });


  test('calendar spending splits a cross-month milk bill and includes a bonus once', () async {
    final s = await fresh(DateTime(2026, 12, 2));
    await s.addVendor(milk.copyWith(startDate: '2026-11-10', billStartDay: 10));
    final v = s.vendors.single;
    await s.addPayment(v, DateTime(2026, 11), 500, PaymentKind.extra);
    expect(s.totalSpend(DateTime(2026, 11)), 21 * 60);
    expect(s.totalSpend(DateTime(2026, 12)), 2 * 60 + 500);
    final p = await s.recordPaid(v, 100, paidOn: DateTime(2026, 12, 1));
    expect(p.date, '2026-12-01');
  });

  test('bulk undo restores the start date and prior attendance', () async {
    final s = await fresh(DateTime(2026, 12, 2));
    await s.addVendor(milk);
    final undo = await s.markDays([DayEntry(vendorId: s.vendors.single.id!,
        date: '2026-10-30', status: DayStatus.skipped)], earlierStart: '2026-10-30');
    expect(s.vendors.single.startDate, '2026-10-30');
    await s.undoMarkDays(undo);
    expect(s.vendors.single.startDate, milk.startDate);
  });

  test('monthly tasks return to their original day after February', () async {
    final s = await fresh(DateTime(2027, 1, 31));
    await s.saveTodo(Todo(title: 'Rent', date: '2027-01-31', repeat: 'month'));
    await s.completeTodo(s.todos.single);
    expect(s.todos.single.date, '2027-02-28');
    await s.completeTodo(s.todos.single);
    expect(s.todos.single.date, '2027-03-31');
  });

  test('settling before the first EMI stops future debits and the forecast', () async {
    final s = await fresh(DateTime(2026, 12, 1));
    await s.saveBill(RecurringBill(category: 'emi', loanKind: 'car', since: '2026-12-01',
        dueDay: 15, autoPay: true, amount: 2000, emiTotal: 12));
    final settled = RecurringBill.fromMap(s.loans.single.toMap())..loanClosed = true..emiTotal = 0;
    await s.recordPrepayment(settled, Expense(date: '2026-12-01', category: 'emi', amount: 20000));
    s.now = () => DateTime(2027, 1, 16);
    await s.applyAutoBills();
    expect(s.loanDone(s.loans.single), isTrue);
    expect(s.expenses.length, 1);
  });


  test('maid stops, comes back: the days away are not paid from her leaves', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(maid);
    await s.stopVendor(s.vendors.single, DateTime(2026, 11, 10));
    await s.restartVendor(s.vendors.single, DateTime(2026, 11, 21)); // away 11–20
    final b = s.billFor(s.vendors.single, DateTime(2026, 11));
    expect(b.gross, 2000); // 20 of 30 days
  });

  test('milk stopped, coming again from a later date: the days until then are not charged',
      () async {
    final s = await fresh(DateTime(2026, 11, 20));
    await s.addVendor(milk);
    await s.stopVendor(s.vendors.single, DateTime(2026, 11, 15));
    await s.restartVendor(s.vendors.single, DateTime(2026, 11, 26)); // away 16–25
    s.now = () => DateTime(2026, 11, 30);
    await s.reloadFromDb();
    expect(s.billFor(s.vendors.single, DateTime(2026, 11)).gross, 20 * 60);
  });

  test('milk price changes on the 16th: the bill uses both prices', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    await s.setPrice(s.vendors.single, 64, DateTime(2026, 11, 16));
    expect(s.billFor(s.vendors.single, DateTime(2026, 11)).gross, 15 * 60 + 15 * 64);
  });

  test('half a litre one day, none another', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(milk);
    final v = s.vendors.single;
    await s.setDay(v, DateTime(2026, 11, 3), DayStatus.came, qty: 0.5);
    await s.setDay(v, DateTime(2026, 11, 4), DayStatus.skipped);
    expect(s.billFor(v, DateTime(2026, 11)).gross, 28 * 60 + 30);
  });

  test('pay the maid, then delete that payment: owed again', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(maid);
    final v = s.vendors.single;
    final before = s.outstandingFor(v);
    final p = await s.recordPaid(v, 3000, periodMonth: DateTime(2026, 10));
    expect(s.outstandingFor(v), before - 3000);
    await s.deletePayment(p);
    expect(s.outstandingFor(v), before);
  });

  test('delete a helper and bring them back: same money owed', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(maid);
    final v = s.vendors.single;
    await s.setDay(v, DateTime(2026, 11, 5), DayStatus.skipped);
    await s.recordPaid(v, 1000);
    final owed = s.outstandingFor(v);
    final undo = await s.deleteVendorUndoable(v);
    expect(s.vendors, isEmpty);
    expect(s.totalDueNow(), 0);
    await undo();
    expect(s.outstandingFor(s.vendors.single), owed);
  });

  test('backup and restore: everything comes back, settings too', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(maid);
    await s.recordPaid(s.vendors.single, 500);
    await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 1, since: '2026-11-01'));
    await s.payBill(s.bills.single, 15000);
    await s.saveExpense(Expense(date: '2026-11-20', category: 'petrol', amount: 500));
    await s.saveTodo(Todo(title: 'Gas', date: '2026-12-02'));
    await s.setMonthlyBudget(20000);
    await s.setCategoryBudget('petrol', 2000);
    final p = await SharedPreferences.getInstance();
    final text = await exportBackup(lastDb, lang: 'en', now: s.now(), prefs: {
      for (final k in backupPrefKeys.keys)
        if (p.get(k) != null) k: p.get(k)!,
    });
    final owed = s.outstandingFor(s.vendors.single);
    final due = s.bills.single.nextDue(s.now());

    final t = await fresh(DateTime(2026, 11, 30));
    await t.restore(parseBackup(text));
    expect(t.outstandingFor(t.vendors.single), owed);
    expect(t.bills.single.nextDue(t.now()), due);
    expect(t.expenses, hasLength(2));
    expect(t.todos.single.title, 'Gas');
    expect(t.monthlyBudget, 20000);
    expect(t.categoryBudgets['petrol'], 2000);
  });

  test('grocery bill not paid: owed; paid: not owed, still spent', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    final g = await s.saveGroceryList(
        GroceryList(date: '2026-11-28', lines: const [], total: 1800, paid: false));
    expect(s.totalDueNow(), 1800);
    g.paid = true;
    await s.saveGroceryList(g);
    expect(s.totalDueNow(), 0);
    expect(s.totalSpend(DateTime(2026, 11)), 1800);
  });

  test('"same every month" is written once a month, however often the app opens', () async {
    final s = await fresh(DateTime(2026, 11, 10));
    final e = Expense(date: '2026-11-10', category: 'internet', amount: 699);
    await s.saveExpense(e);
    await s.startRepeat(e);
    s.now = () => DateTime(2026, 12, 1, 8);
    await s.applyRepeats();
    await s.applyRepeats();
    await s.reloadFromDb();
    expect(s.expenses.where((x) => x.category == 'internet'), hasLength(2));
  });

  test('delete a helper\'s salary month that was paid: nothing goes negative', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(maid);
    final v = s.vendors.single;
    await s.recordPaid(v, 9000); // paid ahead
    expect(s.totalDueNow(), 0); // credit, never negative
  });

  test('maid absent on her weekly off: no salary cut', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, salary: 3000,
        weeklyOff: 7, startDate: '2026-11-01'));
    await s.setDay(s.vendors.single, DateTime(2026, 11, 1), DayStatus.skipped); // a Sunday
    expect(s.billFor(s.vendors.single, DateTime(2026, 11)).gross, 3000);
  });

  test('one day absent, no paid leaves, whole rupees: ₹4,833', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.setWholeRupees(true);
    await s.addVendor(const Vendor(name: 'Cook', kind: VendorKind.staff, salary: 5000,
        startDate: '2026-11-01'));
    await s.setDay(s.vendors.single, DateTime(2026, 11, 9), DayStatus.skipped);
    expect(s.billFor(s.vendors.single, DateTime(2026, 11)).due, 4833);
  });

  test('bill from the 10th: the earlier bill and the running one add up', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Driver', kind: VendorKind.staff, salary: 3100,
        billStartDay: 10, startDate: '2026-10-10'));
    final v = s.vendors.single;
    expect(s.currentPeriodMonth(v), DateTime(2026, 11));
    expect(s.previousBalanceFor(v, DateTime(2026, 11)), 3100); // 10 Oct – 9 Nov
    expect(s.payDue[v], 3100);
    await s.recordPaid(v, 3100, periodMonth: DateTime(2026, 10));
    expect(s.payDue, isEmpty);
  });

  test('milk paid on delivery: nothing owed, except the day marked not paid', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Milk', kind: VendorKind.delivery, rate: 60,
        defaultQty: 1, unit: 'L', paysDaily: true, startDate: '2026-11-01'));
    final v = s.vendors.single;
    expect(s.outstandingFor(v), 0);
    await s.setDayUnpaid(v, DateTime(2026, 11, 12), true);
    expect(s.outstandingFor(v), 60);
    expect(s.totalSpend(DateTime(2026, 11)), 1800);
  });

  test('dhobi: 12 given, 10 back → 2 pending; billed for 12', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Iron', kind: VendorKind.dhobi, rate: 10,
        startDate: '2026-11-01'));
    final v = s.vendors.single;
    await s.addDhobi(v, DayStatus.given, 12);
    await s.addDhobi(v, DayStatus.returned, 10);
    expect(s.dhobiPendingFor(v), 2);
    expect(s.outstandingFor(v), 120);
  });

  test('a helper starting next week is not on Today yet, and owes nothing', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Cook', kind: VendorKind.staff, salary: 6000,
        startDate: '2026-12-05'));
    expect(s.hasStarted(s.vendors.single), isFalse); // Today: "Starts on 5 Dec", nothing to mark
    expect(s.totalDueNow(), 0);
  });

  test('an advance in the middle of the month comes off the month\'s pay', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.addVendor(const Vendor(name: 'Cook', kind: VendorKind.staff, salary: 6000,
        startDate: '2026-11-01'));
    final v = s.vendors.single;
    await s.addPayment(v, DateTime(2026, 11), 1000, PaymentKind.advance);
    expect(s.outstandingFor(v), 5000);
  });

  test('a bill deleted: its reminder goes; brought back: it returns', () async {
    final s = await fresh(DateTime(2026, 11, 30));
    await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 1, since: '2026-11-01'));
    expect(s.billsDue, hasLength(1));
    final bin = await s.deleteBill(s.bills.single);
    expect(s.billsDue, isEmpty);
    expect(s.upcoming, isEmpty);
    await s.restoreFromBin(bin);
    expect(s.billsDue, hasLength(1));
  });

  test('more paid leaves from now: last month\'s paid bill doesn\'t reopen', () async {
    final s = await fresh(DateTime(2026, 11, 3));
    await s.addVendor(const Vendor(name: 'Maid', kind: VendorKind.staff, salary: 3000,
        startDate: '2026-10-01'));
    final v = s.vendors.single;
    await s.setDay(v, DateTime(2026, 10, 7), DayStatus.skipped);
    await s.setDay(v, DateTime(2026, 10, 8), DayStatus.skipped);
    await s.recordPaid(v, s.billFor(v, DateTime(2026, 10)).due, periodMonth: DateTime(2026, 10));
    expect(s.payDue, isEmpty);
    await s.updateVendor(s.vendors.single.copyWith(paidLeaves: 2));
    expect(s.payDue, isEmpty); // October stays settled
    expect(s.billFor(s.vendors.single, DateTime(2026, 10)).deduction, 194); // 2 of 31 days, whole rupees
  });

  test('milk now 2 L a day: last month\'s paid bill stays at 1 L, this month uses 2 L', () async {
    final s = await fresh(DateTime(2026, 12, 3));
    await s.addVendor(milk);
    final v = s.vendors.single;
    await s.recordPaid(v, 1800, periodMonth: DateTime(2026, 11));
    await s.updateVendor(v.copyWith(defaultQty: 2));
    await s.updateVendor(s.vendors.single.copyWith(defaultQty: 1.5)); // changed again
    final now = s.vendors.single;
    expect(s.payDue, isEmpty);
    expect(s.billFor(now, DateTime(2026, 11)).gross, 1800);
    expect(s.billFor(now, DateTime(2026, 12)).gross, 3 * 1.5 * 60);
    // Kept through backup.
    final back = Vendor.fromMap(now.toMap());
    expect(back.termsFor(DateTime(2026, 11)).defaultQty, 1);
  });

  test('a bill paid, then its amount edited: the payment stays as paid', () async {
    final s = await fresh(DateTime(2026, 11, 3));
    await s.saveBill(RecurringBill(category: 'rent', amount: 15000, dueDay: 5, since: '2026-11-01'));
    await s.payBill(s.bills.single, 15000);
    final b = s.bills.single..amount = 16000;
    await s.saveBill(b);
    expect(s.billsDue, isEmpty);
    expect(s.expenses.single.amount, 15000);
  });

  group('several bills of one kind', () {
    Future<AppState> three() async {
      final s = await fresh(DateTime(2026, 11, 30, 8));
      for (final (n, a) in [('Home', 1200.0), ('Parents\' house', 800.0), ('Shop', 1450.0)]) {
        await s.saveBill(RecurringBill(
            category: 'electricity', name: n, amount: a, dueDay: 1, since: '2026-11-29'));
      }
      return s;
    }

    test('one notification for the same day, naming each', () async {
      final s = await three();
      final a = s.alertsNow().where((x) => x.title.contains('Electricity')).toList();
      expect(a, hasLength(1));
      expect(a.single.title, contains('3 Electricity bills'));
      expect(a.single.body, 'Home ₹1,200 · Parents\' house ₹800 · Shop ₹1,450');
    });

    test('full titles say the kind; paying one leaves the others due', () async {
      final s = await three();
      expect(s.bills.first.fullTitle('en'), 'Electricity · Home');
      await s.payBill(s.bills.firstWhere((b) => b.name == 'Shop'), 1450);
      expect(s.billsDue.map((b) => b.name), unorderedEquals(['Home', 'Parents\' house']));
      expect(s.expenses.single.note, 'Shop');
    });

    test('two look-alike bills: asked to name them, until they are', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveBill(RecurringBill(category: 'gas', everyDays: 30, since: '2026-11-01'));
      await s.saveBill(RecurringBill(category: 'gas', everyDays: 45, since: '2026-11-01'));
      expect(s.nudges.where((n) => n.id.startsWith('name-bills')), hasLength(1));
      final b = s.bills.first..name = 'Indane';
      await s.saveBill(b);
      expect(s.nudges.where((n) => n.id.startsWith('name-bills')), isEmpty);
    });
  });

  group('credit cards', () {
    Future<AppState> withCard(DateTime t, {bool counts = true}) async {
      final s = await fresh(t);
      await s.saveBill(RecurringBill(
          category: 'card', bank: 'HDFC', name: 'Millennia', ref: '1234', stmtDay: 3, dueDay: 21,
          since: '2026-12-01', counts: counts));
      return s;
    }

    test('the bill comes, is noted, paid in part, then in full', () async {
      final s = await withCard(DateTime(2026, 12, 1));
      final b = s.cards.single;
      expect(s.cardNow(b).state, CardState.waiting);
      s.now = () => DateTime(2026, 12, 3, 10);
      expect(s.cardNow(b).state, CardState.noteAmount);
      await s.setStatement(b, 18450, 920);
      var c = s.cardNow(s.cards.single);
      expect((c.state, c.left, c.due), (CardState.due, 18450.0, DateTime(2026, 12, 21)));
      await s.payCard(s.cards.single, 920);
      c = s.cardNow(s.cards.single);
      expect((c.state, c.left), (CardState.due, 17530.0));
      await s.payCard(s.cards.single, 17530);
      c = s.cardNow(s.cards.single);
      expect(c.state, CardState.waiting); // January's bill not out yet
      expect(c.due, DateTime(2027, 1, 21));
      expect(s.expenses.map((e) => e.amount), unorderedEquals([920.0, 17530.0]));
      expect(s.expenses.first.note, 'HDFC Millennia ••1234');
    });

    test('paid only the minimum, next bill comes: that one is asked for', () async {
      final s = await withCard(DateTime(2026, 12, 3));
      await s.setStatement(s.cards.single, 18450, 920);
      await s.payCard(s.cards.single, 920);
      s.now = () => DateTime(2027, 1, 3, 10);
      expect(s.cardNow(s.cards.single).state, CardState.noteAmount);
      await s.setStatement(s.cards.single, 19200, 960);
      final c = s.cardNow(s.cards.single);
      expect((c.state, c.left, c.due), (CardState.due, 19200.0, DateTime(2027, 1, 21)));
    });

    test('purchases written here: the card payment is not spending again', () async {
      final s = await withCard(DateTime(2026, 12, 3), counts: false);
      await s.saveExpense(Expense(date: '2026-12-02', category: 'petrol', amount: 500, method: 'card'));
      await s.setStatement(s.cards.single, 500, 100);
      await s.payCard(s.cards.single, 500);
      expect(s.totalSpend(DateTime(2026, 12)), 500);
      expect(s.expenses, hasLength(2)); // still in the list, as a record
    });

    test('reminders: bill out on the bill date, then pay by', () async {
      final s = await withCard(DateTime(2026, 12, 1, 8));
      final a = s.alertsNow().where((x) => x.title.contains('Millennia')).toList();
      expect(a.map((x) => x.when), contains(DateTime(2026, 12, 3, 9))); // bill out
      expect(a.map((x) => x.when), contains(DateTime(2026, 12, 18, 9))); // 3 days before
      expect(a.map((x) => x.when),
          containsAll([DateTime(2026, 12, 20, 9), DateTime(2026, 12, 21, 9)])); // day before, on the day
      s.now = () => DateTime(2026, 12, 19, 8);
      await s.setStatement(s.cards.single, 18450, 920);
      expect(s.alertsNow().where((x) => x.title.contains('Pay by')).first.body, contains('18,450'));
      expect(s.attentionCount, greaterThan(0));
    });
  });

  group('loans and EMIs', () {
    test('auto-debit loan: written each month, stops after the last EMI', () async {
      final s = await fresh(DateTime(2026, 11, 3));
      await s.saveBill(RecurringBill(
          category: 'emi', loanKind: 'car', bank: 'HDFC', amount: 8400, dueDay: 10,
          since: '2026-11-03', autoPay: true, emiTotal: 3, emiBefore: 1));
      s.now = () => DateTime(2027, 3, 15);
      await s.reloadFromDb();
      expect(s.expenses.map((e) => e.date), unorderedEquals(['2026-11-10', '2026-12-10']));
      expect(s.loanDone(s.loans.single), isTrue);
      expect(s.billsDue, isEmpty);
      expect(s.expenses.first.note, 'Car loan · HDFC');
    });

    test('loan app paid by hand: reminded, Paid counts it', () async {
      final s = await fresh(DateTime(2026, 11, 30));
      await s.saveBill(RecurringBill(
          category: 'emi', loanKind: 'app', bank: 'KreditBee', amount: 2100, dueDay: 2,
          since: '2026-11-30', emiTotal: 6));
      expect(s.billsDue.single.bank, 'KreditBee');
      await s.payBill(s.loans.single, 2100);
      expect(s.emisPaid(s.loans.single), 1);
      expect(s.billsDue, isEmpty);
    });

    test('card EMI: counted month by month, never written as spending', () async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.saveBill(RecurringBill(
          category: 'card_emi', name: 'Phone', amount: 3200, since: '2026-09-15',
          emiTotal: 12, emiBefore: 2));
      expect(s.emisPaid(s.cardEmis.single), 4);
      expect(s.loanEnds(s.cardEmis.single), DateTime(2027, 6));
      await s.reloadFromDb();
      expect(s.expenses, isEmpty);
      expect(s.billsDue, isEmpty);
    });
  });
}
