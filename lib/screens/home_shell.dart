import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'attention_cards.dart' show showMovedSheet;
import 'checkin_screen.dart' show CheckInScreen;

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import 'expenses_screen.dart' show PaymentsScreen;
import 'calendar_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'simple_accounts_screen.dart';
import 'simple_today_screen.dart';
import 'today_screen.dart';
import 'vendors_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  late final AppState _state;

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>();
    _state.openToday.addListener(_goToday);
    _state.openCheckIn.addListener(_goCheckIn);
    // Opened from the widget's 🎤 while the splash was still showing.
    if (_state.openCheckIn.value > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goCheckIn());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _state.greetOncePerDay());
    // Once: "Your monthly payments are now bills" (after the move-over).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = _state.movedNoteId;
      if (mounted && id.isNotEmpty && !_state.isDismissed(id)) showMovedSheet(context, _state);
    });
  }

  void _goCheckIn() {
    if (!mounted) return;
    setState(() => _tab = 0);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CheckInScreen()));
  }

  @override
  void dispose() {
    _state.openToday.removeListener(_goToday);
    _state.openCheckIn.removeListener(_goCheckIn);
    super.dispose();
  }

  /// Simple version: 3 big tabs. Today, Accounts, Settings.
  Widget _simple(AppState s, String Function(String) l) {
    if (_tab > 2) _tab = 0;
    const big = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          SimpleTodayScreen(),
          SimpleAccountsScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: _floating(NavigationBar(
        height: 78,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: const WidgetStatePropertyAll(big),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined, size: 28),
              selectedIcon: const Icon(Icons.home, size: 28),
              label: l('today')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined, size: 28),
              selectedIcon: const Icon(Icons.receipt_long, size: 28),
              label: l('reports')),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined, size: 28),
              selectedIcon: const Icon(Icons.settings, size: 28),
              label: l('settings')),
        ],
      )),
    );
  }

  /// Reminder tapped: close any open page and show the Today tab.
  void _goToday() {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _tab = 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    if (s.simpleMode) return _simple(s, l);
    if (_tab > 4) _tab = 0;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          TodayScreen(),
          CalendarScreen(),
          VendorsScreen(),
          PaymentsScreen(),
          ReportsScreen(),
        ],
      ),
      bottomNavigationBar: _floating(NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.today_outlined),
              selectedIcon: const Icon(Icons.today),
              label: l('today')),
          NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: l('calendar')),
          NavigationDestination(
              icon: const Icon(Icons.people_outline),
              selectedIcon: const Icon(Icons.people),
              label: l('vendors')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
              label: l('payments')),
          NavigationDestination(
              icon: const Icon(Icons.bar_chart_outlined),
              selectedIcon: const Icon(Icons.bar_chart),
              label: l('reports')),
        ],
      )),
    );
  }

  /// The tab bar floats on the cream ground: rounded, with a warm shadow.
  Widget _floating(Widget bar) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.border),
              boxShadow: AppDecor.shadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: MediaQuery.removePadding(context: context, removeBottom: true, child: bar),
            ),
          ),
        ),
      );
}
