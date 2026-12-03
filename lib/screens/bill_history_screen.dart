import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'bill_screen.dart' show billTitle;

/// Every month's bill for one helper, newest first: the bill amount, what
/// was paid and on which dates, and whether anything is left.
class BillHistoryScreen extends StatelessWidget {
  const BillHistoryScreen({super.key, required this.vendorId});
  final int vendorId;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = s.vendors.where((x) => x.id == vendorId).firstOrNull;
    if (v == null) return Scaffold(appBar: AppBar(title: Text(l('billHistory'))),
        body: Center(child: Text(l('noData'))));
    final first = periodMonthOf(v, DateTime.parse(v.startDate));
    final last = s.currentPeriodMonth(v);
    final months = <DateTime>[];
    for (var m = last; !m.isBefore(first); m = DateTime(m.year, m.month - 1)) {
      months.add(m);
    }

    return Scaffold(
      appBar: AppBar(title: Text('${l('billHistory')} · ${v.fullName(s.lang)}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final m in months) _MonthCard(vendor: v, month: m, current: m == last),
        ],
      ),
    );
  }
}

class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.vendor, required this.month, required this.current});
  final Vendor vendor;
  final DateTime month;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final b = s.billFor(vendor, month);
    final amount = b.gross + b.extrasTotal;
    final paid = [
      for (final p in s.paymentsFor(vendor, month))
        if (p.kind != PaymentKind.extra) p
    ]..sort((a, c) => a.date.compareTo(c.date));
    final left = b.due + s.previousBalanceFor(vendor, month);
    final Color tone;
    final String status;
    if (current) {
      tone = AppColors.primary;
      status = l('billRunning');
    } else if (left <= 0.5) {
      tone = AppColors.success;
      status = '${l('billPaid')} ✓';
    } else {
      tone = AppColors.warn;
      status = '${l('billLeft')} ${rupees(left)}';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(billTitle(b, s.lang),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                Text(rupees(amount),
                    style: const TextStyle(
                        fontFamily: amountFont, fontSize: 20, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(status,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tone)),
              ),
            ),
            if (b.paidDaily > 0) ...[
              const SizedBox(height: 8),
              Text('${l('paysDailyBadge')}: ${rupees(b.paidDaily)}',
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            ],
            if (paid.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(l('paidOn'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
              for (final p in paid)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle, size: 18, color: AppColors.success),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            shortDate(s.lang, DateTime.parse(p.date)) +
                                (p.note.isEmpty ? '' : ' · ${p.note}'),
                            style: const TextStyle(fontSize: 16)),
                      ),
                      Text(rupees(p.amount),
                          style: const TextStyle(
                              fontFamily: amountFont, fontSize: 16, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            ] else if (!current && amount > 0 && b.paidDaily == 0) ...[
              const SizedBox(height: 8),
              Text(l('billNotPaid'), style: TextStyle(fontSize: 15, color: AppColors.warn)),
            ],
          ],
        ),
      ),
    );
  }
}
