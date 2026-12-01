import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/screens/home_shell.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Finder saveAction() => find.byWidgetPredicate((widget) {
  if (widget is! Text) return false;
  final text = widget.data ?? '';
  return ['Save', 'Create reminder', 'Enable automatic recording'].contains(text) ||
      text.startsWith('Save · ');
});

void main() {
  sqfliteFfiInit();

  Future<AppState> state(WidgetTester t, {bool simple = false}) async {
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues(
          {'onboarded': true, 'lang': 'en', 'simpleMode': simple});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 27);
      await s.saveBill(RecurringBill(
          category: 'electricity', amount: 1200, dueDay: 30, since: '2026-11-01'));
    });
    return s;
  }

  Widget app(AppState s) => ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: const HomeShell()),
      );

  Future<void> settle(WidgetTester t) async {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pumpAndSettle();
  }

  testWidgets('Today: add an expense, bill due, Payments tab', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final s = await state(t);
    await t.pumpWidget(app(s));
    await t.pump();
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.text('Due in 3 days · ~₹1,200'), findsOneWidget);
    expect(find.text('Money'), findsOneWidget);

    await t.tap(find.text('＋ Record money paid'));
    await t.pumpAndSettle();
    await t.tap(find.text('Set up something new'));
    await t.pumpAndSettle();
    await t.tap(find.text('Expense')); // the one Add sheet
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, '500');
    await t.tap(saveAction());
    await t.pump();
    expect(find.text('Please tap what it was for.'), findsOneWidget);
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Petrol').last);
    await t.pumpAndSettle();
    await t.tap(saveAction());
    await settle(t);
    expect(s.expenses.single.amount, 500);
    expect(s.expenses.single.category, 'petrol');

    // Pay the bill.
    await t.tap(find.text('Paid'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).last, '1240');
    await t.tap(saveAction());
    await settle(t);
    expect(s.expenses.length, 2); expect(s.expenses.map((e) => e.amount).toList()..sort(), [500, 1240]);
    expect(find.text('Needs attention'), findsNothing);

    await t.tap(find.text('Money'));
    await t.pumpAndSettle();
    await t.tap(find.text('Household bills'));
    await t.pumpAndSettle();
    expect(find.textContaining('₹1,740'), findsWidgets);
  });

  testWidgets('Simple Today: big write-an-expense button and Paid it', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final s = await state(t, simple: true);
    await t.pumpWidget(app(s));
    await t.pump();
    expect(find.text('＋  Write an expense'), findsOneWidget);
    expect(find.text('Paid it'), findsOneWidget);
  });
}
