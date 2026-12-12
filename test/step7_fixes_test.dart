// Third reviewer list: the fixes that were real.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_lock.dart';
import 'package:ghar_hisab/screens/lock_screen.dart';
import 'package:ghar_hisab/main.dart' show textScaleFor, maxTextScale;
import 'package:ghar_hisab/screens/days_flow_screen.dart';
import 'package:ghar_hisab/screens/calendar_screen.dart';
import 'package:ghar_hisab/screens/grocery_screen.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/screens/home_vault_screen.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:ghar_hisab/screens/cards_screen.dart';
import 'package:ghar_hisab/screens/simple_today_screen.dart';
import 'package:ghar_hisab/screens/dhobi_photos.dart' show DhobiButtons;
import 'package:ghar_hisab/screens/vendor_form_screen.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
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

  test('refill bill: moving an older payment past the last one updates last paid', () async {
    final s = await fresh(DateTime(2026, 4, 12));
    await s.saveBill(RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-01'));
    final first = await s.payBill(s.bills.single, 900, paidOn: DateTime(2026, 2, 20));
    await s.payBill(s.bills.single, 900, paidOn: DateTime(2026, 4, 3));
    expect(s.bills.single.lastPaid, '2026-04-03');
    final moved = s.expenses.firstWhere((e) => e.id == first.id)..date = '2026-04-10';
    await s.saveExpense(moved);
    expect(s.bills.single.lastPaid, '2026-04-10');
  });

  test('refill bill: moving an older payment to another older date leaves last paid', () async {
    final s = await fresh(DateTime(2026, 4, 12));
    await s.saveBill(RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-01'));
    final first = await s.payBill(s.bills.single, 900, paidOn: DateTime(2026, 2, 20));
    await s.payBill(s.bills.single, 900, paidOn: DateTime(2026, 4, 3));
    final moved = s.expenses.firstWhere((e) => e.id == first.id)..date = '2026-02-22';
    await s.saveExpense(moved);
    expect(s.bills.single.lastPaid, '2026-04-03');
  });

  test('helper spend never goes below zero after a big discount', () async {
    final s = await fresh(DateTime(2026, 11, 3));
    await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', kind: VendorKind.delivery,
        rate: 60, defaultQty: 1, unit: 'L', startDate: '2026-11-01'));
    final v = s.vendors.single;
    await s.addPayment(v, DateTime(2026, 11), -1000, PaymentKind.extra);
    expect(s.helperSpend(v, DateTime(2026, 11)), 0);
  });

  testWidgets('days flow: Back steps back and keeps the picked days', (t) async {
    t.view.physicalSize = const Size(1080, 3000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    late Vendor maid;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff, salary: 3000,
          startDate: '2026-11-01'));
      maid = s.vendors.single;
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            theme: buildTheme('en'),
            home: Builder(builder: (c) => Scaffold(body: TextButton(
                onPressed: () => Navigator.push(c,
                    MaterialPageRoute(builder: (_) => DaysFlowScreen(vendorId: maid.id))),
                child: const Text('open')))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('3').last);
    await t.pump();
    await t.tap(find.text('9').last);
    await t.pump();
    await t.tap(find.textContaining('Next'));
    await t.pumpAndSettle();
    expect(find.text('Absent'), findsOneWidget);
    await t.binding.handlePopRoute(); // Android Back
    await t.pumpAndSettle();
    expect(find.byType(DaysFlowScreen), findsOneWidget); // still open
    expect(find.textContaining('2 days: 3, 9 Nov'), findsOneWidget); // days kept
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(DaysFlowScreen), findsNothing); // from the first step, Back leaves
  });

  testWidgets('dhobi add-item dialog in Telugu; a bad price is caught in the dialog', (t) async {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(const Vendor(name: 'Dhobi', presetKey: 'dhobi', kind: VendorKind.dhobi,
          rate: 10, startDate: '2026-11-01'));
      await s.setLang('te');
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
            locale: const Locale('te'),
            theme: buildTheme('te'),
            home: VendorFormScreen(vendor: s.vendors.single))));
    await t.pumpAndSettle();
    expect(find.textContaining('Add item'), findsNothing);
    await t.tap(find.textContaining('బట్ట / పని చేర్చండి'));
    await t.pumpAndSettle();
    expect(find.text('ధోబీ బట్ట చేర్చండి'), findsOneWidget);
    expect(find.text('Dress'), findsNothing);
    await t.tap(find.widgetWithText(ActionChip, 'చీర'));
    await t.enterText(find.byKey(const Key('dhItemRate')), 'abc');
    await t.tap(find.widgetWithText(FilledButton, 'యాడ్ చేయండి').last);
    await t.pumpAndSettle();
    expect(find.text('ధోబీ బట్ట చేర్చండి'), findsOneWidget); // still open, with the error
    await t.enterText(find.byKey(const Key('dhItemRate')), '40');
    await t.tap(find.widgetWithText(FilledButton, 'యాడ్ చేయండి').last);
    await t.pumpAndSettle();
    expect(find.text('ధోబీ బట్ట చేర్చండి'), findsNothing);
    expect(find.text('చీర · ఇస్త్రీ'), findsOneWidget);
  });

  testWidgets('Simple Today: Absent on a weekly off says it is not their day', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    final fri = DateTime(2026, 11, 20); // a Friday
    await t.runAsync(() async {
      s = await fresh(fri);
      await s.addVendor(Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 3000, weeklyOff: fri.weekday, startDate: '2026-11-01'));
      await s.addVendor(const Vendor(name: 'Dhobi', presetKey: 'dhobi', kind: VendorKind.dhobi,
          rate: 10, startDate: '2026-12-01'));
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: const SimpleTodayScreen())));
    await t.pumpAndSettle();
    // The dhobi hasn't started: no buttons to note clothes yet.
    expect(find.byType(DhobiButtons), findsNothing);
    await t.tap(find.text('Absent'));
    await t.pump();
    expect(find.byKey(const Key('offDayNote')), findsOneWidget);
    expect(s.entryFor(s.vendors.firstWhere((v) => v.name == 'Maid'), fri), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('deleting a card asks first, naming its EMIs; Cancel keeps it', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 4, 20));
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-04-01'));
      await s.saveBill(RecurringBill(category: 'card_emi', since: '2026-04-01')
        ..parentId = s.cards.single.id
        ..name = 'Phone'
        ..amount = 2500
        ..emiTotal = 12);
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            theme: buildTheme('en'),
            home: Builder(builder: (c) => Scaffold(body: TextButton(
                onPressed: () => Navigator.push(c,
                    MaterialPageRoute(builder: (_) => AddCardScreen(edit: s.cards.single))),
                child: const Text('open')))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Delete'));
    await t.pumpAndSettle();
    expect(find.textContaining('this card and its EMI?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(s.cards, hasLength(1));
    expect(find.byType(AddCardScreen), findsOneWidget);
    await t.tap(find.byTooltip('Delete'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('confirmDelete')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(s.cards, isEmpty);
    expect(s.cardEmis, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('document renewal in another year shows the year', (t) async {
    t.view.physicalSize = const Size(1080, 5000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    late AppState s;
    await t.runAsync(() async => s = await fresh(DateTime(2026, 11, 20)));
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            theme: buildTheme('en'),
            home: DocForm(edit: HomeDoc(id: 1, title: 'Car insurance', renewDate: '2028-03-15')))));
    await t.pumpAndSettle();
    expect(find.text('15 Mar 2028'), findsOneWidget);
  });

  Future<AppState> withMaggi() async {
    final s = await fresh(DateTime(2026, 11, 20));
    await s.saveGroceryList(GroceryList(date: '2026-11-10', lines: [
      GroceryLine(name: 'Maggi', qty: '2'),
    ]));
    return s;
  }

  testWidgets('grocery search: "maggi" finds Maggi without a second "Add maggi"', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await withMaggi());
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            theme: buildTheme('en'),
            home: GroceryPickScreen(list: GroceryList(date: '2026-11-20', lines: [])))));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'maggi');
    await t.pumpAndSettle();
    expect(find.text('Maggi'), findsOneWidget);
    expect(find.textContaining('maggi'), findsOneWidget); // only the search box
  });

  testWidgets('grocery: Earlier lists from the home screen goes back, no second home', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await withMaggi());
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const GroceryHomeScreen())));
    await t.pumpAndSettle();
    await t.tap(find.byType(FilledButton).first); // a new list
    await t.pumpAndSettle();
    expect(find.byType(GroceryPickScreen), findsOneWidget);
    await t.tap(find.byIcon(Icons.history));
    await t.pumpAndSettle();
    expect(find.byType(GroceryPickScreen), findsNothing);
    expect(find.byType(GroceryHomeScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('calendar: Next stops at a year ahead and has a real tooltip', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await fresh(DateTime(2026, 11, 20)));
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const CalendarScreen())));
    await t.pumpAndSettle();
    IconButton next() => t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right));
    expect(next().tooltip, 'Next');
    for (var i = 0; i < 12; i++) {
      expect(next().onPressed, isNotNull, reason: 'step $i');
      await t.runAsync(() async {
        await t.tap(find.byTooltip('Next'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pumpAndSettle();
    }
    expect(find.textContaining('November 2027'), findsOneWidget);
    expect(next().onPressed, isNull);
  });

  for (final (day, words) in [(20, 'Festival today'), (21, 'Festival tomorrow'), (25, 'Festival in 5 days')]) {
    test('bonus nudge on Nov $day says "$words"', () async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
      await s.setBonusDate(DateTime(2026, 11, day));
      final n = s.nudges.firstWhere((x) => x.id.startsWith('bonus-'));
      expect(n.text, startsWith('$words.'));
    });
  }

  test('text size: the phone × Large text × script, never above the cap', () {
    expect(textScaleFor(1.0, 1.0), 1.0);
    expect(textScaleFor(1.0, 1.25 * 1.08), closeTo(1.35, 0.001));
    expect(textScaleFor(1.3, 1.25 * 1.08), maxTextScale); // Large phone + Large text, Telugu
    expect(textScaleFor(2.0, 1.0), maxTextScale); // Largest on the phone
    expect(textScaleFor(0.85, 1.0), 0.85); // Small on the phone stays small
  });

  for (final (phoneLock, letIn) in [(true, false), (false, true)]) {
    testWidgets('app lock, unlock fails, phone lock ${phoneLock ? 'still set: stays locked' : 'removed: lets them in'}',
        (t) async {
      late AppState s;
      await t.runAsync(() async {
        s = await fresh(DateTime(2026, 11, 20));
        await s.setLockEnabled(true);
      });
      AppLock.debugUnlock = () async => false;
      AppLock.debugAvailable = () async => phoneLock;
      addTearDown(() {
        AppLock.debugUnlock = null;
        AppLock.debugAvailable = null;
      });
      var unlocked = false;
      await t.pumpWidget(ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
              theme: buildTheme('en'), home: LockScreen(onUnlocked: () => unlocked = true))));
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pumpAndSettle();
      expect(unlocked, letIn);
      expect(s.lockEnabled, !letIn);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });
  }

  group('projected month spend', () {
    test('rent paid on the 5th counts once, not stretched to the month', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'rent', amount: 18000, dueDay: 5, since: '2026-11-01'));
      await s.payBill(s.bills.single, 18000, paidOn: DateTime(2026, 12, 5));
      await s.saveExpense(Expense(date: '2026-12-06', category: 'petrol', amount: 1200));
      // Rent as is; ₹1,200 of petrol in 12 days → ₹3,100 for 31 days.
      expect(s.projectedSpend(DateTime(2026, 12, 12)), 18000 + 3100);
    });

    test('a bill still due later this month is counted; next month\'s is not', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'electricity', amount: 1450, dueDay: 18, since: '2026-11-01'));
      expect(s.projectedSpend(DateTime(2026, 12, 12)), 1450);
      await s.payBill(s.bills.single, 1450, paidOn: DateTime(2026, 12, 12));
      expect(s.projectedSpend(DateTime(2026, 12, 12)), 1450); // paid now, still counted once
    });

    test('helpers count at their whole month', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 5000, startDate: '2026-11-01'));
      expect(s.projectedSpend(DateTime(2026, 12, 12)), 5000);
    });

    test('first week: no projection yet', () async {
      final s = await fresh(DateTime(2026, 12, 3));
      expect(s.projectedSpend(DateTime(2026, 12, 3)), isNull);
    });
  });

  group('tester round: loans, this month, auto bills', () {
    RecurringBill loan(String kind, {String name = '', bool auto = true}) => RecurringBill(
        category: 'emi', loanKind: kind, bank: 'HDFC', name: name, amount: 12400,
        dueDay: 5, since: '2026-12-12', autoPay: auto, method: 'upi');

    test('a car loan and a home loan from one bank need no names', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(loan('car'));
      await s.saveBill(loan('home'));
      expect(s.nudges.where((n) => n.id.startsWith('name-bills')), isEmpty);
      expect(s.attentionCount, 0);
      // Two of the same kind and lender still ask.
      await s.saveBill(loan('car'));
      expect(s.nudges.where((n) => n.id.startsWith('name-bills')), isNotEmpty);
    });

    test('loan added after its day this month: asked, and yes counts this month', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(loan('car'));
      final b = s.bills.single;
      expect(s.dueEarlierThisMonth(b), DateTime(2026, 12, 5));
      expect(s.expenses, isEmpty); // nothing written behind the user's back
      await s.recordEarlierThisMonth(b);
      final e = s.expenses.single;
      expect((e.date, e.amount, e.billId), ('2026-12-05', 12400.0, b.id));
      expect(e.note, contains('HDFC'));
      expect(s.dueEarlierThisMonth(s.bills.single), isNull); // asked once
      await s.recordEarlierThisMonth(s.bills.single);
      expect(s.expenses, hasLength(1)); // never twice
      expect(s.bills.single.nextDue(DateTime(2026, 12, 12)), DateTime(2027, 1, 5));
    });

    test('a bill due later this month is not asked about', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'phone', name: 'Internet', amount: 799,
          dueDay: 22, since: '2026-12-22'));
      expect(s.dueEarlierThisMonth(s.bills.single), isNull);
    });

    test('internet bill due on the 3rd, added on the 12th: yes puts it in December', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'phone', name: 'Internet', amount: 799,
          dueDay: 3, since: '2027-01-03'));
      await s.recordEarlierThisMonth(s.bills.single);
      expect(s.expenses.single.date, '2026-12-03');
      expect(s.bills.single.nextDue(DateTime(2026, 12, 12)), DateTime(2027, 1, 3));
    });
  });

  group('"Not yet": this month stays owed', () {
    test('a remind-me bill stays due (late) until paid, then moves to next month', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'phone', name: 'Internet', amount: 799,
          dueDay: 3, since: '2027-01-03'));
      await s.keepDueThisMonth(s.bills.single);
      final b = s.bills.single;
      expect(b.nextDue(DateTime(2026, 12, 12)), DateTime(2026, 12, 3));
      expect(s.billsDue.map((x) => x.id), [b.id]); // in Needs attention / Still to pay
      await s.payBill(b, 799, paidOn: DateTime(2026, 12, 14));
      expect(s.expenses.single.billDue, '2026-12-03'); // this month's bill
      expect(s.bills.single.nextDue(DateTime(2026, 12, 14)), DateTime(2027, 1, 3));
    });

    test('a loan the user pays themselves: same', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'emi', loanKind: 'car', bank: 'HDFC',
          amount: 12400, dueDay: 5, since: '2026-12-12', method: 'upi'));
      await s.keepDueThisMonth(s.bills.single);
      expect(s.bills.single.nextDue(DateTime(2026, 12, 12)), DateTime(2026, 12, 5));
      expect(s.billsDue, hasLength(1));
    });

    test('an auto-debit bill is not written behind the user\'s back', () async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'rent', amount: 18000, dueDay: 1,
          since: '2027-01-01', autoPay: true));
      await s.keepDueThisMonth(s.bills.single);
      await s.applyAutoBills();
      expect(s.expenses, isEmpty);
      expect(s.bills.single.nextDue(DateTime(2026, 12, 12)), DateTime(2027, 1, 1));
    });
  });

  group('card bill left out of spending: said, and fixable', () {
    Future<AppState> withCard({required bool counts}) async {
      final s = await fresh(DateTime(2026, 12, 12));
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', ref: '4821', amount: 0,
          stmtDay: 14, dueDay: 3, since: '2026-10-01', counts: counts));
      await s.payCard(s.cards.single, 30966, paidOn: DateTime(2026, 12, 3));
      return s;
    }

    test('"I record every purchase" card: the report says what was left out', () async {
      final s = await withCard(counts: false);
      final dec = DateTime(2026, 12);
      expect(s.totalSpend(dec), 0);
      expect(s.paidOutIn(dec), 30966);
      final out = s.cardBillsNotCounted(dec);
      expect(out.single.$2, 30966);
      expect(out.single.$1.ref, '4821');
    });

    test('"Count the bill instead": this month\'s payment becomes spending', () async {
      final s = await withCard(counts: false);
      await s.setCardCounts(s.cards.single, true);
      final dec = DateTime(2026, 12);
      expect(s.totalSpend(dec), 30966);
      expect(s.cardBillsNotCounted(dec), isEmpty);
      // And back: no double counting either way.
      await s.setCardCounts(s.cards.single, false);
      expect(s.totalSpend(dec), 0);
    });

    test('a card that counts its bill (the default) has nothing to explain', () async {
      final s = await withCard(counts: true);
      expect(s.totalSpend(DateTime(2026, 12)), 30966);
      expect(s.cardBillsNotCounted(DateTime(2026, 12)), isEmpty);
    });
  });
}
