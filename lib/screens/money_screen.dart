import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../strings.dart';
import '../theme.dart';
import 'add_sheet.dart';
import 'budgets_screen.dart';
import 'cards_screen.dart';
import 'expenses_screen.dart';
import 'reports_screen.dart';
import 'whatif_more.dart';
import 'whatif_screen.dart';

class MoneyScreen extends StatelessWidget {
  const MoneyScreen({super.key});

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
        TextButton.icon(
            onPressed: () => showAddSheet(context),
            icon: const Icon(Icons.add),
            label: Text(l('add'))),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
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
        if (household.isNotEmpty)
          Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(leading: Text(expenseCat(household.first.category).emoji),
                title: Text(household.first.fullTitle(s.lang)),
                subtitle: Text(shortDate(s.lang, household.first.nextDue(month))),
                trailing: Text(rupees(household.first.partTotal > 0 ? s.billLeft(household.first) : household.first.amount))),
              FilledButton(onPressed: () => payBillFlow(context, household.first), child: Text(l('recordPayment'))),
            ]))),
        if (due.isNotEmpty)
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
              ('💳', 'cardsTitle', const CardsScreen()),
              ('🏦', 'loansTitle', const LoansScreen()),
              ('🎯', 'budgets', const BudgetsScreen()),
              ('🧮', 'whatIf', const WhatIfScreen()),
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
          ('🧾', 'expBillsAndExpenses', const PaymentsScreen(initialPart: 1)),
          ('👥', 'bills', const PaymentsScreen()),
          ('📊', 'reports', const ReportsScreen()),
          ('📈', 'wiYearTitle', const YearAheadScreen()),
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
