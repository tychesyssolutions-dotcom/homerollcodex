// Real-user journeys, done through the screens (taps, not function calls),
// then checked the way a user would: does the reminder go away, is it saved
// once, do the totals agree?
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final today = DateTime(2026, 11, 30, 10);

Finder saveAction() => find.byWidgetPredicate((widget) {
  if (widget is! Text) return false;
  final text = widget.data ?? '';
  return ['Save', 'Create reminder', 'Enable automatic recording'].contains(text) ||
      text.startsWith('Save · ');
});

void main() {
  sqfliteFfiInit();

  Future<AppState> start(WidgetTester t, Future<void> Function(AppState s) seed,
      {bool simple = false, String lang = 'en'}) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues(
          {'onboarded': true, 'lang': lang, 'simpleMode': simple, 'userName': 'Lakshmi'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => today;
      await seed(s);
      await s.ensureMonths([DateTime(2026, 10), DateTime(2026, 11)]);
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme(lang), home: const HomeShell())));
    await t.pump();
    return s;
  }

  // Tap, let the database write finish, and redraw.
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f, warnIfMissed: false);
    await t.pump();
    // Let the database write finish (real time), then redraw.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
  }

  Future<void> finish(WidgetTester t) async {
    await t.pump(const Duration(seconds: 10)); // let messages time out first
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  const maid = Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff, salary: 3000,
      startDate: '2026-10-01');

  testWidgets('pay the maid an earlier bill from the reminder: it goes, the total drops', (t) async {
    final s = await start(t, (s) => s.addVendor(maid));
    final before = s.totalDueNow();
    expect(find.text('Maid: earlier bill not paid'), findsOneWidget);
    await tap(t, find.text('Pay'));
    await tap(t, find.text('Gave the full amount'));
    await tap(t, find.text('Yes, save'));
    await tap(t, find.text('Done'));
    expect(find.text('Maid: earlier bill not paid'), findsNothing);
    expect(s.totalDueNow(), before - 3000);
    expect(s.payDue, isEmpty);
    await finish(t);
  });

  testWidgets('mark the maid absent, then came again: today and the total follow', (t) async {
    final s = await start(t, (s) => s.addVendor(maid));
    final v = s.vendors.single;
    final total = s.totalDueNow();
    await tap(t, find.text('Absent'));
    expect(s.entryFor(v, today)?.status, DayStatus.skipped);
    expect(s.totalDueNow(), lessThan(total));
    await tap(t, find.text('Came'));
    expect(s.totalDueNow(), total);
    await finish(t);
  });

  testWidgets('a cook starting next week: "Starts on", nothing to mark yet (Full and Simple)',
      (t) async {
    for (final simple in [false, true]) {
      await start(
          t,
          (s) => s.addVendor(const Vendor(name: 'Cook', presetKey: 'cook', kind: VendorKind.staff,
              salary: 6000, startDate: '2026-12-05')),
          simple: simple);
      expect(find.text('Starts on 5 Dec'), findsOneWidget, reason: 'simple: $simple');
      expect(find.text('Absent'), findsNothing);
      expect(find.text('Came'), findsNothing);
      await finish(t);
    }
  });

  testWidgets('a to-do: Done takes it away, Undo brings it back', (t) async {
    final s = await start(t, (s) => s.saveTodo(Todo(title: 'Book gas', date: '2026-11-30')));
    expect(find.text('Book gas'), findsOneWidget);
    await tap(t, find.text('Done'));
    expect(find.text('Book gas'), findsNothing);
    expect(s.todos.single.done, isTrue);
    await tap(t, find.text('Undo'));
    expect(find.text('Book gas'), findsOneWidget);
    await finish(t);
  });

  testWidgets('AC service due: Done with a cost → gone, one Repairs expense', (t) async {
    final s = await start(t, (s) => s.saveAppliance(Appliance(name: 'AC', kind: 'ac',
        serviceMonths: 6, lastService: '2026-06-02', since: '2026-01-01')));
    expect(find.text('AC · service'), findsOneWidget);
    await tap(t, find.text('Done'));
    await t.enterText(find.byType(TextFormField).first, '650');
    await tap(t, saveAction());
    expect(find.text('AC · service'), findsNothing);
    expect(s.expenses.single.amount, 650);
    expect(s.expenses.single.category, 'repairs');
    await finish(t);
  });

  testWidgets('warranty and renewal reminders: ✕ hides them', (t) async {
    await start(t, (s) async {
      await s.saveAppliance(Appliance(name: 'Washer', warrantyUntil: '2026-12-20', since: '2026-01-01'));
      await s.saveDocument(HomeDoc(title: 'Insurance', renewDate: '2026-12-05'));
    });
    expect(find.text('Washer · warranty ends'), findsOneWidget);
    expect(find.text('Insurance · renew'), findsOneWidget);
    await tap(t, find.byTooltip('Cancel').first);
    await tap(t, find.byTooltip('Cancel').first);
    expect(find.text('Washer · warranty ends'), findsNothing);
    expect(find.text('Insurance · renew'), findsNothing);
    await finish(t);
  });

  testWidgets('budget at 80%: shows, ✕ hides it for the month', (t) async {
    await start(t, (s) async {
      await s.setCategoryBudget('food', 1000);
      await s.saveExpense(Expense(date: '2026-11-20', category: 'food', amount: 850));
    });
    expect(find.textContaining('Eating out: 85% of the budget'), findsOneWidget);
    await tap(t, find.byTooltip('Cancel').first);
    expect(find.textContaining('Eating out'), findsNothing);
    await finish(t);
  });

  testWidgets('bill paid in part, then Pay rest: gone, two expenses that add up', (t) async {
    final s = await start(t, (s) => s.saveBill(
        RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29')));
    await tap(t, find.text('Paid'));
    await t.enterText(find.byType(TextFormField).first, '1240');
    await tap(t, find.text('Paid part'));
    await t.enterText(find.byType(TextFormField).last, '600');
    await t.pump();
    await tap(t, saveAction());
    expect(find.text('Electricity · ₹640 left'), findsOneWidget);
    await tap(t, find.text('Pay rest'));
    await tap(t, saveAction()); // the rest is filled in
    expect(find.textContaining('Electricity'), findsNothing);
    expect(s.expenses.map((e) => e.amount).fold(0.0, (a, x) => a + x), 1240);
    await finish(t);
  });

  testWidgets('expense: add, change the amount, delete, undo — always one, never two', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('＋ Record money paid'));
    await tap(t, find.text('A purchase'));
    await t.enterText(find.byType(TextFormField).first, '500');
    await tap(t, find.byType(DropdownButtonFormField<String>));
    await tap(t, find.text('Petrol').last);
    await tap(t, saveAction());
    expect(s.expenses.single.amount, 500);
    await tap(t, find.text('Money'));
    await tap(t, find.text('Bills and expenses'));
    await tap(t, find.text('Petrol'));
    await t.enterText(find.byType(TextFormField).first, '600');
    await tap(t, saveAction());
    expect(s.expenses.single.amount, 600);
    await tap(t, find.text('Petrol'));
    await tap(t, find.byTooltip('Delete'));
    await tap(t, find.text('Delete').last);
    expect(s.expenses, isEmpty);
    await tap(t, find.text('Undo'));
    expect(s.expenses.single.amount, 600);
    await finish(t);
  });

  testWidgets('rent paid from its bill, then added as an expense too: asked, not saved twice',
      (t) async {
    final s = await start(t, (s) async {
      await s.saveBill(RecurringBill(category: 'rent', amount: 25000, dueDay: 1, since: '2026-11-29'));
      await s.payBill(s.bills.single, 25000);
    });
    for (final (answer, count) in [('No, it\'s the same', 1), ('Add again', 2)]) {
      await tap(t, find.text('＋ Record money paid'));
      await tap(t, find.text('A purchase'));
      await t.enterText(find.byType(TextFormField).first, '25000');
      await tap(t, find.byType(DropdownButtonFormField<String>));
    await tap(t, find.text('Rent').last);
      await tap(t, saveAction());
      expect(find.text('Already paid?'), findsOneWidget);
      await tap(t, find.text(answer));
      expect(s.expenses, hasLength(count), reason: answer);
      expect(saveAction(), findsNothing); // back where they started
      await t.pump(const Duration(seconds: 10));
    }
    await finish(t);
  });

  testWidgets('Simple mode: the bill reminder, Paid it → gone', (t) async {
    final s = await start(t, (s) => s.saveBill(
            RecurringBill(category: 'rent', amount: 15000, dueDay: 1, since: '2026-11-29')),
        simple: true);
    expect(find.text('Rent'), findsOneWidget);
    await tap(t, find.text('Paid it'));
    await tap(t, saveAction());
    expect(find.text('Rent'), findsNothing);
    expect(s.expenses.single.amount, 15000);
    await finish(t);
  });

  testWidgets('a nudge: ✕ hides it', (t) async {
    final s = await start(t, (s) async {
      await s.addVendor(maid);
      final v = s.vendors.single;
      for (final d in [27, 28, 29, 30]) {
        await s.setDay(v, DateTime(2026, 11, d), DayStatus.skipped);
      }
    });
    expect(s.nudges, isNotEmpty);
    final n = s.nudges.length;
    await tap(t, find.byTooltip('Cancel').first);
    expect(s.nudges.length, n - 1);
    await finish(t);
  });

  testWidgets('switching to Telugu changes the screen at once', (t) async {
    final s = await start(t, (s) => s.addVendor(maid));
    await t.runAsync(() => s.setLang('te'));
    await t.pumpAndSettle();
    expect(find.text('ఈరోజు'), findsWidgets);
    await finish(t);
  });

  testWidgets('add a helper with a salary: shows on Today; delete, Undo brings it back', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('Add helper').first);
    await tap(t, find.text('Maid'));
    final fields = find.byType(TextFormField);
    // The salary box is the first ₹ box on the form.
    await t.enterText(fields.at(1), '4000');
    await tap(t, saveAction());
    expect(s.vendors.single.salary, 4000);
    expect(find.text('Maid'), findsWidgets);
    await tap(t, find.byTooltip('Edit details'));
    await tap(t, find.byTooltip('Delete'));
    await tap(t, find.text('Delete').last);
    expect(s.vendors, isEmpty);
    await tap(t, find.text('Undo'));
    expect(s.vendors.single.salary, 4000);
    await finish(t);
  });

  testWidgets('a monthly bill from Payments: add it, Paid there → it moves to next month', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('Money'));
    await tap(t, find.text('Bills and expenses'));
    await tap(t, find.text('Add a bill'));
    await tap(t, find.text('🏢 Society maintenance'));
    await t.enterText(find.byType(TextField).at(2), '3500');
    await tap(t, find.textContaining('Every month, on the'));
    await tap(t, find.text('1st of the month'));
    await tap(t, find.text('🔔 Remind me')); // society writes itself unless asked
    await tap(t, saveAction());
    await notYet(t);
    final b = s.bills.single;
    expect(b.category, 'society');
    expect(b.autoPay, isFalse);
    // Added on 30 Nov, due on the 1st, "Not yet": November's is still owed.
    expect(b.nextDue(today), DateTime(2026, 11, 1));
    await tap(t, find.text('Paid'));
    await tap(t, saveAction());
    expect(s.expenses.single.amount, 3500);
    expect(s.bills.single.nextDue(today), DateTime(2026, 12, 1));
    expect(find.text('Paid'), findsOneWidget); // December's, due tomorrow
    await finish(t);
  });

  testWidgets('Calendar: pay the bill on its date; the date then shows it paid', (t) async {
    final s = await start(t, (s) => s.saveBill(
        RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29')));
    await tap(t, find.byTooltip('Calendar'));
    await tap(t, find.byIcon(Icons.chevron_right));
    await tap(t, find.text('Paid'));
    await tap(t, saveAction());
    expect(s.expenses, hasLength(1));
    expect(find.text('Paid'), findsNothing);
    expect(find.textContaining('✓ paid'), findsOneWidget);
    await finish(t);
  });

  testWidgets('rent that writes itself: no Paid to tap, written once on the 1st', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('Money'));
    await tap(t, find.text('Bills and expenses'));
    await tap(t, find.text('Add a bill'));
    await tap(t, find.text('🏠 Rent'));
    await t.enterText(find.byType(TextField).at(2), '15000');
    await tap(t, find.textContaining('Every month, on the'));
    await tap(t, find.text('1st of the month'));
    await t.ensureVisible(find.text('✍️ Record expense automatically'));
    await tap(t, find.text('✍️ Record expense automatically'));
    await t.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await t.pumpAndSettle();
    await tap(t, saveAction());
    await notYet(t);
    expect(s.bills.single.writesItself, isTrue);
    expect(find.text('Writes itself'), findsOneWidget);
    expect(find.text('Paid'), findsNothing);
    expect(s.billsDue, isEmpty); // nothing to remind
    for (var i = 0; i < 2; i++) {
      s.now = () => DateTime(2026, 12, 1, 8);
      await t.runAsync(() => s.reloadFromDb());
      await t.pump();
    }
    expect(s.expenses.single.date, '2026-12-01');
    expect(s.expenses.single.amount, 15000);
    expect(s.bills.single.nextDue(s.now()), DateTime(2027, 1, 1));
    await finish(t);
  });

  testWidgets('add expense, pick Electricity: "This one" pays that bill, not a second expense',
      (t) async {
    final s = await start(t, (s) => s.saveBill(
        RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29')));
    await tap(t, find.text('＋ Record money paid'));
    await tap(t, find.text('A purchase'));
    await t.enterText(find.byType(TextFormField).first, '1240');
    await tap(t, find.byType(DropdownButtonFormField<String>));
    await tap(t, find.text('Electricity').last);
    expect(find.text('Is this one of your bills?'), findsOneWidget);
    await tap(t, find.byType(Radio<int>).first);
    await tap(t, find.textContaining('Record payment'));
    await tap(t, saveAction());
    await tap(t, find.text('Done'));
    expect(s.expenses.single.billId, s.bills.single.id);
    expect(s.expenses.single.amount, 1240);
    expect(s.billsDue, isEmpty); // paid
    await finish(t);
  });

  testWidgets('second Electricity bill: must be named; the first gets a name too', (t) async {
    final s = await start(t, (s) => s.saveBill(
        RecurringBill(category: 'electricity', amount: 1200, dueDay: 1, since: '2026-11-29')));
    await tap(t, find.text('Money'));
    await tap(t, find.text('Bills and expenses'));
    await tap(t, find.text('Add a bill'));
    await tap(t, find.text('⚡ Electricity'));
    expect(find.text('You already have Electricity. Which one is this?'), findsOneWidget);
    await tap(t, saveAction());
    expect(s.bills, hasLength(1)); // not saved without a name
    await tap(t, find.text('Shop').first);
    await tap(t, find.text('Home').last); // the first one's name
    await tap(t, saveAction());
    await notYet(t);
    expect(s.bills.map((b) => b.name), unorderedEquals(['Home', 'Shop']));
    expect(find.text('Electricity · 2 bills'), findsOneWidget);
    await finish(t);
  });

  testWidgets('3 electricity bills due tomorrow: one row, Paid… pays the ticked ones', (t) async {
    final s = await start(t, (s) async {
      for (final (n, a) in [('Home', 1200.0), ('Parents\' house', 800.0), ('Shop', 1450.0)]) {
        await s.saveBill(RecurringBill(
            category: 'electricity', name: n, amount: a, dueDay: 1, since: '2026-11-29'));
      }
    });
    expect(find.text('3 Electricity bills'), findsOneWidget);
    await tap(t, find.text('Paid…'));
    await tap(t, find.byType(Checkbox).last); // Shop not paid yet
    await t.enterText(find.byType(TextField).first, '1240');
    await t.pump();
    await tap(t, find.text('Save 2 payments · ₹2,040'));
    expect(s.expenses.map((e) => (e.note, e.amount)),
        unorderedEquals([('Home', 1240.0), ('Parents\' house', 800.0)]));
    expect(s.billsDue.single.name, 'Shop');
    expect(find.text('3 Electricity bills'), findsNothing);
    await tap(t, find.text('Undo'));
    expect(s.expenses, isEmpty);
    expect(s.billsDue, hasLength(3));
    await finish(t);
  });

  testWidgets('credit card: add it, bill comes, note it, pay minimum then the rest', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('Money'));
    await tap(t, find.text('Bills and expenses'));
    await tap(t, find.text('Credit cards'));
    await tap(t, find.text('Add a credit card'));
    await tap(t, find.text('HDFC'));
    await t.enterText(find.byType(TextField).at(0), 'Millennia');
    await t.enterText(find.byType(TextField).at(1), '12'); // not 4 digits
    await tap(t, saveAction());
    expect(s.cards, isEmpty);
    await t.enterText(find.byType(TextField).at(1), '1234');
    await tap(t, saveAction());
    expect(s.cards.single.cardTitle, 'HDFC Millennia ••1234');
    expect(find.text('HDFC Millennia ••1234'), findsOneWidget);

    // 3 Dec: the bill is out; the card's row asks to note it.
    s.now = () => DateTime(2026, 12, 3, 10);
    await t.runAsync(() => s.reloadFromDb());
    await t.pumpAndSettle();
    expect(find.text('Bill is out: note the amount'), findsOneWidget);
    await tap(t, find.text('Note'));
    await t.enterText(find.byType(TextField).at(0), '18450');
    await t.enterText(find.byType(TextField).at(1), '920');
    await tap(t, find.textContaining('Save · remind me before'));
    expect(s.cardNow(s.cards.single).left, 18450);

    // 20 Dec: pay by tomorrow → Paid → minimum only.
    s.now = () => DateTime(2026, 12, 20, 10);
    await t.runAsync(() => s.reloadFromDb());
    await t.pumpAndSettle();
    expect(find.textContaining('Due tomorrow'), findsWidgets);
    await tap(t, find.textContaining('Record payment'));
    await tap(t, find.text('Minimum only'));
    expect(find.textContaining('charges interest'), findsOneWidget);
    await tap(t, find.text('Save · ₹920'));
    expect(s.cardNow(s.cards.single).left, 17530);
    await t.pump(const Duration(seconds: 10));

    // Back on Today: Needs attention still has it, with what's left.
    await tap(t, find.byType(BackButton));
    await tap(t, find.byType(BackButton));
    await tap(t, find.text('Today'));
    expect(find.textContaining('₹17,530'), findsWidgets);
    await tap(t, find.text('Paid…'));
    await tap(t, find.text('Save · ₹17,530'));
    expect(s.cardNow(s.cards.single).state, CardState.waiting);
    expect(find.text('Paid…'), findsNothing);
    expect(s.expenses.map((e) => e.amount), unorderedEquals([920.0, 17530.0]));
    await finish(t);
  });

  testWidgets('a car loan on auto-debit: shows how many are paid, writes itself', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('Money'));
    await tap(t, find.text('Bills and expenses'));
    await tap(t, find.text('EMIs and loans'));
    await tap(t, find.text('Add an EMI or loan'));
    await tap(t, find.text('🚗 Car loan'));
    await t.enterText(find.byType(TextField).at(0), 'HDFC');
    await t.enterText(find.byType(TextField).at(2), '8400');
    await t.enterText(find.byType(TextField).at(3), '60');
    await t.enterText(find.byType(TextField).at(4), '18');
    await tap(t, saveAction());
    expect(find.textContaining("Already paid this month's ₹8,400"), findsOneWidget);
    await notYet(t);
    final b = s.loans.single;
    expect((b.loanKind, b.bank, b.amount, b.emiTotal, b.emiBefore, b.writesItself),
        ('car', 'HDFC', 8400.0, 60, 18, true));
    expect(find.text('Car loan · HDFC'), findsOneWidget);
    expect(find.textContaining('18 of 60 paid'), findsOneWidget);
    s.now = () => DateTime(2026, 12, 6, 8);
    await t.runAsync(() => s.reloadFromDb());
    await t.pump();
    expect(s.expenses.single.date, '2026-12-05');
    expect(s.emisPaid(s.loans.single), 19);
    await finish(t);
  });

  testWidgets('old "same every month": a sheet says what moved, once', (t) async {
    final s = await start(t, (s) async {
      final e = Expense(date: '2026-11-01', category: 'rent', amount: 15000);
      await s.saveExpense(e);
      await s.startRepeat(e);
      await s.reloadFromDb();
    });
    await t.pumpAndSettle();
    expect(find.text('Your monthly payments are now bills'), findsOneWidget);
    await tap(t, find.text('OK, got it'));
    expect(find.text('Your monthly payments are now bills'), findsNothing);
    expect(s.nudges.where((n) => n.id.startsWith('moved')), isEmpty);
    expect(s.bills.single.writesItself, isTrue);
    await finish(t);
  });

  testWidgets('two unnamed electricity bills: one sheet names both', (t) async {
    final s = await start(t, (s) async {
      for (final d in [20, 25]) {
        await s.saveBill(RecurringBill(category: 'electricity', amount: 900, dueDay: d, since: '2026-11-30'));
      }
    });
    expect(find.textContaining('You have 2 Electricity bills'), findsOneWidget);
    await tap(t, find.text('Open'));
    await tap(t, find.widgetWithText(ChoiceChip, 'Home').first);
    await tap(t, find.text('Shop').last);
    await tap(t, find.text('Done'));
    expect(s.bills.map((b) => b.name), unorderedEquals(['Home', 'Shop']));
    expect(find.textContaining('You have 2 Electricity bills'), findsNothing);
    await finish(t);
  });

  testWidgets('Simple: a card due tomorrow is a big card; Paid it all pays it', (t) async {
    final s = await start(t, (s) async {
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', ref: '1234', stmtDay: 3,
          dueDay: 1, since: '2026-11-01'));
      await s.setStatement(s.cards.single, 18450, 920);
    }, simple: true);
    expect(find.text('HDFC Card ••1234'), findsOneWidget);
    expect(find.text('₹18,450'), findsWidgets); // the card, and Still to pay
    await tap(t, find.text('Paid it all'));
    expect(s.cardNow(s.cards.single).state, CardState.waiting);
    expect(find.text('HDFC Card ••1234'), findsNothing);
    await finish(t);
  });

  testWidgets('add expense, Credit card bill: each card says what is true (left / waiting)',
      (t) async {
    final s = await start(t, (s) async {
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', name: 'Millennia', ref: '1234',
          stmtDay: 13, dueDay: 1, since: '2026-11-01'));
      await s.setStatement(s.cards.single, 18450, 920);
      await s.payCard(s.cards.single, 920);
      await s.saveBill(RecurringBill(category: 'card', bank: 'SBI Card', ref: '9012', stmtDay: 3,
          dueDay: 21, since: '2026-11-30'));
    });
    await tap(t, find.text('＋ Record money paid'));
    await tap(t, find.text('A purchase'));
    await t.enterText(find.byType(TextFormField).first, '17530');
    await tap(t, find.byType(DropdownButtonFormField<String>));
    await tap(t, find.text('Credit card bill').last);
    expect(find.text('HDFC Millennia ••1234'), findsOneWidget); // not "••1234 · ••1234"
    expect(find.text('Due tomorrow · ₹17,530'), findsOneWidget); // what's left, not ₹18,450
    expect(find.text('Bill comes on 3 Dec'), findsOneWidget); // never paid: not "✓ paid"
    expect(find.textContaining('paid 30'), findsNothing);
    await tap(t, find.byType(Radio<int>).first);
    await tap(t, find.textContaining('Record payment'));
    await tap(t, find.text('Done'));
    expect(s.cardNow(s.cards.first).state, CardState.waiting); // paid off
    await finish(t);
  });

  testWidgets('a budget: spending past 80% through the screens shows the warning', (t) async {
    final s = await start(t, (s) => s.setCategoryBudget('petrol', 1000));
    expect(find.textContaining('Petrol'), findsNothing);
    await tap(t, find.text('＋ Record money paid'));
    await tap(t, find.text('A purchase'));
    await t.enterText(find.byType(TextFormField).first, '900');
    await tap(t, find.byType(DropdownButtonFormField<String>));
    await tap(t, find.text('Petrol').last);
    await tap(t, saveAction());
    expect(s.budgetsNearLimit.single.$1, 'petrol');
    expect(find.textContaining('Petrol: 90% of the budget'), findsOneWidget);
    await finish(t);
  });

  testWidgets('contacts: add one from My home, it shows with a call button', (t) async {
    final s = await start(t, (_) async {});
    await tap(t, find.text('Home'));
    await tap(t, find.text('Contacts'));
    await tap(t, find.text('Add'));
    await t.enterText(find.byType(TextField).at(0), 'Ramesh');
    await t.enterText(find.byType(TextField).at(2), '98480 12345');
    await t.pump();
    await tap(t, saveAction());
    expect(s.contacts.single.name, 'Ramesh');
    expect(find.text('Ramesh'), findsOneWidget);
    expect(find.byTooltip('Call'), findsWidgets);
    await finish(t);
  });

  testWidgets('switch Full → Simple → Full from Today', (t) async {
    final s = await start(t, (s) => s.addVendor(maid));
    await tap(t, find.text('Simple'));
    expect(s.simpleMode, isTrue);
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    await tap(t, find.text('Full'));
    expect(s.simpleMode, isFalse);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await finish(t);
  });
}

/// "Already paid this month's …?" after adding a bill whose day has passed.
Future<void> notYet(WidgetTester t) async {
  final no = find.byKey(const Key('paidThisMonthNo'));
  if (no.evaluate().isNotEmpty) {
    await t.tap(no);
    await t.pumpAndSettle();
  }
}
