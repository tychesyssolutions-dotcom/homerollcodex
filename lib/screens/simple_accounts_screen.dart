import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart' show roundRupees;
import '../expenses.dart' show expenseSpend;
import '../grocery.dart' show grocerySpend;
import '../strings.dart';
import '../theme.dart';
import 'days_flow_screen.dart';
import 'expenses_screen.dart' show BillRule, MonthlyBillsList, PaymentsScreen, openAddExpense;
import 'vendor_detail_screen.dart';
import 'vendor_form_screen.dart';

/// "లెక్కలు" (accounts), Simple version: who is owed how much. Tap a name for
/// their page (I paid, calendar, bill). Stopped helpers stay while owed.
class SimpleAccountsScreen extends StatelessWidget {
  const SimpleAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final people = [
      for (final v in s.vendors)
        if (v.worksOn(today) || s.outstandingFor(v) != 0) v,
    ];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(l('reports'), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            // The month in one look, the one rule, the bills, and writing an
            // expense (as in the Simple mockup).
            Builder(builder: (_) {
              final m = DateTime(today.year, today.month);
              final all = s.totalSpend(m);
              final groceries = grocerySpend(s.groceries, m);
              final other = expenseSpend(s.expenses, m);
              final helpers = roundRupees(all - groceries - other);
              return HeroCard(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l('spentSoFar'),
                      style: TextStyle(color: AppColors.gold, fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(rupees(all.roundToDouble()),
                      style: const TextStyle(
                          color: Colors.white,
                          fontFamily: amountFont,
                          fontSize: 32,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                      '${l('splitHelpers')} ${rupees(helpers)} · ${l('splitGroceries')} ${rupees(groceries)} · ${l('splitOther')} ${rupees(other)}',
                      style: const TextStyle(color: Colors.white, fontSize: 14)),
                ]),
              );
            }),
            const SizedBox(height: 12),
            const BillRule(),
            const SizedBox(height: 12),
            const MonthlyBillsList(),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white),
              onPressed: () => openAddExpense(context),
              child: Text('＋ ${l('expWrite')}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 20),
            for (final v in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    title: Text(v.fullName(s.lang),
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        v.worksOn(today)
                            ? l('kind_${v.kind.name}')
                            : l('stoppedOn')
                                .replaceAll('{d}', shortDate(s.lang, DateTime.parse(v.endDate))),
                        style: const TextStyle(fontSize: 15)),
                    trailing: Builder(builder: (_) {
                      final owed = s.outstandingFor(v);
                      return Text(owed < 0 ? l('creditAhead').replaceAll('{x}', rupees(-owed)) : rupees(owed),
                          style: TextStyle(
                              fontFamily: amountFont,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: owed > 0 ? AppColors.primary : AppColors.muted));
                    }),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!))),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56), backgroundColor: AppColors.card),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const PaymentsScreen(initialPart: 2))),
              icon: const Text('🧾', style: TextStyle(fontSize: 22)),
              label: Text(l('expBillsAndExpenses'), style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56), backgroundColor: AppColors.card),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const DaysFlowScreen())),
              icon: const Icon(Icons.date_range_outlined),
              label: Text(l('severalDaysBtn'), style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56), backgroundColor: AppColors.card),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const VendorFormScreen())),
              icon: const Icon(Icons.add),
              label: Text(l('addHelper'), style: const TextStyle(fontSize: 18)),
            ),
          ],
        ),
      ),
    );
  }
}
