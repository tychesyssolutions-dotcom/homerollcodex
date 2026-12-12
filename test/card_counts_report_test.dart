// Reports: a card bill left out of spending is explained, and one tap counts it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/screens/reports_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('card bill not in spending: said in Reports; "Count the bill instead" counts it',
      (t) async {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    late AppState s;
    final today = DateTime(2026, 12, 12);
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => today;
      await s.ensureMonth(today);
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', ref: '4821', amount: 0,
          stmtDay: 14, dueDay: 3, since: '2026-10-01', counts: false));
      await s.payCard(s.cards.single, 30966, paidOn: DateTime(2026, 12, 3));
    });
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme('en'), home: const ReportsScreen())));
    await t.pumpAndSettle();
    final note = find.textContaining('bill paid ₹30,966: not in spending', skipOffstage: false);
    await t.scrollUntilVisible(note, 300, scrollable: find.byType(Scrollable).first);
    expect(note, findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.text('Count the bill instead'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pumpAndSettle();
    expect(s.totalSpend(DateTime(2026, 12)), 30966);
    expect(find.textContaining('not in spending'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
