// QA sweep: every screen, with a realistic household, in Telugu and Hindi,
// large text on a small phone, light and dark. Any layout overflow or
// exception fails the test, naming the screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/contacts.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/expenses.dart';
import 'package:ghar_hisab/grocery.dart';
import 'package:ghar_hisab/models.dart';
import 'package:ghar_hisab/screens/about_screen.dart';
import 'package:ghar_hisab/screens/attention_cards.dart';
import 'package:ghar_hisab/screens/bill_history_screen.dart';
import 'package:ghar_hisab/screens/bill_screen.dart';
import 'package:ghar_hisab/screens/bin_screen.dart';
import 'package:ghar_hisab/screens/budgets_screen.dart';
import 'package:ghar_hisab/screens/calendar_screen.dart';
import 'package:ghar_hisab/screens/contacts_screen.dart';
import 'package:ghar_hisab/screens/days_flow_screen.dart';
import 'package:ghar_hisab/screens/expenses_screen.dart';
import 'package:ghar_hisab/screens/grocery_screen.dart';
import 'package:ghar_hisab/screens/home_vault_screen.dart';
import 'package:ghar_hisab/screens/money_screen.dart';
import 'package:ghar_hisab/screens/pay_screen.dart';
import 'package:ghar_hisab/screens/rate_change_screen.dart';
import 'package:ghar_hisab/screens/reports_screen.dart';
import 'package:ghar_hisab/screens/settings_screen.dart';
import 'package:ghar_hisab/screens/simple_accounts_screen.dart';
import 'package:ghar_hisab/screens/simple_today_screen.dart';
import 'package:ghar_hisab/screens/todos_screen.dart';
import 'package:ghar_hisab/screens/today_screen.dart';
import 'package:ghar_hisab/screens/vendor_detail_screen.dart';
import 'package:ghar_hisab/screens/vendor_form_screen.dart';
import 'package:ghar_hisab/screens/vendors_screen.dart';
import 'package:ghar_hisab/screens/whatif_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:ghar_hisab/vault.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ghar_hisab/screens/cards_screen.dart';
import 'package:ghar_hisab/screens/whatif_more.dart';
import 'package:ghar_hisab/screens/all_payments_screen.dart';
import 'package:ghar_hisab/screens/bills_screen.dart';
import 'package:ghar_hisab/screens/checkin_screen.dart';
import 'package:ghar_hisab/screens/lock_screen.dart';
import 'package:ghar_hisab/screens/onboarding_screen.dart';
import 'package:ghar_hisab/screens/quick_setup_screen.dart';
import 'package:ghar_hisab/screens/signature_screen.dart';
import 'package:ghar_hisab/screens/voice_add_helper_screen.dart';
import 'package:ghar_hisab/screens/voice_screen.dart';


/// Text sizes to test at: normal, Large text, and the app's cap
/// (maxTextScale). --dart-define=SCALE=1.25 tests one.
final _scales = const String.fromEnvironment('SCALE').isEmpty
    ? const [1.0, 1.25, 1.5]
    : [double.parse(const String.fromEnvironment('SCALE'))];

