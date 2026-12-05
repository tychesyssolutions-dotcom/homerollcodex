// One list of every rupee paid: helpers, bills, purchases and card bills,
// newest first, with how it was paid. Tap to change; export as a CSV file.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../models.dart';
import '../share_dir.dart';
import '../strings.dart';
import '../theme.dart';
import 'expenses_screen.dart' show AddExpenseScreen;
import 'vendor_detail_screen.dart' show editPaymentSheet;
import 'widgets.dart';

class _Row {
  _Row(this.date, this.who, this.how, this.amount, {this.payment, this.expense});
  final String date; // yyyy-MM-dd
  final String who;
  final String how;
  final double amount;
  final Payment? payment;
  final Expense? expense;
}

class AllPaymentsScreen extends StatefulWidget {
  const AllPaymentsScreen({super.key});

  @override
  State<AllPaymentsScreen> createState() => _AllPaymentsScreenState();
}

class _AllPaymentsScreenState extends State<AllPaymentsScreen> {
  List<Payment>? _helper;
  String _filter = 'all'; // all, helpers, bills

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await context.read<AppState>().allHelperPayments();
    if (mounted) setState(() => _helper = p);
  }

  List<_Row> _rows(AppState s) {
    final names = {for (final v in s.vendors) v.id: v.fullName(s.lang)};
    final rows = <_Row>[
      if (_filter != 'bills')
        for (final p in _helper ?? const <Payment>[])
          if (p.kind != PaymentKind.extra)
            _Row(p.date, names[p.vendorId] ?? '—',
                p.note.isEmpty ? payMethodLabel(s.lang, 'cash', emoji: false) : p.note, p.amount,
                payment: p),
      if (_filter != 'helpers')
        for (final e in s.expenses)
          _Row(
              e.date,
              [expenseCat(e.category == cardRepay ? 'card' : e.category).name(s.lang), if (e.note.isNotEmpty) e.note]
                  .join(' · '),
              [
                payMethodLabel(s.lang, e.method, emoji: false),
                // Part of a bigger bill: say so, with the bill's total.
                if (e.billId != null && e.billTotal > e.amount + 0.5)
                  tr(s.lang, 'partOfX').replaceAll('{x}', rupees(e.billTotal)),
              ].join(' · '),
              e.amount,
              expense: e),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return rows;
  }

  Future<void> _export(AppState s, List<_Row> rows) async {
    String q(String x) => '"${x.replaceAll('"', '""')}"';
    final csv = StringBuffer('Date,Paid to,How,Amount\n');
    for (final r in rows) {
      csv.writeln('${r.date},${q(r.who)},${q(r.how)},${r.amount.toStringAsFixed(2)}');
    }
    final f = File('${(await shareDir()).path}/homeroll_payments.csv');
    await f.writeAsString(csv.toString());
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/csv')]));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    // Edits elsewhere (delete, change) reload the helper payments.
    final rows = _rows(s);
    String? lastMonth;
    return Scaffold(
      appBar: AppBar(title: Text(l('allPaymentsTitle')), actions: [
        IconButton(
            tooltip: l('exportCsv'),
            icon: const Icon(Icons.ios_share),
            onPressed: rows.isEmpty ? null : () => _export(s, rows)),
      ]),
      body: _helper == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              Wrap(spacing: 8, children: [
                for (final (k, label) in [('all', 'filterAll'), ('helpers', 'vendors'), ('bills', 'expBillsAndExpenses')])
                  ChoiceChip(
                      label: Text(l(label)),
                      selected: _filter == k,
                      onSelected: (_) => setState(() => _filter = k)),
              ]),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Text(l('noPaymentsYet'),
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                ),
              for (final r in rows) ...[
                if (r.date.substring(0, 7) != lastMonth) ...[
                  Builder(builder: (_) {
                    lastMonth = r.date.substring(0, 7);
                    final d = DateTime.parse(r.date);
                    final sum = rows
                        .where((x) => x.date.startsWith(lastMonth!))
                        .fold(0.0, (a, x) => a + x.amount);
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                      child: Row(children: [
                        Expanded(
                            child: Text('${monthNames[s.lang]![d.month - 1]} ${d.year}',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
                        Text(rupees(sum.roundToDouble()),
                            style: const TextStyle(fontFamily: amountFont, fontWeight: FontWeight.w700)),
                      ]),
                    );
                  }),
                ],
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    title: Text(r.who, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${shortDate(s.lang, DateTime.parse(r.date))} · ${r.how}'),
                    trailing: Text(rupees(r.amount),
                        style: const TextStyle(
                            fontFamily: amountFont, fontSize: 16, fontWeight: FontWeight.w700)),
                    onTap: () async {
                      if (r.payment != null) {
                        await editPaymentSheet(context, s, r.payment!);
                        await _load();
                      } else if (r.expense != null) {
                        await Navigator.push(context,
                            MaterialPageRoute(builder: (_) => AddExpenseScreen(edit: r.expense)));
                      }
                    },
                  ),
                ),
              ],
            ]),
    );
  }
}
