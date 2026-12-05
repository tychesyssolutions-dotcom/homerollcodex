import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/checkin_screen.dart';
import 'package:ghar_hisab/screens/expenses_screen.dart';
import 'package:ghar_hisab/screens/settings_screen.dart';
import 'package:ghar_hisab/screens/vendor_form_screen.dart';
import 'package:ghar_hisab/screens/vendors_screen.dart';
import 'package:ghar_hisab/screens/voice_add_helper_screen.dart';
import 'package:ghar_hisab/screens/voice_screen.dart';
import 'package:ghar_hisab/screens/widgets.dart';
import 'package:ghar_hisab/screens/grocery_screen.dart';
import 'package:ghar_hisab/screens/reports_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<AppState> mount(WidgetTester t, Widget Function(AppState) page) async {
    late AppState state;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': false, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      state = AppState(db, await SharedPreferences.getInstance());
      state.now = () => DateTime(2026, 12, 3);
    });
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(value: state,
        child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
            theme: buildTheme('en'),
            home: page(state))));
    await t.pump();
    return state;
  }

  testWidgets('saved dates outside an old picker range remain editable', (t) async {
    await mount(t, (_) => Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () => safeDatePicker(context: context,
          initialDate: DateTime(2010, 1, 1), firstDate: DateTime(2024),
          lastDate: DateTime(2026)), child: const Text('Date')))));
    await t.tap(find.text('Date'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('saving a helper form preserves a rate changed while it was open', (t) async {
    final state = await mount(t, (s) => Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => VendorFormScreen(vendor: s.vendors.single))),
        child: const Text('Edit helper')))));
    await t.runAsync(() => state.addVendor(const Vendor(name: 'Milk', presetKey: 'milk',
        kind: VendorKind.delivery, rate: 60, unit: 'L', startDate: '2026-12-01')));
    await t.tap(find.text('Edit helper'));
    await t.pumpAndSettle();
    await t.runAsync(() => state.setPrice(state.vendors.single, 80, DateTime(2026, 12, 3)));
    await t.pump();
    await t.tap(find.text('Save'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    expect(priceOn(state.vendors.single, state.now()), 80);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('reports load an older month with no helper history', (t) async {
    final s = await mount(t, (_) => const ReportsScreen());
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    for (var i = 0; i < 15; i++) {
      await t.ensureVisible(find.byIcon(Icons.chevron_left));
      await t.tap(find.byIcon(Icons.chevron_left));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump();
    }
    expect(s.isMonthLoaded(DateTime(2025, 9)), isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('grocery pricing includes lines added after the bill section mounted', (t) async {
    final list = GroceryList(date: '2026-12-03', lines: [
      GroceryLine(name: 'First item', qty: '1', price: 10),
    ]);
    final s = await mount(t, (_) => GroceryListScreen(list: list));
    final before = find.byType(TextField).evaluate().length;
    list.lines.add(GroceryLine(name: 'New item', qty: '1'));
    s.notifyAll();
    await t.pump();
    expect(find.byType(TextField).evaluate().length, before + 1);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('back saves removal of the final item in an existing grocery list', (t) async {
    final list = GroceryList(date: '2026-12-03', lines: [
      GroceryLine(name: 'Rice', qty: '1 kg'),
    ]);
    final state = await mount(t, (_) => Scaffold(body: Builder(builder: (context) =>
        TextButton(onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => GroceryPickScreen(list: list))),
          child: const Text('Edit list')))));
    await t.runAsync(() => state.saveGroceryList(list));
    await t.tap(find.text('Edit list'));
    await t.pumpAndSettle();
    list.lines.clear();
    await t.pageBack();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    expect(state.groceries.single.lines, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('back from an untouched repeated list creates no saved copy', (t) async {
    final copy = GroceryList(date: '2026-12-03', lines: [
      GroceryLine(name: 'Rice', qty: '1 kg'),
    ]);
    final s = await mount(t, (_) => Scaffold(body: Builder(builder: (context) =>
        TextButton(onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => GroceryPickScreen(list: copy))),
          child: const Text('Open copy')))));
    await t.tap(find.text('Open copy'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(s.groceries, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('check-in with no helpers due does not prompt for mic consent', (t) async {
    await mount(t, (_) => const CheckInScreen());
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Nothing to ask today'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('voice add helper validates step 3 amount before continuing', (t) async {
    await mount(t, (_) => const VoiceAddHelperScreen());
    await t.enterText(find.byType(TextField), 'Lakshmi');
    await t.pump();
    await t.tap(find.text('Next'));
    await t.pumpAndSettle();
    await t.tap(find.text('Daily delivery'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '999999999');
    await t.pump();
    expect(find.text("That's too big. Check for an extra 0."), findsOneWidget);
    final nextBtn = t.widget<FilledButton>(find.widgetWithText(FilledButton, "I'll tell later"));
    expect(nextBtn.onPressed, isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('editing a bill-linked expense locks the category selector', (t) async {
    final edit = Expense(id: 1, date: '2026-12-03', category: 'electricity', amount: 1200, billId: 9);
    await mount(t, (_) => AddExpenseScreen(edit: edit));
    final dropdown = t.widget<DropdownButtonFormField<String>>(find.byType(DropdownButtonFormField<String>));
    expect(dropdown.onChanged, isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  test('legacy cross-month part payment keeps remaining due and cycle on delete', () async {
    SharedPreferences.setMockInitialValues({'lang': 'en'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => DateTime(2026, 1, 4);
    await s.reloadFromDb();
    await s.saveBill(RecurringBill(
        category: 'electricity', dueDay: 5, since: '2025-11-01',
        lastPaid: '2026-01-03', paidDue: '2026-01-05'));
    final bill = s.bills.single;
    await db.saveExpense(Expense(
        date: '2025-12-31', category: 'electricity', amount: 500, billId: bill.id));
    final finalId = await db.saveExpense(Expense(
        date: '2026-01-03', category: 'electricity', amount: 740, billId: bill.id));
    await s.reloadFromDb();

    final finalExpense = s.expenses.firstWhere((e) => e.id == finalId);
    await s.deleteExpense(finalExpense);

    final updated = s.bills.single;
    expect(updated.nextDue(s.now()), DateTime(2026, 1, 5));
    expect(updated.partTotal, 1240);
    expect(s.billPaidSoFar(updated), 500);
    expect(s.billLeft(updated), 740);
  });

  test('editing an older legacy bill payment keeps later settled month settled', () async {
    SharedPreferences.setMockInitialValues({'lang': 'en'});
    final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
        singleInstance: false);
    final s = AppState(db, await SharedPreferences.getInstance());
    s.now = () => DateTime(2026, 1, 10);
    await s.reloadFromDb();
    await s.saveBill(RecurringBill(
        category: 'electricity', dueDay: 5, since: '2025-11-01',
        lastPaid: '2026-01-05', paidDue: ''));
    final bill = s.bills.single;
    final decId = await db.saveExpense(Expense(
        date: '2025-12-05', category: 'electricity', amount: 1240, billId: bill.id));
    await db.saveExpense(Expense(
        date: '2026-01-05', category: 'electricity', amount: 1240, billId: bill.id));
    await s.reloadFromDb();

    final decEdited = Expense(
        id: decId, date: '2025-12-05', category: 'electricity', amount: 500, billId: bill.id);
    await s.saveExpense(decEdited);

    final updated = s.bills.single;
    expect(updated.partTotal, 0);
    expect(s.billLeft(updated), 0);
    expect(updated.lastPaid, '2026-01-05');
    expect(updated.nextDue(s.now()), DateTime(2026, 2, 5));
  });

  testWidgets('festival bonus date picker opens safely in December when unset', (t) async {
    await mount(t, (_) => const SettingsScreen());
    final tile = find.text('Festival bonus day');
    // Settings is a long, lazily built list: scroll until the tile exists.
    await t.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
    await t.tap(tile);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('empty helpers screen offers a direct Add helper button', (t) async {
    await mount(t, (_) => const VendorsScreen());
    expect(find.text('Add helper'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('tapping a voice example card answers immediately', (t) async {
    await mount(t, (_) => const VoiceScreen());
    await t.tap(find.textContaining('How much did I spend this month?'));
    await t.pumpAndSettle();
    expect(find.textContaining('₹'), findsWidgets);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('grocery home shows repeat buttons for both grocery and veg lists', (t) async {
    final s = await mount(t, (_) => const GroceryHomeScreen());
    await t.runAsync(() async {
      await s.saveGroceryList(GroceryList(
          kind: 'grocery', date: '2026-12-01', lines: [GroceryLine(name: 'Rice', qty: '1 kg')]));
      await s.saveGroceryList(GroceryList(
          kind: 'veg', date: '2026-12-02', lines: [GroceryLine(name: 'Tomato', qty: '1 kg')]));
    });
    await t.pumpAndSettle();
    expect(find.textContaining('Same as last time (Grocery list)'), findsOneWidget);
    expect(find.textContaining('Same as last time (Vegetable list)'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
