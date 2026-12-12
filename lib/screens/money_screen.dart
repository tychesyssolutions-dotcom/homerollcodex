import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../strings.dart';
import '../theme.dart';
import 'add_sheet.dart';
import 'all_payments_screen.dart';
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
        TextButton.icon(
            onPressed: () => showAddSheet(context, paymentsOnly: true),
            icon: const Icon(Icons.add),
            label: Text(l('recordShort'))),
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
            // "Tap to view or pay": the breakdown of everything due.
            onTap: () => showDues(context, s),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l('allDueTitle').toUpperCase(),
                  style: TextStyle(
                      color: AppColors.gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6),
                ),
                const SizedBox(height: 4),
                Text(
                  rupees(s.allDueNow()),
                  style: const TextStyle(
                      color: Colors.white,
                      fontFamily: amountFont,
                      fontSize: 36,
                      fontWeight: FontWeight.w800),
                ),
                Text(
                  s.allDueNow() == 0 ? l('allCaughtUp') : l('tapToViewOrPay'),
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
            Text(rupees(s.totalSpend(month).roundToDouble()),
                style: const TextStyle(
                    color: Colors.white,
                    fontFamily: amountFont,
                    fontSize: 36,
                    fontWeight: FontWeight.w800)),
            Text(l('includesUnpaid'), style: const TextStyle(color: Colors.white)),
            for (final row in [
              (l('splitHelpers'), s.spentOn('helpers', month)),
              (l('splitGroceries'), s.spentOn('groceries', month)),
              // Purchases written as Groceries are in the Groceries row.
              (l('splitOther'), s.spentOther(month)),
            ])
              InkWell(
                  onTap: () => open(const ReportsScreen()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Expanded(child: Text(row.$1, style: const TextStyle(color: Colors.white))),
                      Text(rupees(row.$2.roundToDouble()), style: const TextStyle(color: Colors.white)),
                      const Icon(Icons.chevron_right, size: 18, color: Colors.white),
                    ]),
                  )),
          ])),
        const SizedBox(height: 10),
        if (_section == 0 && s.totalDueNow() > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: ListTile(
                leading: const Text('👥', style: TextStyle(fontSize: 24)),
                title: Text(l('helperGroceryDues')),
                subtitle: Text(l('tapToViewOrPay')),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(rupees(s.totalDueNow()),
                      style: const TextStyle(fontFamily: amountFont, fontWeight: FontWeight.w700)),
                  const Icon(Icons.chevron_right),
                ]),
                onTap: () => showDues(context, s),
              ),
            ),
          ),
        if (_section == 0)
          for (final b in household)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ListTile(
                                leading: Text(expenseCat(b.category).emoji,
                                    style: const TextStyle(fontSize: 24)),
                                title: Text(b.fullTitle(s.lang)),
                                subtitle: Text(dueWords(s, b.nextDue(month)),
                                    style: TextStyle(
                                        color: dueSoon(s, b.nextDue(month)) ? AppColors.warnText : null,
                                        fontWeight: dueSoon(s, b.nextDue(month)) ? FontWeight.w700 : null)),
                                trailing: Text(
                                    rupees(b.partTotal > 0 ? s.billLeft(b) : b.amount),
                                    style: const TextStyle(
                                        fontFamily: amountFont,
                                        fontWeight: FontWeight.w700))),
                            FilledButton(
                                onPressed: () => payBillFlow(context, b),
                                child: Text(l('recordPayment'))),
                          ]))),
            ),
        if (_section == 0)
          for (final c in due)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Text('💳', style: TextStyle(fontSize: 24)),
                                title: Text(c.cardTitle),
                                subtitle: Text(dueWords(s, s.cardNow(c).due, payBy: true),
                                    style: TextStyle(
                                        color: dueSoon(s, s.cardNow(c).due) ? AppColors.warnText : null,
                                        fontWeight: dueSoon(s, s.cardNow(c).due) ? FontWeight.w700 : null)),
                                trailing: Text(rupees(s.cardNow(c).left),
                                    style: const TextStyle(
                                        fontFamily: amountFont,
                                        fontWeight: FontWeight.w700))),
                            FilledButton(
                                onPressed: () => payCardFlow(context, c),
                                child: Text(l('recordPayment'))),
                          ]))),
            ),
        // Plan ahead: the one number that matters first, next month's likely cost.
        if (_section == 2)
          Builder(builder: (context) {
            final f = s.forecast();
            if (f.isEmpty) return const SizedBox.shrink();
            final next = f.first;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: HeroCard(
                onTap: () => open(const YearAheadScreen()),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l('nextMonthLikely').replaceAll('{m}', monthNames[s.lang]![next.month.month - 1]).toUpperCase(),
                      style: TextStyle(color: AppColors.gold, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                  const SizedBox(height: 4),
                  Text(rupees(next.total.roundToDouble()),
                      style: const TextStyle(
                          color: Colors.white, fontFamily: amountFont, fontSize: 36, fontWeight: FontWeight.w800)),
                  Text(l('nextMonthSub'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
            );
          }),
        const SizedBox(height: 2),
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
            ('🧾', 'allBillsExpenses', const PaymentsScreen(initialPart: 1)),
            ('📜', 'allPaymentsTitle', const AllPaymentsScreen()),
          ],
          if (_section == 1) ...[
            ('🧾', 'expBillsAndExpenses', const PaymentsScreen(initialPart: 1)),
            ('📊', 'reports', const ReportsScreen()),
            ('📜', 'allPaymentsTitle', const AllPaymentsScreen()),
          ],
          if (_section == 2) ('📈', 'wiYearTitle', const YearAheadScreen()),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Card(
                child: ListTile(
                    leading: SizedBox(
                        width: 32,
                        child: Center(child: Text(item.$1, style: const TextStyle(fontSize: 24)))),
                    title: Text(l(item.$2)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(item.$3))),
          ),
      ]),
    );
  }
}

/// "Due today", "Due tomorrow", "3 days late", "Due 21 Dec" (or "Pay by").
String dueWords(AppState s, DateTime due, {bool payBy = false}) {
  final t = s.now();
  final days = DateTime(due.year, due.month, due.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  String l(String k) => tr(s.lang, k);
  if (days == -1) return l('oneDayLate');
  if (days < 0) return l('daysLate').replaceAll('{n}', '${-days}');
  if (days == 0) return l('dueTodayWord');
  if (days == 1) return l('dueTomorrowWord');
  return l(payBy ? 'payByD' : 'dueOnD').replaceAll('{d}', shortDate(s.lang, due));
}

/// Late, today or within 3 days: shown in the warning colour.
bool dueSoon(AppState s, DateTime due) {
  final t = s.now();
  return DateTime(due.year, due.month, due.day).difference(DateTime(t.year, t.month, t.day)).inDays <= 3;
}
