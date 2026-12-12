import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../grocery.dart';
import '../models.dart';
import '../expenses.dart';
import '../strings.dart';
import 'budgets_screen.dart';
import 'cards_screen.dart' show CardNotCountedNote, payCardFlow;
import 'expenses_screen.dart' show PaymentsScreen, payBillFlow;
import 'grocery_screen.dart' show openGroceries;
import 'share_month_sheet.dart' show showShareMonth;
import 'money_screen.dart' show dueWords;
import 'today_screen.dart' show showDues, vendorNeedsRate;
import 'vendor_detail_screen.dart' show VendorDetailScreen;
import 'vendor_form_screen.dart' show VendorFormScreen;
import 'whatif_screen.dart';
import '../theme.dart';

/// Each helper keeps one colour on every chart (by position in the helper
/// list); groceries and vegetables have their own.
// Helpers use helperColor (same as their cards).

const _groceryColor = Color(0xFF9A4A08);
const _vegColor = Color(0xFF66A80F);

/// One coloured part of a month's spending.
class _Part {
  _Part(this.key, this.label, this.pic, this.color, this.amount,
      {this.vendor, this.split = const []});
  final String key;
  final String label;
  final String pic;
  final Color color;
  final double amount;
  final Vendor? vendor;

  /// Several bills of one kind: each one's share ("Home ₹1,240").
  final List<(String, double)> split;
}

const _expenseColors = [
  Color(0xFF16A085),
  Color(0xFFD35400),
  Color(0xFFC0392B),
  Color(0xFF2F6DB5),
  Color(0xFF8E44AD),
  Color(0xFFB7950B),
  Color(0xFF1ABC9C),
  Color(0xFF5D6D7E),
  Color(0xFFE67E22),
  Color(0xFFAD1457),
  Color(0xFF6D4C41),
  Color(0xFF283593),
  Color(0xFF00838F),
  Color(0xFF558B2F),
  Color(0xFF7F8C8D),
];

List<_Part> _partsFor(AppState s, DateTime month) {
  final parts = <_Part>[];
  for (var i = 0; i < s.vendors.length; i++) {
    final v = s.vendors[i];
    final a = s.helperSpend(v, month);
    if (a > 0) {
      parts.add(_Part(
          'v${v.id}', v.fullName(s.lang), workPicture(v.presetKey, v.kind), helperColor(v.id), a,
          vendor: v));
    }
  }
  final groc = grocerySpend(s.groceries.where((g) => !g.isVeg).toList(), month);
  if (groc > 0) parts.add(_Part('g', tr(s.lang, 'groceries'), '🛒', _groceryColor, groc));
  final veg = grocerySpend(s.groceries.where((g) => g.isVeg).toList(), month);
  if (veg > 0) parts.add(_Part('veg', tr(s.lang, 'vegList'), '🥕', _vegColor, veg));
  final spent = spendByCategory(s.expenses, month);
  for (var i = 0; i < expenseCats.length; i++) {
    final c = expenseCats[i];
    final a = spent[c.key] ?? 0;
    if (a > 0) {
      // Split by bill when more than one bill of this kind was paid.
      final key = ymd(month).substring(0, 7);
      final byBill = <int?, double>{};
      for (final e in s.expenses) {
        if (e.category == c.key && e.date.startsWith(key)) {
          byBill[e.billId] = (byBill[e.billId] ?? 0) + e.amount;
        }
      }
      final named = byBill.keys.where((id) => id != null).length;
      final split = named < 2 && !(named == 1 && byBill.containsKey(null))
          ? const <(String, double)>[]
          : [
              for (final e in byBill.entries)
                (
                  e.key == null
                      ? tr(s.lang, 'splitOtherSpend')
                      : s.bills.where((b) => b.id == e.key).firstOrNull?.title(s.lang) ??
                          c.name(s.lang),
                  e.value
                ),
            ];
      parts.add(_Part(
          'e_${c.key}', c.name(s.lang), c.emoji, _expenseColors[i % _expenseColors.length], a,
          split: split));
    }
  }
  return parts;
}

