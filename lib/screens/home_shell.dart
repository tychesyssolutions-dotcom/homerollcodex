import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'attention_cards.dart' show showMovedSheet;
import 'checkin_screen.dart' show CheckInScreen;

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import 'money_screen.dart';
import 'reports_screen.dart';
import 'home_vault_screen.dart';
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
    // Widget tests have no notification plugin: they keep the direct path.
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _state.explainReminders = _explainReminders;
      WidgetsBinding.instance.addPostFrameCallback((_) => _state.syncAlerts());
    }
    // Once: "Your monthly payments are now bills" (after the move-over).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final id = _state.movedNoteId;
      if (mounted && id.isNotEmpty && !_state.isDismissed(id)) showMovedSheet(context, _state);
    });
  }

  /// Before Android's own prompt: what the reminders are for.
  Future<bool> _explainReminders() async {
    if (!mounted) return false;
    String l(String k) => tr(_state.lang, k);
    Widget point(String k) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.check, color: AppColors.success, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(l(k), style: const TextStyle(fontSize: 16, height: 1.4))),
          ]),
        );
    final yes = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                      color: AppColors.primarySoft, borderRadius: BorderRadius.circular(18)),
                  child: Icon(Icons.notifications_none, size: 32, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: 14),
              Text(l('remindTitle'),
                  style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, height: 1.25)),
              const SizedBox(height: 14),
              point('remindP1'),
              point('remindP2'),
              point('remindP3'),
              Text(l('remindFoot'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l('remindOn'), style: const TextStyle(fontSize: 17)),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l('notNow'), style: const TextStyle(fontSize: 15)),
              ),
            ],
          ),
        ),
      ),
    );
    return yes == true;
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
    if (_state.explainReminders == _explainReminders) _state.explainReminders = null;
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
          VendorsScreen(),
          MoneyScreen(),
          ReportsScreen(),
          MyHomeScreen(),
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
              icon: const Icon(Icons.people_outline),
              selectedIcon: const Icon(Icons.people),
              label: l('vendors')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
              label: l('moneyTab')),
          NavigationDestination(
              icon: const Icon(Icons.bar_chart_outlined),
              selectedIcon: const Icon(Icons.bar_chart),
              label: l('reports')),
          NavigationDestination(
              icon: const Icon(Icons.home_work_outlined),
              selectedIcon: const Icon(Icons.home_work),
              label: l('homeTab')),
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
