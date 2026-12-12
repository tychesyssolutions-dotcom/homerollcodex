// Step 3 of the second review: payment screens and cards with EMIs.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/expenses_screen.dart';
import 'package:ghar_hisab/screens/pay_screen.dart';
import 'package:ghar_hisab/theme.dart';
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

Widget app(AppState s, Widget home) => ChangeNotifierProvider.value(
    value: s,
    child: MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
        theme: buildTheme('en'),
        home: home));

void main() {
  sqfliteFfiInit();

  group('deleting a card', () {
    Future<AppState> cardWithEmi() async {
      final s = await fresh(DateTime(2026, 11, 20));
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', stmtDay: 15, dueDay: 5, since: '2026-09-01'));
      await s.saveBill(RecurringBill(category: 'card_emi', name: 'Phone', amount: 3200,
          since: '2026-09-15', emiTotal: 6, parentId: s.cards.single.id));
      return s;
    }

    test('takes its card EMIs with it', () async {
      final s = await cardWithEmi();
      expect(s.bills.length, 2);
      await s.deleteBill(s.cards.single);
      expect(s.bills, isEmpty);
    });

    test('restoring from Trash brings both back', () async {
      final s = await cardWithEmi();
      final bin = await s.deleteBill(s.cards.single);
      await s.restoreFromBin(bin);
      expect(s.bills.length, 2);
      expect(s.bills.where((b) => b.isCardEmi).single.parentId, s.cards.single.id);
    });

    test('deleting a card EMI alone leaves the card', () async {
      final s = await cardWithEmi();
      await s.deleteBill(s.bills.firstWhere((b) => b.isCardEmi));
      expect(s.cards.length, 1);
    });
  });

  testWidgets('Pay all: a wrong amount shows an error and Save waits', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 11, 30));
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', kind: VendorKind.staff,
          salary: 3000, startDate: '2026-11-01'));
    });
    await t.pumpWidget(app(s, const PayAllScreen()));
    await t.pumpAndSettle();
    FilledButton save() => t.widget<FilledButton>(find.byType(FilledButton).last);
    expect(save().onPressed, isNotNull);
    for (final bad in ['abc', '-500', '0', '99999999']) {
      await t.enterText(find.byType(TextField).first, bad);
      await t.pump();
      expect(save().onPressed, isNull, reason: bad);
      expect(find.textContaining(RegExp('Enter a number|too big', caseSensitive: false)), findsOneWidget, reason: bad);
    }
    await t.enterText(find.byType(TextField).first, '2500');
    await t.pump();
    expect(save().onPressed, isNotNull);
  });

  testWidgets('part-paid bill: paying more than what\'s left says so and lets the bill go up', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 4, 5));
      await s.saveBill(RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-15'));
      await s.payBill(s.bills.single, 300, billTotal: 900);
    });
    await t.pumpWidget(app(s, Builder(builder: (c) => Scaffold(
        body: TextButton(onPressed: () => payBillFlow(c, s.bills.single), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    FilledButton save() => t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));
    await t.enterText(find.byType(TextField).first, '700'); // ₹600 left
    await t.pump();
    expect(find.byKey(const Key('partTooMuch')), findsOneWidget);
    expect(save().onPressed, isNull);
    // The bill went up to ₹1,000: now ₹700 is all that's left.
    await t.enterText(find.byType(TextField).last, '1000');
    await t.pump();
    expect(save().onPressed, isNotNull);
  });

  testWidgets('raising the bill: the box stays while typing past the lowest amount', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 4, 5));
      await s.saveBill(RecurringBill(category: 'gas', amount: 1000, everyDays: 45, since: '2026-02-15'));
      await s.payBill(s.bills.single, 500, billTotal: 1000);
    });
    await t.pumpWidget(app(s, Builder(builder: (c) => Scaffold(
        body: TextButton(onPressed: () => payBillFlow(c, s.bills.single), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '600'); // ₹500 left
    await t.pump();
    expect(find.byType(TextField), findsNWidgets(2));
    for (final typed in ['1', '11', '110', '1100', '1200']) {
      await t.enterText(find.byType(TextField).last, typed);
      await t.pump();
      expect(find.byType(TextField), findsNWidgets(2), reason: typed);
    }
    expect(find.byKey(const Key('partTooMuch')), findsNothing);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNotNull);
  });

  testWidgets('paying some of a new bill: more than the bill says why Save is off', (t) async {
    late AppState s;
    await t.runAsync(() async {
      s = await fresh(DateTime(2026, 4, 5));
      await s.saveBill(RecurringBill(category: 'gas', amount: 900, everyDays: 45, since: '2026-02-15'));
    });
    await t.pumpWidget(app(s, Builder(builder: (c) => Scaffold(
        body: TextButton(onPressed: () => payBillFlow(c, s.bills.single), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Paid part'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '1000');
    await t.pump();
    expect(find.byKey(const Key('partTooMuch')), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull);
  });
}
