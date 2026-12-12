// Budgets: a monthly limit for any kind of spending, with bars that turn
// amber at 80% and red when crossed.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart' show roundRupees;
import '../expenses.dart';
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import 'today_screen.dart' show BudgetBar;
import 'widgets.dart';

/// Every kind a budget can be set for: helpers, groceries, expense kinds.
List<String> budgetKeys() =>
    // The 'groceries' purchase kind shares the Groceries budget.
    ['helpers', 'groceries', for (final c in expenseCats) if (c.key != 'groceries') c.key];

Color budgetColor(double used) => used >= 1
    ? AppColors.warn
    : used >= 0.8
        ? const Color(0xFFD99A32)
        : AppColors.success;

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final t = s.now();
    final month = DateTime(t.year, t.month);
    final budgets = s.categoryBudgets;
    final total = s.totalSpend(month);
    final monthly = s.monthlyBudget;
    final daysLeft = DateTime(t.year, t.month + 1, 0).day - t.day;

    return Scaffold(
      appBar: AppBar(
        title: Text(l('budgets')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  elevation: 0),
              onPressed: () => editBudget(context, null),
              icon: const Icon(Icons.add),
              label: Text(l('add')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          HeroCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${monthNames[s.lang]![t.month - 1]} · ${l('wholeMonth')}'.toUpperCase(),
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                    monthly > 0
                        ? '${rupees(total.roundToDouble())}  /  ${rupees(monthly)}'
                        : rupees(total.roundToDouble()),
                    style: const TextStyle(
                        fontFamily: amountFont,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
                const SizedBox(height: 8),
                // Readable on the dark card: outlined in white, white text.
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.transparent,
                      side: const BorderSide(color: Colors.white70, width: 1.5)),
                  onPressed: () async {
                    final r = await askNumber(context, lang: s.lang, title: l('wholeMonthBudget'),
                        label: '₹', initial: monthly > 0 ? monthly : null);
                    if (r != null) await s.setMonthlyBudget(r.value);
                  },
                  icon: Icon(monthly > 0 ? Icons.edit_outlined : Icons.add, size: 18),
                  label: Text(l(monthly > 0 ? 'changeMonthBudget' : 'setMonthBudget')),
                ),
                const BudgetBar(),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (budgets.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Column(
                children: [
                  Text('🎯\n\n${l('budgetsEmpty')}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                children: [
                  for (final (i, e) in budgets.entries.indexed) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.divider),
                    Builder(builder: (_) {
                      final spent = s.spentOn(e.key, month);
                      final used = spent / e.value;
                      return InkWell(
                        onTap: () => editBudget(context, e.key),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                Expanded(
                                    child: Text(s.budgetName(e.key),
                                        style: const TextStyle(
                                            fontSize: 15.5, fontWeight: FontWeight.w700))),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text('${rupees(spent.roundToDouble())} / ${rupees(e.value)}',
                                        style: TextStyle(
                                            fontFamily: amountFont,
                                            fontWeight: FontWeight.w700,
                                            color: used >= 0.8 ? AppColors.warn : AppColors.ink)),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: used.clamp(0.0, 1.0),
                                  minHeight: 10,
                                  color: budgetColor(used),
                                  backgroundColor: AppColors.divider,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                  spent > e.value
                                      ? l('budgetOverBy')
                                          .replaceAll('{x}', rupees(roundRupees(spent - e.value)))
                                      : l('budgetUsed')
                                          .replaceAll('{p}', '${(used * 100).floor()}')
                                          .replaceAll('{x}', rupees(roundRupees(e.value - spent))),
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: used >= 0.8 ? FontWeight.w700 : FontWeight.w400,
                                      color: used >= 0.8 ? AppColors.warn : AppColors.muted)),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
          Text(l('budgetsWhy').replaceAll('{n}', '$daysLeft'),
              style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ],
      ),
    );
  }
}

/// Set or change the budget for one kind ([key] null: pick the kind).
Future<void> editBudget(BuildContext context, String? key) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BudgetSheet(initial: key),
    );

class _BudgetSheet extends StatefulWidget {
  const _BudgetSheet({this.initial});
  final String? initial;

  @override
  State<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends State<_BudgetSheet> {
  late String? _key = widget.initial;
  late final _amount = TextEditingController(
      text: widget.initial == null
          ? ''
          : qtyText(context.read<AppState>().categoryBudgets[widget.initial] ?? 0));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final last = DateTime(s.now().year, s.now().month - 1);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('budgetSet'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (widget.initial == null)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in budgetKeys())
                  ChoiceChip(
                    label: Text(s.budgetName(k)),
                    selected: _key == k,
                    showCheckmark: false,
                    onSelected: (_) => setState(() {
                      _key = k;
                      final had = s.categoryBudgets[k];
                      _amount.text = had == null ? '' : qtyText(had);
                    }),
                  ),
              ])
            else
              Text(s.budgetName(_key!),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (_key != null) ...[
              const SizedBox(height: 12),
              AmountBox(
                question: l('budgetPerMonth'),
                controller: _amount,
                hint: l('budgetLastMonth').replaceAll('{x}', rupees(s.spentOn(_key!, last))),
              ),
            ],
            const SizedBox(height: 16),
            ListenableBuilder(
              listenable: _amount,
              builder: (context, _) {
                final v = parseAmount(_amount.text);
                return FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: _key == null || v == null || v <= 0
                      ? null
                      : () async {
                          await s.setCategoryBudget(_key!, parseAmount(_amount.text) ?? v);
                          if (context.mounted) Navigator.pop(context);
                        },
                  child: Text(l('save'), style: const TextStyle(fontSize: 18)),
                );
              },
            ),
            if (widget.initial != null)
              TextButton(
                onPressed: () async {
                  await s.setCategoryBudget(_key!, 0);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(l('budgetRemove'), style: TextStyle(color: AppColors.warn)),
              ),
          ],
        ),
      ),
    );
  }
}
