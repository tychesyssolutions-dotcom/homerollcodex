import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../strings.dart';
import '../theme.dart';
import 'add_sheet.dart';
import 'settings_screen.dart' show SettingsScreen;
import 'budgets_screen.dart';
import 'cards_screen.dart';
import 'expenses_screen.dart';
import 'reports_screen.dart';
import 'today_screen.dart' show showDues;
import 'whatif_more.dart';
import 'whatif_screen.dart';

class MoneyScreen extends StatefulWidget {
  const MoneyScreen({super.key});

  @override
  State<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends State<MoneyScreen> {
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final month = s.now();
    String l(String k) => tr(s.lang, k);
    void open(Widget screen) => Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    final due = s.cards.where((b) => s.cardNow(b).state == CardState.due).toList()
      ..sort((a, b) => s.cardNow(a).due.compareTo(s.cardNow(b).due));
    final household = s.billsDue.where((b) => !b.isCard && !b.isCardEmi && !s.loanDone(b)).toList()
      ..sort((a,b) => a.nextDue(month).compareTo(b.nextDue(month)));
    return Scaffold(
      appBar: AppBar(title: Text(l('moneyTab')), actions: [
        IconButton(tooltip: l('settings'), icon: const Icon(Icons.settings_outlined),
            onPressed: () => open(const SettingsScreen())),
        TextButton.icon(
            onPressed: () => showAddSheet(context, paymentsOnly: true),
            icon: const Icon(Icons.add),
            label: Text(l('add'))),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        Wrap(spacing: 8, children: [
          for (final entry in [(0, 'toPayTab'), (1, 'spendingTab'), (2, 'planTab')])
            ChoiceChip(label: Text(l(entry.$2)), selected: _section == entry.$1,
                onSelected: (_) => setState(() => _section = entry.$1)),
        ]),
        const SizedBox(height: 12),
        if (_section == 0)
          HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'UNPAID BILLS + HELPERS DUE',
                  style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6),
                ),
                const SizedBox(height: 4),
                Text(
                  rupees(s.totalDueNow()),
                  style: const TextStyle(
                      color: Colors.white,
                      fontFamily: amountFont,
                      fontSize: 36,
                      fontWeight: FontWeight.w800),
                ),
                Text(
                  s.totalDueNow() == 0
                      ? 'All caught up'
                      : '${household.length + due.length} due item(s)',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
        if (_section == 1)
          HeroCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${monthNames[s.lang]![month.month - 1]} · ${l('costsSoFar')}',
                style: TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
            Text(rupees(s.totalSpend(month)),
                style: const TextStyle(
                    color: Colors.white,
                    fontFamily: amountFont,
                    fontSize: 36,
                    fontWeight: FontWeight.w800)),
            Text(l('includesUnpaid'), style: const TextStyle(color: Colors.white)),
            for (final row in [
              (l('splitHelpers'), s.spentOn('helpers', month)),
              (l('splitGroceries'), s.spentOn('groceries', month)),
              (l('splitOther'), expenseSpend(s.expenses, month)),
            ])
              InkWell(
                  onTap: () => open(const ReportsScreen()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Expanded(child: Text(row.$1, style: const TextStyle(color: Colors.white))),
                      Text(rupees(row.$2), style: const TextStyle(color: Colors.white)),
                      const Icon(Icons.chevron_right, size: 18, color: Colors.white),
                    ]),
                  )),
          ])),
        if (_section == 0 && s.totalDueNow() > 0)
          Card(
            child: ListTile(
              leading: const Text('👥', style: TextStyle(fontSize: 24)),
              title: Text(l('helperGroceryDues')),
              subtitle: const Text('Tap to view or pay'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(rupees(s.totalDueNow()),
                      style: const TextStyle(
                          fontFamily: amountFont, fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right),
                ],
              ),
              onTap: () => showDues(context, s),
            ),
          ),
        if (_section == 0 && household.isNotEmpty)
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(leading: Text(expenseCat(household.first.category).emoji),
                title: Text(household.first.fullTitle(s.lang)),
                subtitle: Text(shortDate(s.lang, household.first.nextDue(month))),
                trailing: Text(rupees(household.first.partTotal > 0 ? s.billLeft(household.first) : household.first.amount))),
              FilledButton(onPressed: () => payBillFlow(context, household.first), child: Text(l('recordPayment'))),
            ]))),
        if (_section == 0 && due.isNotEmpty)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Text('💳', style: TextStyle(fontSize: 24)),
                        title: Text(due.first.cardTitle),
                        subtitle: Text(shortDate(s.lang, s.cardNow(due.first).due)),
                        trailing: Text(rupees(s.cardNow(due.first).left),
                            style: const TextStyle(
                                fontFamily: amountFont, fontWeight: FontWeight.w700))),
                    FilledButton(
                        onPressed: () => payCardFlow(context, due.first),
                        child: Text(l('recordPayment'))),
                  ]))),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) {
          final columns = box.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 260 ? 1 : 2;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final item in <(String, String, Widget)>[
              if (_section == 0) ...[
                ('💳', 'cardsTitle', const CardsScreen()),
                ('🏦', 'loansTitle', const LoansScreen()),
              ],
              if (_section == 2) ...[
                ('🎯', 'budgets', const BudgetsScreen()),
                ('🧮', 'whatIf', const WhatIfScreen()),
              ],
            ])
              SizedBox(
                  width: (box.maxWidth - (columns - 1) * 8) / columns,
                  child: Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                          leading: Text(item.$1, style: const TextStyle(fontSize: 22)),
                          title: Text(l(item.$2)),
                          onTap: () => open(item.$3)))),
          ]);
        }),
        for (final item in <(String, String, Widget)>[
          if (_section == 0) ...[
            ('🧾', 'householdBills', const PaymentsScreen(initialPart: 1)),
            ('👥', 'helperBills', const PaymentsScreen()),
          ],
          if (_section == 1) ...[
            ('🧾', 'expBillsAndExpenses', const PaymentsScreen(initialPart: 1)),
            ('📊', 'reports', const ReportsScreen()),
          ],
          if (_section == 2) ('📈', 'wiYearTitle', const YearAheadScreen()),
        ])
          Card(
              child: ListTile(
                  leading: SizedBox(
                      width: 32,
                      child: Center(child: Text(item.$1, style: const TextStyle(fontSize: 24)))),
                  title: Text(l(item.$2)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => open(item.$3))),
      ]),
    );
  }
}