/// Spending over the last 6 months (stacked by helper), and any month in
/// detail: a ring chart, who got how much, and a table of days and payments.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late DateTime _month;
  bool _loadFailed = false;

  Future<void> _selectMonth(DateTime month) async {
    setState(() { _month = month; _loadFailed = false; });
    try {
      await context.read<AppState>().ensureMonth(month);
    } catch (_) {
      if (mounted && _month == month) setState(() => _loadFailed = true);
    }
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final now = s.now();
    _month = DateTime(now.year, now.month);
    s.ensureMonths([
      for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final now = s.now();
    final months = [for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)];
    final stacks = [for (final m in months) s.isMonthLoaded(m) ? _partsFor(s, m) : <_Part>[]];
    final totals = [for (final p in stacks) p.fold(0.0, (a, b) => a + b.amount)];
    final maxSpend = totals.fold(0.0, (a, b) => b > a ? b : a);
    final finished = [
      for (var i = 0; i < 5; i++)
        if (totals[i] > 0) totals[i]
    ];
    final avg = finished.isEmpty ? 0.0 : finished.reduce((a, b) => a + b) / finished.length;
    double yearTotal = 0;
    for (var m = 1; m <= now.month; m++) {
      final d = DateTime(now.year, m);
      if (s.isMonthLoaded(d)) yearTotal += s.totalSpend(d);
    }

    final parts = _partsFor(s, _month)..sort((a, b) => b.amount.compareTo(a.amount));
    final monthTotal = parts.fold(0.0, (a, b) => a + b.amount);
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final monthName = '${monthNames[s.lang]![_month.month - 1]} ${_month.year}';

    return Scaffold(
      appBar: AppBar(
        title: Text(l('reports'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      // Try a raise, more milk, a new cook... on a copy of the numbers.
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                          onPressed: () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => const WhatIfScreen())),
                          icon: const Text('🧮', style: TextStyle(fontSize: 18)),
                          label: Text(l('whatIf'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => const BudgetsScreen())),
                          icon: const Text('🎯', style: TextStyle(fontSize: 18)),
                          label: Text(l('budgets'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Always shown (it is about today, whatever month is open), so
            // the page doesn't jump when the month changes.
            Builder(builder: (context) {
                final billCount = s.unpaidHouseholdBills.length + s.unpaidCards.length;
                final yetToPay = s.allDueNow();
                if (yetToPay <= 0) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    color: AppColors.warnSoft,
                    child: ListTile(
                      leading: Icon(Icons.schedule_outlined, color: AppColors.warn),
                      title: Text(l('yetToPayMonth'),
                          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.warnText)),
                      subtitle: Text(
                        billCount > 0
                            ? l(billCount == 1 ? 'yetToPaySubOne' : 'yetToPaySub').replaceAll('{n}', '$billCount')
                            : l('yetToPayHelpersSub'),
                        style: TextStyle(fontSize: 12.5, color: AppColors.warnText),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(rupees(yetToPay),
                              style: TextStyle(
                                  fontFamily: amountFont,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: AppColors.warnText)),
                          const SizedBox(width: 2),
                          Icon(Icons.chevron_right, color: AppColors.warnText),
                        ],
                      ),
                      onTap: () => showDues(context, s),
                    ),
                  ),
                );
              }),

            // ---- 6 months, stacked by helper ----
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(l('last6Months'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        ),
                        if (avg > 0)
                          Text('${l('average')} ${rupees(avg.roundToDouble())}',
                              style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (maxSpend <= 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(l('noData'),
                            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                      )
                    else
                      Semantics(
                        label: [
                          for (var i = 0; i < 6; i++)
                            '${monthNames[s.lang]![months[i].month - 1]} ${rupees(totals[i].roundToDouble())}'
                        ].join(', '),
                        child: ExcludeSemantics(
                          child: SizedBox(
                            height: 180,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                for (var i = 0; i < 6; i++)
                                  Expanded(
                                    child: _StackBar(
                                      label: monthNames[s.lang]![months[i].month - 1],
                                      parts: stacks[i],
                                      total: totals[i],
                                      max: maxSpend,
                                      selected: months[i] == _month,
                                      onTap: () => _selectMonth(months[i]),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    // What the colours mean.
                    if (maxSpend > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Wrap(spacing: 12, runSpacing: 6, children: [
                          for (final p in {for (final st in stacks) for (final p in st) p.key: p}.values)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(3))),
                              const SizedBox(width: 5),
                              Text(p.label, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                            ]),
                        ]),
                      ),
                    if (maxSpend > 0 && finished.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(l('trendHint'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ),
                    if (yearTotal > 0) ...[
                      Divider(height: 24, color: AppColors.divider),
                      Row(
                        children: [
                          Expanded(
                              child: Text('${l('yearTotal')} (${now.year})',
                                  style: const TextStyle(fontSize: 14))),
                          Text(rupees((yearTotal).roundToDouble()),
                              style: const TextStyle(
                                  fontFamily: amountFont,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // ---- One month: ring + who got how much ----
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: l('previous'),
                          onPressed: () =>
                              _selectMonth(DateTime(_month.year, _month.month - 1)),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Text('${l('monthReport')} · $monthName',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: l('next'),
                          onPressed: isCurrent
                              ? null
                              : () =>
                                  _selectMonth(DateTime(_month.year, _month.month + 1)),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_loadFailed)
                      TextButton(onPressed: () => _selectMonth(_month), child: Text(l('retry')))
                    else if (!s.isMonthLoaded(_month))
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (parts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                            _firstUse(s) != null && _month.isBefore(DateTime(_firstUse(s)!.year, _firstUse(s)!.month))
                                ? l('beforeStart').replaceAll('{d}', shortDate(s.lang, _firstUse(s)!))
                                : l('noData'),
                            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                      )
                    else ...[
                      Center(
                        child: SizedBox(
                          width: 190,
                          height: 190,
                          child: CustomPaint(
                            painter: _RingPainter(
                                _ringParts(parts, monthTotal, l('otherSmall')), monthTotal),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(l('total'),
                                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                  Text(rupees((monthTotal).roundToDouble()),
                                      style: const TextStyle(
                                          fontFamily: amountFont,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      for (final p in parts)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _openPart(context, s, p),
                          child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: p.color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(p.pic, style: const TextStyle(fontSize: 18)),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(p.label, style: const TextStyle(fontSize: 15))),
                                  Text('${(p.amount / monthTotal * 100).round()}%',
                                      style: TextStyle(
                                          fontFamily: amountFont,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: p.color)),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    width: 80,
                                    child: Text(rupees((p.amount).roundToDouble()),
                                        textAlign: TextAlign.end,
                                        style: const TextStyle(
                                            fontFamily: amountFont,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 44),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    // Its share of the month, same as the % beside it.
                                    value: p.amount / monthTotal,
                                    minHeight: 6,
                                    color: p.color,
                                    backgroundColor: p.color.withValues(alpha: 0.12),
                                  ),
                                ),
                              ),
                              for (final (name, amt) in p.split)
                                Padding(
                                  padding: const EdgeInsets.only(left: 44, top: 4),
                                  child: Row(children: [
                                    Expanded(
                                        child: Text(name,
                                            style: TextStyle(
                                                fontSize: 14, color: AppColors.muted))),
                                    Text(rupees((amt).roundToDouble()),
                                        style: TextStyle(
                                            fontFamily: amountFont,
                                            fontSize: 14,
                                            color: AppColors.muted)),
                                  ]),
                                ),
                            ],
                          ),
                        ),
                        ),
                    ],
                    // Money that actually left your hands this month, and what
                    // is not in the total yet (bills and cards count when paid).
                    if (s.isMonthLoaded(_month)) ...[
                      Divider(height: 24, color: AppColors.divider),
                      Row(children: [
                        Expanded(child: Text(l('paidOutMonth'), style: const TextStyle(fontSize: 14))),
                        Text(rupees(s.paidOutIn(_month).roundToDouble()),
                            style: const TextStyle(
                                fontFamily: amountFont, fontSize: 16, fontWeight: FontWeight.w700)),
                      ]),
                      // Card bills paid but left out of spending (purchases
                      // written one by one): say so, so the totals add up.
                      for (final (card, amt) in s.cardBillsNotCounted(_month))
                        CardNotCountedNote(card: card, amount: amt.roundToDouble()),
                      if (isCurrent && s.billsDueNow() > 0.5)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              l('notInTotalYet').replaceAll('{x}', rupees(s.billsDueNow().roundToDouble())),
                              style: TextStyle(fontSize: 13, color: AppColors.muted)),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // ---- The month as a table: helpers, bills and cards ----
            if (s.isMonthLoaded(_month))
              _MonthTable(month: _month, parts: parts, current: isCurrent),
          ],
        ),
      ),
    );
  }
}

class _MonthTable extends StatelessWidget {
  const _MonthTable({required this.month, required this.parts, this.current = false});
  final DateTime month;
  final List<_Part> parts;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);

    final rows = <Widget>[];
    for (final p in parts.where((p) => p.vendor != null)) {
      final v = p.vendor!;
      final pm = s.periodMonthInView(v, month); // same bill as the Bills screen
      final b = s.billFor(v, pm);
      final paid = s
              .paymentsFor(v, pm)
              .where((x) => x.kind != PaymentKind.extra)
              .fold(0.0, (a, x) => a + x.amount) +
          b.paidDaily;
      final left = b.due + s.previousBalanceFor(v, pm);
      final earned = b.gross + b.extrasTotal;
      final wb = s.expectedBillFor(v, pm);
      final whole = wb.gross + wb.extrasTotal;
      final days = switch (v.kind) {
        VendorKind.staff =>
          b.daysWorked == 1 ? l('oneDay') : l('nDays').replaceAll('{n}', qtyText(b.daysWorked)),
        // No unit typed (water cans): "24 💧" rather than a bare number.
        VendorKind.delivery => v.unitText(s.lang).trim().isEmpty
            ? '${qtyText(b.units)} ${p.pic}'
            : '${qtyText(b.units)} ${v.unitText(s.lang)}',
        VendorKind.dhobi => '${qtyText(b.units)} 👕',
        VendorKind.fixed => null,
      };
      final settled = left <= 0.5;
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: AppColors.divider));
      rows.add(InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!))),
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 44,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(color: p.color, borderRadius: BorderRadius.circular(2)),
            ),
            Text(p.pic, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.fullName(s.lang),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (days != null) days,
                      // Bill still running: earned so far of the whole month
                      // (today's salary or price, so a raise shows).
                      if (whole > earned + 0.5)
                        l(s.expectedIsEstimate(v) ? 'earnedOfAbout' : 'earnedOfMonthly')
                            .replaceAll('{e}', rupees(earned.roundToDouble()))
                            .replaceAll('{m}', rupees(whole.roundToDouble()))
                      else
                        '${l('bill')} ${rupees((b.gross + b.extrasTotal).roundToDouble())}',
                      '${l('paidCol')} ${rupees((paid).roundToDouble())}',
                    ].join(' · '),
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(settled ? '✓' : rupees((left).roundToDouble()),
                    style: TextStyle(
                        fontFamily: amountFont,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: settled ? AppColors.success : AppColors.warn)),
                Text(settled ? l('allPaid') : l('leftCol'),
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ],
        ),
      ),
      ));
    }
    // This month: bills and cards still open, and helpers with no price yet.
    Widget simple(String pic, String name, String sub, String right, String rightSub, Color c,
            VoidCallback onTap) =>
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              const SizedBox(width: 14),
              Text(pic, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Text(sub, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(right,
                    style: TextStyle(fontFamily: amountFont, fontSize: 17, fontWeight: FontWeight.w700, color: c)),
                Text(rightSub, style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
            ]),
          ),
        );
    if (current) {
      for (final b in s.unpaidHouseholdBills) {
        if (rows.isNotEmpty) rows.add(Divider(height: 1, color: AppColors.divider));
        final left = b.partTotal > 0 ? s.billLeft(b) : b.amount;
        rows.add(simple(
            expenseCat(b.category).emoji,
            b.fullTitle(s.lang),
            '${l('bill')[0].toUpperCase()}${l('bill').substring(1)} ${rupees(b.partTotal > 0 ? b.partTotal : b.amount)} · ${l('paidCol')} ${rupees(s.billPaidSoFar(b))}',
            rupees(left.roundToDouble()),
            l('leftCol'),
            AppColors.warn,
            () => payBillFlow(context, b)));
      }
      for (final c in s.unpaidCards) {
        if (rows.isNotEmpty) rows.add(Divider(height: 1, color: AppColors.divider));
        rows.add(simple('💳', c.cardTitle, dueWords(s, s.cardNow(c).due, payBy: true),
            rupees(s.cardNow(c).left.roundToDouble()), l('leftCol'), AppColors.warn, () => payCardFlow(context, c)));
      }
      for (final v in s.vendors.where((v) => vendorNeedsRate(v) && v.worksOn(s.now()))) {
        if (rows.isNotEmpty) rows.add(Divider(height: 1, color: AppColors.divider));
        rows.add(simple(workPicture(v.presetKey, v.kind), v.fullName(s.lang), l('setupSalarySub'), '—',
            l('noPriceYet'), AppColors.muted,
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: v)))));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final sum = s.helpersMonth(month);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l('monthTable'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                TextButton.icon(
                  key: const Key('shareMonth'),
                  onPressed: () => showShareMonth(context, month),
                  icon: const Icon(Icons.ios_share, size: 18),
                  label: Text(l('shareMonth')),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (sum.expected > 0) _HelpersSummary(sum: sum),
            ...rows,
          ],
        ),
      ),
    );
  }
}