void main() {
  sqfliteFfiInit();

  Future<AppState> household(WidgetTester t, String lang) async {
    late AppState s;
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'onboarded': true, 'lang': lang, 'simpleMode': false, 'monthlyBudget': 35000.0,
        'userName': 'లక్ష్మీ దేవి',
      });
      final db = await AppDb.openAt(inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
          singleInstance: false);
      s = AppState(db, await SharedPreferences.getInstance());
      s.now = () => DateTime(2026, 11, 30, 10);
      await s.addVendor(const Vendor(name: 'Maid', presetKey: 'maid', person: 'Kamala Kumari',
          kind: VendorKind.staff, salary: 5000, paidLeaves: 2, startDate: '2026-10-01'));
      await s.addVendor(const Vendor(name: 'Milk', presetKey: 'milk', person: 'Suresh',
          kind: VendorKind.delivery, rate: 62, defaultQty: 1.5, unit: 'L', startDate: '2026-10-01'));
      await s.addVendor(const Vendor(name: 'Gardener', presetKey: 'gardener', kind: VendorKind.delivery,
          rate: 300, defaultQty: 1, unit: 'visit', workDays: 2 | 16, startDate: '2026-11-01'));
      await s.addVendor(const Vendor(name: 'Dhobi', presetKey: 'dhobi', kind: VendorKind.dhobi,
          rate: 10, unit: 'pc', startDate: '2026-11-01'));
      await s.addVendor(const Vendor(name: 'Newspaper', presetKey: 'newspaper', kind: VendorKind.fixed,
          rate: 300, startDate: '2026-11-01'));
      final maid = s.vendors.first;
      await s.setDay(maid, DateTime(2026, 11, 3), DayStatus.skipped);
      await s.setDay(maid, DateTime(2026, 11, 4), DayStatus.unpaidLeave);
      await s.addPayment(maid, DateTime(2026, 11), 6000, PaymentKind.advance);
      for (final (c, d, a) in [('electricity', 1, 1200.0), ('rent', 5, 15000.0), ('society', 10, 3500.0)]) {
        await s.saveBill(RecurringBill(category: c, amount: a, dueDay: d, since: '2026-11-01'));
      }
      await s.payBill(s.bills.first, 600, billTotal: 1240);
      for (final (n, ref) in [('Home', '4821'), ('Parents house far away', '0937')]) {
        await s.saveBill(RecurringBill(category: 'electricity', name: n, ref: ref, amount: 900, dueDay: 1, since: '2026-11-29'));
      }
      await s.saveBill(RecurringBill(category: 'card', bank: 'HDFC', name: 'Millennia Platinum Travel', ref: '1234',
          stmtDay: 3, dueDay: 2, since: '2026-11-01'));
      await s.saveBill(RecurringBill(category: 'card', bank: 'SBI Card', name: 'SimplyCLICK', ref: '9012',
          stmtDay: 28, dueDay: 15, since: '2026-11-01'));
      await s.saveBill(RecurringBill(category: 'emi', loanKind: 'education', bank: 'State Bank of India', name: 'MBA abroad',
          amount: 28500, dueDay: 5, since: '2026-11-01', autoPay: true, emiTotal: 240, emiBefore: 62));
      await s.saveBill(RecurringBill(category: 'card_emi', name: 'Phone', amount: 3200, since: '2026-09-15',
          emiTotal: 12, emiBefore: 2, parentId: s.cards.first.id));
      await s.saveExpense(Expense(date: '2026-11-28', category: 'food', amount: 2450, note: 'Family dinner at the restaurant near the temple'));
      await s.saveExpense(Expense(date: '2026-11-29', category: 'petrol', amount: 500, method: 'upi'));
      await s.saveGroceryList(GroceryList(date: '2026-11-21', lines: [GroceryLine(name: 'Rice', qty: '5 kg', price: 310)], total: 1840, paid: false));
      await s.saveAppliance(Appliance(name: 'Bedroom AC', kind: 'ac', brand: 'Voltas 1.5 ton inverter', bought: '2024-04-12',
          price: 38500, shop: 'Croma, Ameerpet', warrantyUntil: '2026-12-20', serviceMonths: 6, lastService: '2026-06-03', since: '2026-01-01'));
      await s.logService(s.appliances.single,
          ApplianceLog(applianceId: s.appliances.single.id!, date: '2026-06-03', what: 'Gas refill and full service', cost: 2800, by: 'CoolCare'),
          isService: true);
      await s.saveDocument(HomeDoc(title: 'Health insurance policy', kind: 'insurance', renewDate: '2026-12-08'));
      await s.saveTodo(Todo(title: 'Book gas cylinder and confirm the delivery time', date: '2026-11-30', minutes: 540));
      await s.saveTodo(Todo(title: 'Pay school fees', date: '2026-12-02', minutes: 1080, repeat: 'quarter'));
      await s.saveContact(HomeContact(name: 'Ramesh the plumber', role: 'Plumber', phone: '98480 12345'));
      await s.setCategoryBudget('food', 2500);
      await s.ensureMonths([DateTime(2026, 10), DateTime(2026, 11), DateTime(2026, 12)]);
    });
    return s;
  }

  Map<String, Widget Function(AppState)> screens() => {
        'Today': (_) => const TodayScreen(),
        'Simple Today': (_) => const SimpleTodayScreen(),
        'Simple accounts': (_) => const SimpleAccountsScreen(),
        'Calendar': (_) => const CalendarScreen(),
        'Helpers': (_) => const VendorsScreen(),
        'Payments': (_) => const PaymentsScreen(),
        'Reports': (_) => const ReportsScreen(),
        'Settings': (_) => const SettingsScreen(),
        'About': (_) => const AboutScreen(),
        'Helper page': (s) => VendorDetailScreen(vendorId: s.vendors.first.id!),
        'Helper form': (s) => VendorFormScreen(vendor: s.vendors.first),
        'Bill': (s) => BillScreen(vendorId: s.vendors.first.id!, month: DateTime(2026, 11)),
        'Bill history': (s) => BillHistoryScreen(vendorId: s.vendors.first.id!),
        'Pay': (s) => PayScreen(vendorId: s.vendors.first.id!),
        'Rate change': (s) => RateChangeScreen(vendorId: s.vendors.first.id!),
        'Several days': (_) => const DaysFlowScreen(),
        'Add expense': (_) => const AddExpenseScreen(),
        'Add bill': (_) => const AddBillScreen(),
        'Add 2nd bill': (_) => const AddBillScreen(category: 'electricity'),
        'Cards': (_) => const CardsScreen(),
        'Add card': (s) => AddCardScreen(edit: s.cards.first),
        'Loans': (_) => const LoansScreen(),
        'Add loan': (s) => AddLoanScreen(edit: s.loans.first),
        'Groceries': (_) => const GroceryHomeScreen(),
        'Grocery list': (s) => GroceryListScreen(list: s.groceries.first),
        'What if': (_) => const WhatIfScreen(),
        'Take a loan': (_) => const LoanCalcScreen(),
        'Prepay': (_) => const PrepayScreen(),
        'Card minimum': (_) => const CardMinScreen(),
        'Year ahead': (_) => const YearAheadScreen(),
        'Save goal': (_) => const GoalScreen(),
        'Budgets': (_) => const BudgetsScreen(),
        'Money': (_) => const MoneyScreen(),
        'My home': (_) => const MyHomeScreen(),
        'Appliances': (_) => const AppliancesScreen(),
        'Appliance': (s) => ApplianceScreen(id: s.appliances.single.id!),
        'Appliance form': (s) => ApplianceForm(edit: s.appliances.single),
        'Documents': (_) => const DocumentsScreen(),
        'Document': (s) => DocForm(edit: s.documents.single),
        'Contacts': (_) => const ContactsScreen(),
        'To-dos': (_) => const TodosScreen(),
        'Deleted items': (_) => const BinScreen(),
        'Needs attention': (_) => const NeedsAttentionScreen(),
        'Next 7 days': (_) => const UpcomingScreen(),
        'All payments': (_) => const AllPaymentsScreen(),
        'Bills': (_) => const BillsScreen(),
        'Check-in': (_) => const CheckInScreen(),
        'Lock': (_) => LockScreen(onUnlocked: () {}),
        'Onboarding': (_) => const OnboardingScreen(),
        'Pay all': (_) => const PayAllScreen(),
        'Quick setup': (s) => QuickSetupScreen(vendorId: s.vendors.first.id!),
        'Restore': (_) => const RestoreScreen(),
        'Signature': (s) => SignatureScreen(paymentId: 1, who: s.vendors.first.name, amount: '₹3,000'),
        'Voice add helper': (_) => const VoiceAddHelperScreen(),
        'Voice': (_) => const VoiceScreen(),
        'Grocery pick': (s) => GroceryPickScreen(list: s.groceries.first),
      };

  for (final lang in ['te', 'hi']) {
    for (final dark in [false, true]) {
     for (final scale in _scales) {
      for (final e in screens().entries) {
        const only = String.fromEnvironment('SCREEN');
        if (only.isNotEmpty && e.key != only) continue;
        testWidgets('${e.key} fits: $lang, ${dark ? 'dark' : 'light'}, text ×$scale, small phone',
            timeout: const Timeout(Duration(seconds: 60)), (t) async {
          t.view.physicalSize = const Size(720, 1280); // 360 × 640 dp
          t.view.devicePixelRatio = 2;
          addTearDown(t.view.reset);
          final s = await household(t, lang);
          final problems = <String>[];
          final previousHandler = FlutterError.onError;
          FlutterError.onError = (d) {
            if (problems.length > 3) return; // one screen can flood: keep the first few
            final where = d.toString().split('\n').where((x) => x.contains('file:///') && x.contains('/lib/')).take(1).join();
            problems.add('${d.exceptionAsString().split('\n').first} ${where.trim()}');
          };
          await t.pumpWidget(ChangeNotifierProvider.value(
            value: s,
            child: MaterialApp(
              theme: buildTheme(lang),
              darkTheme: buildTheme(lang, dark: true),
              themeMode: dark ? ThemeMode.dark : ThemeMode.light,
              locale: Locale(lang),
              builder: (context, child) {
                AppColors.dark = dark;
                return MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                );
              },
              home: e.value(s),
            ),
          ));
          await t.pump(const Duration(milliseconds: 100));
          // Scroll to the bottom too: overflow often hides further down.
          final scroll = find.byType(Scrollable);
          if (scroll.evaluate().isNotEmpty) {
            await t.drag(scroll.first, const Offset(0, -4000), warnIfMissed: false);
            await t.pump(const Duration(milliseconds: 100));
          }
          FlutterError.onError = previousHandler;
          AppColors.dark = false;
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 10));
          expect(problems.toSet().toList(), isEmpty);
        });
      }
     }
    }
  }
}
