// "What if…?": add changes, see the month and year difference. Nothing is
// saved: the screen only does arithmetic on today's numbers.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../billing.dart' show roundRupees;
import '../expenses.dart' show RecurringBill, cardRepay, expenseCat, expenseSpend;
import '../grocery.dart' show grocerySpend;
import '../models.dart';
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import '../whatif.dart';
import 'whatif_more.dart';
import 'rate_change_screen.dart';
import 'widgets.dart';

class WhatIfScreen extends StatefulWidget {
  const WhatIfScreen({super.key});

  @override
  State<WhatIfScreen> createState() => _WhatIfScreenState();
}

class _WhatIfScreenState extends State<WhatIfScreen> {
  final _changes = <WiChange>[];

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final t = s.now();
    s.ensureMonths([for (var i = 1; i <= 3; i++) DateTime(t.year, t.month - i)]);
  }

  /// The last full calendar month; when it has nothing yet (a new
  /// household), today's usual costs.
  (WiMonth, String?) _base(AppState s) {
    final t = s.now();
    final last = DateTime(t.year, t.month - 1);
    var helpers = 0.0;
    for (final v in s.vendors) {
      helpers += s.helperSpend(v,last);
    }
    final m = WiMonth(
        helpers: helpers,
        groceries: grocerySpend(s.groceries, last),
        expenses: expenseSpend(s.expenses, last));
    if (m.total > 0) return (m, monthNames[s.lang]![last.month - 1]);
    // New household: today's usual month, bills and EMIs included.
    final bills = s
        .forecastParts(DateTime(t.year, t.month + 1))
        .where((p) => p.$1 != '👥')
        .fold(0.0, (a, p) => a + p.$3);
    return (
      WiMonth(
          helpers: s.activeVendors.fold(0.0, (a, v) => a + usualMonthly(v, t)), expenses: bills),
      null
    );
  }

  /// The month line by line: each helper's usual pay, each bill and EMI,
  /// groceries (the average of the last 3 months that had any) and other
  /// spending last month (not bills or card payments).
  List<WiLine> _baseLines(AppState s) {
    final t = s.now();
    String l(String k) => tr(s.lang, k);
    final last = DateTime(t.year, t.month - 1);
    final key = ymd(last).substring(0, 7);
    var grocery = [
      for (var i = 1; i <= 3; i++) grocerySpend(s.groceries, DateTime(t.year, t.month - i))
    ].where((x) => x > 0).toList();
    // New to the app: this month's lists so far.
    if (grocery.isEmpty) {
      grocery = [grocerySpend(s.groceries, DateTime(t.year, t.month))].where((x) => x > 0).toList();
    }
    final groceries =
        grocery.isEmpty ? 0.0 : roundRupees(grocery.reduce((a, b) => a + b) / grocery.length);
    final other = roundRupees(s.expenses
        .where((e) => e.billId == null && e.category != cardRepay && e.date.startsWith(key))
        .fold(0.0, (a, e) => a + e.amount));
    return [
      for (final v in s.activeVendors)
        if (roundRupees(usualMonthly(v, t)) case final m when m > 0)
          WiLine('v:${v.id}', workPicture(v.presetKey, v.kind), v.fullName(s.lang), m, m),
      for (final b in s.bills)
        if (!b.isCard && !s.loanDone(b) && b.amount > 0)
          if (roundRupees(b.everyDays > 0 ? b.amount * 30 / b.everyDays : b.amount) case final m)
            WiLine('b:${b.id}', b.isCardEmi ? '💳' : expenseCat(b.category).emoji,
                b.fullTitle(s.lang), m, m),
      WiLine('groceries', '🛒', l('wiGroceries'), groceries, groceries),
      WiLine('other', '🧾', l('wiOtherSpend'), other, other),
    ];
  }

  /// The bill as text, to share.
  String _billText(AppState s, WiBill b) {
    String l(String k) => tr(s.lang, k);
    String sign(double d) => d > 0 ? '+${rupees(d)}' : '−${rupees(d.abs())}';
    return [
      l('wiBillTitle'),
      for (final x in b.lines)
        if (x.now > 0 || x.after > 0)
          '${x.emoji} ${x.label}: ${x.diff == 0 ? rupees(x.now) : '${rupees(x.now)} → ${rupees(x.after)} (${sign(x.diff)})'}',
      '${l('wiTotal')}: ${rupees(b.now)} → ${rupees(b.after)}',
      l('wiYear').replaceAll('{x}', b.perYear == 0 ? rupees(0) : sign(b.perYear)),
    ].join('\n');
  }

  String _describe(AppState s, WiChange c) {
    String l(String k) => tr(s.lang, k);
    final v = s.vendors.where((x) => x.id == c.vendorId).firstOrNull;
    final t = s.now();
    if (c.vendorId != null && v == null) return l('noData');
    return switch (c.kind) {
      WiKind.salary =>
        '${workPicture(v!.presetKey, v.kind)} ${v.fullName(s.lang)}: ${rupees(priceOn(v, t))} → ${rupees(c.value)}',
      WiKind.qty =>
        '${workPicture(v!.presetKey, v.kind)} ${v.fullName(s.lang)}: ${qtyLabel(v.defaultQty)} → ${qtyLabel(c.value)} ${v.unitText(s.lang)}',
      WiKind.hire => '👤 ${c.label.isEmpty ? l('wiHire') : c.label}: ${rupees(c.value)}',
      WiKind.monthly => '🔁 ${c.label.isEmpty ? l('wiMonthly') : c.label}: ${rupees(c.value)}',
      WiKind.purchase => '🛍️ ${c.label.isEmpty ? l('wiPurchase') : c.label}: ${rupees(c.value)}',
      WiKind.grocery => c.value < 0
          ? '🛒 ${l('wiPctUp').replaceAll('{p}', qtyText(-c.value))}'
          : '🛒 ${l('wiPct').replaceAll('{p}', qtyText(c.value))}',
      WiKind.loan => '🏦 ${c.label}: ${rupees(c.value)}',
      WiKind.bill => c.value == 0
          ? '⚡ ${c.label}: ${l('wiBillStop')}'
          : '⚡ ${c.label}: ${rupees(c.was)} → ${rupees(c.value)}',
      WiKind.letGo => '👋 ${v!.fullName(s.lang)}: ${l('wiLetGoShort')}',
    };
  }

  Future<void> _add(AppState s, WiKind kind) async {
    final c = await showModalBottomSheet<WiChange>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ChangeSheet(kind: kind),
    );
    if (c != null) {
      setState(() => _changes.add(c));
      _showResult();
    }
  }

  /// The result is below the tiles: bring it into view.
  void _showResult() {
    {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _resultKey.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 400), alignment: 0.1);
        }
      });
    }
  }

  final _resultKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final (_, monthName) = _base(s);
    final r = whatIfBill(_baseLines(s), _changes, s.vendors, s.now());
    final budget = s.monthlyBudget;

    Widget tile(WiKind k, String emoji, String key) => _Tile(emoji, l(key), () => _add(s, k));
    Widget go(String emoji, String key, Widget page) => _Tile(emoji, l(key),
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)));
    final ratio = 2.6 / MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    Widget grid(List<Widget> tiles) => GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: ratio, // taller with large text
          children: tiles,
        );
    Widget lineRow(String label, double a, double b, {bool bold = false}) {
      final d = roundRupees(b - a);
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(fontSize: 15, fontWeight: bold ? FontWeight.w800 : null))),
            Text(d == 0 ? rupees(a) : '${rupees(a)} → ${rupees(b)}',
                style: TextStyle(fontFamily: amountFont, fontSize: 13.5, color: AppColors.muted)),
            SizedBox(
              width: 104,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(d == 0 ? '' : '${d > 0 ? '▲' : '▼'} ${rupees(d.abs())}',
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                      fontFamily: amountFont,
                      fontWeight: FontWeight.w800,
                      color: d > 0
                          ? AppColors.warn
                          : d < 0
                              ? AppColors.success
                              : AppColors.ink))),
            ),
          ],
        ),
      );
    }

    final left = budget - r.after;
    return Scaffold(
      appBar: AppBar(title: Text(l('whatIf'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Text(l('whatIfSub'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
          const SizedBox(height: 14),
          // Loans and cards: each its own page, with the real numbers.
          SectionLabel(l('wiGroupLoans')),
          grid([
            _Tile('🏦', l('wiLoan'), () async {
              final c = await Navigator.push<WiChange>(
                  context, MaterialPageRoute(builder: (_) => const LoanCalcScreen()));
              if (c != null && mounted) {
                setState(() => _changes.add(c));
                _showResult();
              }
            }),
            go('⏩', 'wiPrepay', const PrepayScreen()),
            go('💳', 'wiCardMin', const CardMinScreen()),
          ]),
          const SizedBox(height: 14),
          // Changes to the month: added below and summed up.
          SectionLabel(l('wiGroupMonth')),
          grid([
            tile(WiKind.salary, '🧹', 'wiSalary'),
            tile(WiKind.qty, '🥛', 'wiQty'),
            tile(WiKind.hire, '👩‍🍳', 'wiHire'),
            tile(WiKind.letGo, '👋', 'wiLetGo'),
            tile(WiKind.bill, '⚡', 'wiBillEmi'),
            tile(WiKind.monthly, '🔁', 'wiMonthly'),
            tile(WiKind.purchase, '📺', 'wiPurchase'),
            tile(WiKind.grocery, '🛒', 'wiGroceryPrices'),
          ]),
          const SizedBox(height: 14),
          SectionLabel(l('wiGroupAhead')),
          grid([
            go('📈', 'wiYearTitle', const YearAheadScreen()),
            go('🎯', 'wiGoal', const GoalScreen()),
          ]),
          const SizedBox(height: 16),
          if (_changes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(l('wiEmpty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            )
          else ...[
            Container(
              key: _resultKey,
              padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                children: [
                  for (var i = 0; i < _changes.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.divider),
                    Row(
                      children: [
                        Expanded(
                          child: Text(_describe(s, _changes[i]),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                        IconButton(
                          tooltip: l('delete'),
                          icon: Icon(Icons.close, color: AppColors.muted),
                          onPressed: () => setState(() => _changes.removeAt(i)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (_changes.length == 1 && _changes.single.kind == WiKind.salary)
              OutlinedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => RateChangeScreen(vendorId: _changes.single.vendorId!, proposed: _changes.single.value))),
                child: Text(l('applyRateReal'))),
            const SizedBox(height: 14),
            HeroCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l('wiEveryMonth').toUpperCase(),
                      style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 12,
                          letterSpacing: 1.3,
                          fontWeight: FontWeight.w700)),
                  Text(
                      '${r.perMonth > 0 ? '+' : r.perMonth < 0 ? '−' : ''}${rupees(r.perMonth.abs())}',
                      style: const TextStyle(
                          fontFamily: amountFont,
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                  Text(
                      [
                        l('wiYear').replaceAll(
                            '{x}',
                            '${r.perYear < 0 ? '−' : r.perYear > 0 ? '+' : ''}${rupees(r.perYear.abs())}'),
                        if (r.oneTime > 0) l('wiOnce').replaceAll('{x}', rupees(r.oneTime)),
                      ].join(' · '),
                      style: const TextStyle(fontSize: 14, color: Color(0xFFFFF8EF))),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _BarRow(
                      label: l('wiMonthNow'),
                      amount: r.now,
                      max: [r.now, r.after, budget].reduce((a, b) => a > b ? a : b),
                      color: AppColors.line),
                  const SizedBox(height: 10),
                  _BarRow(
                      label: l('wiWithChanges'),
                      amount: r.after,
                      max: [r.now, r.after, budget].reduce((a, b) => a > b ? a : b),
                      color: AppColors.primary),
                  if (budget > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                              l(left >= 0 ? 'wiBudgetLeft' : 'wiBudgetOver')
                                  .replaceAll('{b}', rupees(budget)),
                              style: const TextStyle(fontSize: 15)),
                        ),
                        Text(rupees(left.abs()),
                            style: TextStyle(
                                fontFamily: amountFont,
                                fontWeight: FontWeight.w800,
                                color: left >= 0 ? AppColors.success : AppColors.warn)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              key: const Key('wiBill'),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: SectionLabel(l('wiBillTitle'))),
                    IconButton(
                      tooltip: l('share'),
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () =>
                          SharePlus.instance.share(ShareParams(text: _billText(s, r))),
                    ),
                  ]),
                  for (final x in r.lines)
                    if (x.now > 0 || x.after > 0)
                      lineRow(
                          '${x.emoji.isEmpty ? '' : '${x.emoji} '}${x.label}'
                          '${x.pct != 0 && x.now > 0 ? ' (${x.pct > 0 ? '+' : '−'}${qtyText(x.pct.abs())}%)' : ''}',
                          x.now,
                          x.after),
                  Divider(height: 20, color: AppColors.divider),
                  lineRow(l('wiTotal'), r.now, r.after, bold: true),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(l('wiBillBasis').replaceAll('{m}', monthName ?? '—'),
                style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ],
        ],
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow(
      {required this.label, required this.amount, required this.max, required this.color});
  final String label;
  final double amount;
  final double max;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                  child: Text(label, style: TextStyle(fontSize: 14.5, color: AppColors.muted))),
              Text(rupees(amount),
                  style: const TextStyle(fontFamily: amountFont, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 10,
            decoration:
                BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(6)),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: max <= 0 ? 0 : (amount / max).clamp(0.0, 1.0),
              child: Container(
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6))),
            ),
          ),
        ],
      );
}

/// The form for one change.
class _ChangeSheet extends StatefulWidget {
  const _ChangeSheet({required this.kind});
  final WiKind kind;

  @override
  State<_ChangeSheet> createState() => _ChangeSheetState();
}

class _ChangeSheetState extends State<_ChangeSheet> {
  final _amount = TextEditingController();
  final _label = TextEditingController();
  Vendor? _v;
  RecurringBill? _bill;
  bool _stop = false;
  double _qty = 0;
  bool _ownUp = true;
  double _pct = 10; // + prices up, − spend less
  final _ownPct = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _label.dispose();
    _ownPct.dispose();
    super.dispose();
  }

  void _pick(AppState s, Vendor v) => setState(() {
        _v = v;
        _amount.text = qtyText(priceOn(v, s.now()));
        _qty = v.defaultQty;
      });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final k = widget.kind;
    final helpers = s.activeVendors
        .where((v) => switch (k) {
              WiKind.salary => v.kind != VendorKind.dhobi && priceOn(v, s.now()) > 0,
              WiKind.qty => v.kind == VendorKind.delivery,
              WiKind.letGo => usualMonthly(v, s.now()) > 0,
              _ => false,
            })
        .toList();
    final needsHelper = k == WiKind.salary || k == WiKind.qty || k == WiKind.letGo;
    // Only one to choose: choose it.
    if (needsHelper && _v == null && helpers.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _v == null) _pick(s, helpers.single);
      });
    }
    final bills = [
      for (final b in s.bills)
        if (!b.isCard && !b.isCardEmi && !s.loanDone(b) && b.amount > 0) b,
    ];
    final v = _v;

    WiChange? result() {
      switch (k) {
        case WiKind.salary:
          final n = parseAmount(_amount.text);
          return v == null || n == null ? null : WiChange(k, n, vendorId: v.id);
        case WiKind.qty:
          return v == null ? null : WiChange(k, _qty, vendorId: v.id);
        case WiKind.grocery:
          final own = _ownPct.text.trim();
          final p = own.isEmpty ? _pct : parseAmount(own.replaceAll('%', ''));
          if (p == null || p == 0 || p > 500) return null;
          final signed = own.isEmpty ? p : (_ownUp ? p : -p);
          return signed < -100 ? null : WiChange(k, -signed); // value: % less
        case WiKind.letGo:
          return v == null ? null : WiChange(k, 0, vendorId: v.id);
        case WiKind.bill:
          final b = _bill;
          if (b == null) return null;
          final n = _stop ? 0.0 : parseAmount(_amount.text);
          return n == null
              ? null
              : WiChange(k, n, billId: b.id, was: b.amount, label: b.fullTitle(s.lang));
        case WiKind.hire || WiKind.monthly || WiKind.purchase || WiKind.loan:
          final n = parseAmount(_amount.text);
          return n == null || n <= 0 ? null : WiChange(k, n, label: _label.text.trim());
      }
    }

    final title = switch (k) {
      WiKind.salary => 'wiSalary',
      WiKind.qty => 'wiQty',
      WiKind.hire => 'wiHire',
      WiKind.monthly => 'wiMonthly',
      WiKind.purchase => 'wiPurchase',
      WiKind.grocery => 'wiGroceryPrices',
      WiKind.bill => 'wiBillEmi',
      WiKind.letGo => 'wiLetGo',
      WiKind.loan => 'wiLoan',
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l(title), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (needsHelper) ...[
              if (helpers.isEmpty)
                Text(l('wiNoHelpers'), style: TextStyle(color: AppColors.muted))
              else ...[
                SectionLabel(l('wiWho')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in helpers)
                      ChoiceChip(
                        label: Text('${workPicture(h.presetKey, h.kind)} ${h.fullName(s.lang)}',
                            style: const TextStyle(fontSize: 15)),
                        selected: v?.id == h.id,
                        showCheckmark: false,
                        onSelected: (_) => _pick(s, h),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
            ],
            if (k == WiKind.salary && v != null) ...[
              Text('${l('wiNow')}: ${rupees(priceOn(v, s.now()))}',
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
              const SizedBox(height: 8),
              AmountBox(
                question: v.kind == VendorKind.delivery
                    ? l('wiNewRate').replaceAll('{u}', v.unitText(s.lang))
                    : l('wiNewSalary'),
                controller: _amount,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final (txt, f) in [
                    ('+₹200', (double x) => x + 200),
                    ('+₹500', (double x) => x + 500),
                    ('+10%', (double x) => (x * 1.1).roundToDouble()),
                  ])
                    ActionChip(
                      label: Text(txt),
                      onPressed: () =>
                          setState(() => _amount.text = qtyText(f(priceOn(v, s.now())))),
                    ),
                ],
              ),
            ],
            if (k == WiKind.qty && v != null) ...[
              Text(l('wiNewQty'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton.outlined(
                    iconSize: 28,
                    tooltip: l('less'),
                    onPressed: _qty - v.qtyStep <= 0
                        ? null
                        : () => setState(() => _qty = roundRupees(_qty - v.qtyStep)),
                    icon: const Icon(Icons.remove),
                  ),
                  Expanded(
                    child: Text('${qtyLabel(_qty)} ${v.unitText(s.lang)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  ),
                  IconButton.outlined(
                    iconSize: 28,
                    tooltip: l('more'),
                    onPressed: () => setState(() => _qty = roundRupees(_qty + v.qtyStep)),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ],
            if (k == WiKind.hire || k == WiKind.monthly || k == WiKind.purchase) ...[
              TextField(
                controller: _label,
                maxLength: 30,
                decoration: InputDecoration(labelText: l('wiWhatFor')),
              ),
              const SizedBox(height: 8),
              AmountBox(
                question: l(k == WiKind.purchase ? 'wiPrice' : 'wiHowMuchMonth'),
                controller: _amount,
              ),
            ],
            if (k == WiKind.letGo && v != null)
              Text(
                  l('wiLetGoNote')
                      .replaceAll('{x}', rupees(roundRupees(usualMonthly(v, s.now())))),
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            if (k == WiKind.bill) ...[
              if (bills.isEmpty)
                Text(l('wiNoBills'), style: TextStyle(color: AppColors.muted))
              else ...[
                SectionLabel(l('expWhichBill')),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final b in bills)
                    ChoiceChip(
                      label: Text('${expenseCat(b.category).emoji} ${b.fullTitle(s.lang)}',
                          style: const TextStyle(fontSize: 15)),
                      selected: _bill?.id == b.id,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _bill = b;
                        _stop = false;
                        _amount.text = qtyText(b.amount);
                      }),
                    ),
                ]),
                if (_bill != null) ...[
                  const SizedBox(height: 12),
                  Text('${l('wiNow')}: ${rupees(_bill!.amount)}',
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                  const SizedBox(height: 8),
                  if (!_stop) AmountBox(question: l('wiBillNew'), controller: _amount),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final p in [10, 20])
                      ActionChip(
                        label: Text('+$p%'),
                        onPressed: () => setState(() {
                          _stop = false;
                          _amount.text = qtyText((_bill!.amount * (100 + p) / 100).roundToDouble());
                        }),
                      ),
                    ChoiceChip(
                      label: Text(l('wiBillStop')),
                      selected: _stop,
                      showCheckmark: false,
                      onSelected: (on) => setState(() => _stop = on),
                    ),
                  ]),
                ],
              ],
            ],
            if (k == WiKind.grocery) ...[
              Text(l('wiGroceryNow'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in [-20.0, -10.0, 10.0, 20.0, 30.0])
                    ChoiceChip(
                      label: Text(
                          l(p > 0 ? 'wiPctUp' : 'wiPct').replaceAll('{p}', qtyText(p.abs())),
                          style: const TextStyle(fontSize: 15)),
                      selected: _ownPct.text.trim().isEmpty && _pct == p,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _pct = p;
                        _ownPct.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    key: const Key('wiOwnPct'),
                    controller: _ownPct,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: l('wiOwnPct'), suffixText: '%'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: true, label: Text(l('wiUp'))),
                    ButtonSegment(value: false, label: Text(l('wiDown'))),
                  ],
                  selected: {_ownUp},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setState(() => _ownUp = v.first),
                ),
              ]),
            ],
            const SizedBox(height: 18),
            ListenableBuilder(
              listenable: _amount, // and setState for the chips
              builder: (context, _) {
                final c = result();
                return FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: c == null ? null : () => Navigator.pop(context, result() ?? c),
                  child: Text(l('add'), style: const TextStyle(fontSize: 18)),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A choice on the What-if page.
class _Tile extends StatelessWidget {
  const _Tile(this.emoji, this.text, this.onTap);
  final String emoji;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.line, width: 1.5)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Text(emoji, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
      );
}