class _StackBar extends StatelessWidget {
  const _StackBar({
    required this.label,
    required this.parts,
    required this.total,
    required this.max,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final List<_Part> parts;
  final double total;
  final double max;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final short = label.characters.take(3).toString();
    final h = max <= 0 ? 0.0 : (120 * total / max).clamp(2, 120).toDouble();
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                  total <= 0
                      ? ''
                      : total >= 100000
                          ? '₹${(total / 100000).toStringAsFixed(1)}L'
                          : rupees(total.roundToDouble()),
                  style: TextStyle(
                      fontFamily: amountFont,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      color: selected ? AppColors.ink : AppColors.muted)),
            ),
            const SizedBox(height: 4),
            Container(
              height: h,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: selected ? Border.all(color: AppColors.ink, width: 2) : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Column(
                  children: [
                    for (final p in parts.reversed)
                      Expanded(
                        flex: (p.amount / total * 1000).round().clamp(1, 1000),
                        child: Container(color: p.color),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(short,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      color: selected ? AppColors.ink : AppColors.muted)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Slices under 3% merge into one grey "Other" arc so the ring stays readable;
/// the list below the ring still shows every part.
List<_Part> _ringParts(List<_Part> parts, double total, String otherLabel) {
  if (total <= 0) return parts;
  final big = <_Part>[];
  var small = 0.0;
  var smallCount = 0;
  for (final p in parts) {
    if (p.amount / total < 0.03) {
      small += p.amount;
      smallCount++;
    } else {
      big.add(p);
    }
  }
  if (smallCount < 2) return parts;
  return [...big, _Part('other', otherLabel, '', AppColors.muted, small)];
}

/// A ring chart: one arc per part, with small gaps.
class _RingPainter extends CustomPainter {
  _RingPainter(this.parts, this.total);
  final List<_Part> parts;
  final double total;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 26.0;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final gap = parts.length > 1 ? 0.03 : 0.0;
    // Give each arc at least a visible sliver, then scale so they sum to 360°.
    final raw = [for (final p in parts) math.max(2 * math.pi * p.amount / total, gap + 0.01)];
    final scale = 2 * math.pi / raw.fold(0.0, (a, b) => a + b);
    var start = -math.pi / 2;
    for (var i = 0; i < parts.length; i++) {
      final p = parts[i];
      final sweep = raw[i] * scale;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = p.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.parts != parts || old.total != total;
}

/// The first day the household used the app (earliest helper start or
/// expense), so older months can say so instead of "No data yet".
DateTime? _firstUse(AppState s) {
  final dates = [
    for (final v in s.vendors) DateTime.tryParse(v.startDate),
    for (final e in s.expenses) DateTime.tryParse(e.date),
    for (final g in s.groceries) DateTime.tryParse(g.spendDate),
  ].whereType<DateTime>().toList()
    ..sort();
  return dates.isEmpty ? null : dates.first;
}

/// Tap a part of the month: the helper, the groceries, or the bills page.
void _openPart(BuildContext context, AppState s, _Part p) {
  if (p.vendor != null) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: p.vendor!.id!)));
  } else if (p.key == 'g' || p.key == 'veg') {
    openGroceries(context, s);
  } else {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentsScreen(initialPart: 1)));
  }
}

/// Top of the month table: what all helpers come to this month, how much of
/// it is earned up to today, and what is owed now (not the whole month).
class _HelpersSummary extends StatelessWidget {
  const _HelpersSummary({required this.sum});
  final ({double expected, double earned, double paid, double owed, bool estimate, bool running})
      sum;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    String r(double x) => rupees(x.roundToDouble());
    final muted = TextStyle(fontSize: 13, color: AppColors.muted);
    final money = [
      l('paidX').replaceAll('{x}', r(sum.paid)),
      l('owedNowX').replaceAll('{x}', r(sum.owed)),
    ].join(' · ');
    return Container(
      key: const Key('helpersSummary'),
      margin: const EdgeInsets.only(top: 6, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l(sum.running ? 'helpersThisMonth' : 'helpersMonthTotal'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        if (sum.running) ...[
          Text(l(sum.estimate ? 'expectedAboutMonth' : 'expectedMonth').replaceAll('{x}', r(sum.expected)),
              style: TextStyle(
                  fontFamily: amountFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink)),
          Text(l('earnedSoFarX').replaceAll('{x}', r(sum.earned)), style: muted),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: sum.expected <= 0 ? 0 : (sum.earned / sum.expected).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppColors.divider,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 6),
        ] else
          Text(r(sum.earned),
              style: TextStyle(
                  fontFamily: amountFont, fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink)),
        Text(money, style: muted),
        if (sum.running && sum.owed < sum.expected - 0.5)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l('expectedNote'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
      ]),
    );
  }
}
