// What if…? for loans, cards and the year ahead: take a loan, pay extra on
// one, pay only a card's minimum, the next 12 months, and a saving goal.
// Everything is worked out from the household's own numbers; nothing is
// saved unless "Make it real" is tapped.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart' show roundRupees;
import '../expenses.dart';
import '../grocery.dart' show grocerySpend;
import '../models.dart' show ymd;
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import '../vault.dart' show Todo;
import '../whatif.dart';
import 'cards_screen.dart' show AddLoanScreen, loanTitle;
import 'widgets.dart';

String _f(String s, Map<String, String> v) {
  var out = s;
  v.forEach((k, x) => out = out.replaceAll('{$k}', x));
  return out;
}

/// "2 yrs 4 mths", "7 months".
String spanText(String lang, int months) {
  String l(String k) => tr(lang, k);
  if (months < 0) return l('wiNever');
  final y = months ~/ 12, m = months % 12;
  return [
    if (y > 0) _f(l('wiYears'), {'n': '$y'}),
    if (m > 0 || y == 0) _f(l('wiMonths'), {'n': '$m'}),
  ].join(' ');
}

String _monthYear(String lang, DateTime d) => '${monthNames[lang]![d.month - 1]} ${d.year}';

/// Last full month's spending, or (new household) the next month's usual.
double _monthNow(AppState s) {
  final t = s.now();
  final last = s.totalSpend(DateTime(t.year, t.month - 1));
  if (last > 0) return last;
  final f = s.forecast(count: 1);
  return f.isEmpty ? 0 : f.first.usual;
}

Widget _hero(String cap, String big, String sub, {Color? color}) => HeroCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(cap.toUpperCase(),
            style: TextStyle(
                color: AppColors.gold, fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
        Text(big,
            style: TextStyle(
                color: color ?? Colors.white,
                fontFamily: amountFont,
                fontSize: 30,
                fontWeight: FontWeight.w800)),
        if (sub.isNotEmpty)
          Text(sub, style: const TextStyle(color: Color(0xFFFFF8EF), fontSize: 14)),
      ]),
    );

Widget _two(String la, String a, String lb, String b, {Color? bColor}) => Row(children: [
      for (final (lab, val, c) in [(la, a, null), (lb, b, bColor)])
        Expanded(
          child: Container(
            margin: EdgeInsets.only(right: lab == la ? 6 : 0, left: lab == la ? 0 : 6),
            padding: const EdgeInsets.all(12),
            decoration: AppDecor.card(radius: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(lab, style: TextStyle(fontSize: 13, color: AppColors.muted)),
              Text(val,
                  style: TextStyle(
                      fontFamily: amountFont, fontSize: 18, fontWeight: FontWeight.w800, color: c)),
            ]),
          ),
        ),
    ]);

Widget _note(String text) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.ink)),
    );

/// A % field with − / + (interest rates).
class _Rate extends StatelessWidget {
  const _Rate({required this.label, required this.value, required this.onChanged, this.step = 0.5});
  final String label;
  final double value;
  final double step;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: AppDecor.card(radius: 16),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          IconButton(
              onPressed: value - step < 0 ? null : () => onChanged(value - step),
              icon: const Icon(Icons.remove)),
          Text('${qtyText(value)}%',
              style: const TextStyle(fontFamily: amountFont, fontSize: 18, fontWeight: FontWeight.w800)),
          IconButton(onPressed: () => onChanged(value + step), icon: const Icon(Icons.add)),
        ]),
      );
}

// ─────────────────────────────── Take a loan ───────────────────────────────

class LoanCalcScreen extends StatefulWidget {
  const LoanCalcScreen({super.key});

  @override
  State<LoanCalcScreen> createState() => _LoanCalcScreenState();
}

class _LoanCalcScreenState extends State<LoanCalcScreen> {
  final _amount = TextEditingController(text: '500000');
  double _rate = 10.5;
  int _years = 5;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_recalculate);
  }

  void _recalculate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final p = parseAmount(_amount.text) ?? 0;
    final n = _years * 12;
    final emi = emiFor(p, _rate, n);
    final total = roundRupees(emi * n);
    final interest = roundRupees(total - p);
    final running = [...s.loans, ...s.cardEmis].where((b) => !s.loanDone(b));
    final existingEmis = running.fold(0.0, (a, b) => a + b.amount);
    final history = _monthNow(s);
    final now = history < existingEmis ? existingEmis : history;
    final allEmis = existingEmis + emi;
    final longer = _years + 2;
    final emiLong = emiFor(p, _rate, longer * 12);
    final intLong = roundRupees(emiLong * longer * 12 - p);
    return Scaffold(
      appBar: AppBar(title: Text(l('wiLoan'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Try it in the month bill on What if (nothing saved).
            OutlinedButton(
              key: const Key('wiLoanToMonth'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: emi <= 0
                  ? null
                  : () => Navigator.pop(
                      context,
                      WiChange(WiKind.loan, emi,
                          label: _f(l('wiNewLoanLine'), {'x': rupees(p), 'y': '$_years'}))),
              child: Text(l('wiLoanToMonth'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white),
              onPressed: emi <= 0
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => AddLoanScreen(startEmi: emi, startMonths: n))),
              child: Text('✓ ${l('wiMakeLoan')}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          AmountBox(question: l('wiLoanAmount'), controller: _amount),
          const SizedBox(height: 10),
          _Rate(label: l('wiRate'), value: _rate, onChanged: (v) => setState(() => _rate = v)),
          const SizedBox(height: 10),
          SectionLabel(l('wiYearsQ')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final y in [1, 2, 3, 5, 7, 10, 15, 20])
              ChoiceChip(
                label: Text('$y', style: const TextStyle(fontSize: 16)),
                selected: _years == y,
                showCheckmark: false,
                selectedColor: AppColors.primarySoft,
                onSelected: (_) => setState(() => _years = y),
              ),
          ]),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: _amount,
            builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _hero(l('wiEmiEvery'), rupees(emi),
                  _f(l('wiEmiSub'), {'n': '$n', 'x': rupees(total)})),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: AppDecor.card(radius: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(l('wiInterestPay'), style: const TextStyle(fontSize: 15))),
                    Text(rupees(interest),
                        style: TextStyle(
                            fontFamily: amountFont, fontWeight: FontWeight.w800, color: AppColors.warn)),
                  ]),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                        value: total <= 0 ? 0 : interest / total,
                        minHeight: 8,
                        color: AppColors.warn,
                        backgroundColor: AppColors.primarySoft),
                  ),
                  const SizedBox(height: 4),
                  Text(_f(l('wiInterestPct'), {'p': p <= 0 ? '0' : '${(interest / p * 100).round()}'}),
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ]),
              ),
              const SizedBox(height: 10),
              _two(l('wiMonthNow'), rupees(now), l('wiWithEmi'), rupees(roundRupees(now + emi))),
              const SizedBox(height: 10),
              _note(_f(l('wiLoanNote'), {
                'all': rupees(roundRupees(allEmis)),
                'y': '$longer',
                'e': rupees(emiLong),
                'i': rupees(intLong),
              })),
            ]),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Pay extra on a loan ───────────────────────────────

class PrepayScreen extends StatefulWidget {
  const PrepayScreen({super.key});

  @override
  State<PrepayScreen> createState() => _PrepayScreenState();
}

class _PrepayScreenState extends State<PrepayScreen> {
  RecurringBill? _loan;
  double _rate = 10;
  bool _once = false;
  final _extra = TextEditingController(text: '2000');

  @override
  void initState() {
    super.initState();
    _extra.addListener(_recalculate);
  }

  void _recalculate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _extra.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.read<AppState>();
    final loans = s.loans.where((b) => !s.loanDone(b) && b.emiTotal > 0);
    if (_loan == null && loans.isNotEmpty) {
      _loan = loans.first;
      _rate = loanRateGuess[_loan!.loanKind] ?? 10;
    }
  }

  void _pick(RecurringBill b) => setState(() {
        _loan = b;
        _rate = loanRateGuess[b.loanKind] ?? 10;
      });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final loans = s.loans.where((b) => !s.loanDone(b) && b.emiTotal > 0).toList();
    final b = _loan;
    final extra = parseAmount(_extra.text) ?? 0;
    Widget body;
    if (b == null) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _note(l('wiNoLoans')),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AddLoanScreen())),
          child: Text(l('addLoan')),
        ),
      ]);
    } else {
      final left = b.emiTotal - s.emisPaid(b);
      final balance = loanBalance(b.amount, _rate, left);
      final oldInterest = roundRupees(b.amount * left - balance);
      final r = _once
          ? payOff(roundRupees(balance - extra), _rate, payment: b.amount)
          : payOff(balance, _rate, payment: b.amount + extra);
      final next = b.nextDue(s.now());
      DateTime endAfter(int months) => DateTime(next.year, next.month + months - 1);
      final saved = roundRupees(oldInterest - r.interest);
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in loans)
            ChoiceChip(
              label: Text(loanTitle(s, x), style: const TextStyle(fontSize: 15)),
              selected: x.id == b.id,
              showCheckmark: false,
              selectedColor: AppColors.primarySoft,
              onSelected: (_) => _pick(x),
            ),
        ]),
        const SizedBox(height: 8),
        Text(
            _f(l('wiLoanNowLine'), {
              'e': rupees(b.amount),
              'a': '${s.emisPaid(b)}',
              'b': '${b.emiTotal}',
              'd': _monthYear(s.lang, endAfter(left)),
            }),
            style: TextStyle(fontSize: 14, color: AppColors.muted)),
        const SizedBox(height: 10),
        _Rate(label: l('wiRate'), value: _rate, onChanged: (v) => setState(() => _rate = v)),
        const SizedBox(height: 10),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(l('wiExtraMonthly'))),
            ButtonSegment(value: true, label: Text(l('wiExtraOnce'))),
          ],
          selected: {_once},
          onSelectionChanged: (v) => setState(() => _once = v.first),
        ),
        const SizedBox(height: 10),
        AmountBox(question: l(_once ? 'wiExtraOnceQ' : 'wiExtraMonthlyQ'), controller: _extra),
        const SizedBox(height: 12),
        _hero(
            l('wiLoanEnds'),
            r.months < 0 ? l('wiNever') : r.months == 0 ? l('today') : _monthYear(s.lang, endAfter(r.months)),
            r.months < 0
                ? ''
                : _f(l('wiInsteadOf'), {
                    'd': _monthYear(s.lang, endAfter(left)),
                    'n': '${left - r.months}',
                    'x': rupees(saved < 0 ? 0 : saved),
                  })),
        const SizedBox(height: 10),
        _note(l('wiPrepayNote')),
      ]);
    }
    return Scaffold(
      appBar: AppBar(title: Text(l('wiPrepay'))),
      bottomNavigationBar: b == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white),
                  onPressed: extra <= 0 ? null : () => _makeReal(s, b, extra),
                  child: Text(
                      '✓ ${_once ? l('wiMakeOnce') : _f(l('wiMakeExtra'), {'x': rupees(roundRupees(b.amount + extra))})}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [body]),
    );
  }

  /// Monthly extra: the EMI becomes bigger and ends sooner. Once: written as
  /// an expense, and the loan ends sooner.
  Future<void> _makeReal(AppState s, RecurringBill b, double extra) async {
    String l(String k) => tr(s.lang, k);
    final left = b.emiTotal - s.emisPaid(b);
    final balance = loanBalance(b.amount, _rate, left);
    final r = _once
        ? payOff(roundRupees(balance - extra), _rate, payment: b.amount)
        : payOff(balance, _rate, payment: b.amount + extra);
    if (_once && extra > balance) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          l('payoffLimit').replaceAll('{x}', rupees(balance)))));
      return;
    }
    if (r.months < 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(_f(l(_once ? 'wiMakeOnceQ' : 'wiMakeExtraQ'),
            {'x': rupees(_once ? extra : roundRupees(b.amount + extra)), 'n': '${r.months}'})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('save'))),
        ],
      ),
    );
    if (ok != true) return;
    final paid = s.emisPaid(b);
    final updated = RecurringBill.fromMap(b.toMap())
      ..emiTotal = paid + r.months
      ..loanClosed = r.months == 0;
    if (_once) {
      await s.recordPrepayment(updated, Expense(
          date: ymd(s.now()),
          category: 'emi',
          amount: extra,
          note: '${loanTitle(s, b)} · ${l('wiPrepayWord')}',
          method: 'upi'));
    } else {
      updated.amount = roundRupees(b.amount + extra);
      await s.saveBill(updated);
    }
    // Fewer EMIs left: the ones paid so far plus the new count.

    if (mounted) {
      showSaved(context, s.lang);
      Navigator.pop(context);
    }
  }
}

// ─────────────────────────────── Card: only the minimum ───────────────────────────────

class CardMinScreen extends StatefulWidget {
  const CardMinScreen({super.key});

  @override
  State<CardMinScreen> createState() => _CardMinScreenState();
}

class _CardMinScreenState extends State<CardMinScreen> {
  RecurringBill? _card;
  final _bal = TextEditingController();
  final _plan = TextEditingController();
  double _rate = 3.5; // a month

  @override
  void initState() {
    super.initState();
    _bal.addListener(_recalculate);
    _plan.addListener(_recalculate);
  }

  void _recalculate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _bal.dispose();
    _plan.dispose();
    super.dispose();
  }

  void _pick(AppState s, RecurringBill? c) => setState(() {
        _card = c;
        final left = c == null ? 0.0 : s.cardNow(c).left;
        _bal.text = left > 0 ? qtyText(left) : '';
        _plan.text = left > 0 ? qtyText(((left / 6) / 500).ceil() * 500) : '';
      });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final cards = [for (final c in s.cards) if (s.cardNow(c).state == CardState.due) c];
    if (_card == null && cards.isNotEmpty && _bal.text.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _card == null) _pick(s, cards.first);
      });
    }
    final c = _card;
    final bal = parseAmount(_bal.text) ?? 0;
    final plan = parseAmount(_plan.text) ?? 0;
    final minPct = c != null && c.stmtTotal > 0 && c.minDue > 0 ? c.minDue / c.stmtTotal * 100 : 5.0;
    final yearly = _rate * 12;
    final minOnly = payOff(bal, yearly, minPct: minPct, minFloor: 200);
    final planned = payOff(bal, yearly, payment: plan);
    return Scaffold(
      appBar: AppBar(title: Text(l('wiCardMin'))),
      bottomNavigationBar: plan <= 0 || bal <= 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white),
                  onPressed: () async {
                    final due = c == null ? s.now() : s.cardNow(c).due;
                    final existing = c == null ? null : s.todos.where((t) => t.cardId == c.id && !t.done).firstOrNull;
                    await s.saveTodo(Todo(id: existing?.id, cardId: c?.id,
                        title: _f(l('wiCardTodo'),
                            {'x': rupees(plan), 'name': c?.cardTitle ?? l('cardShort')}),
                        date: ymd(due),
                        minutes: 540,
                        repeat: 'month'));
                    if (context.mounted) {
                      showSaved(context, s.lang, text: l('wiCardTodoSaved'));
                      Navigator.pop(context);
                    }
                  },
                  child: Text(_f(l('wiCardRemind'), {'x': rupees(plan)}),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (cards.isNotEmpty) ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in cards)
                ChoiceChip(
                  label: Text(x.cardTitle, style: const TextStyle(fontSize: 15)),
                  selected: x.id == c?.id,
                  showCheckmark: false,
                  selectedColor: AppColors.primarySoft,
                  onSelected: (_) => _pick(s, x),
                ),
            ]),
            const SizedBox(height: 10),
          ],
          AmountBox(question: l('wiCardOwed'), controller: _bal),
          const SizedBox(height: 10),
          _Rate(
              label: l('wiCardRate'),
              value: _rate,
              step: 0.25,
              onChanged: (v) => setState(() => _rate = v)),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: Listenable.merge([_bal, _plan]),
            builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _two(
                l('wiOnlyMin'),
                bal <= 0 ? '—' : '${spanText(s.lang, minOnly.months)} · ${rupees(minOnly.interest)}',
                _f(l('wiPayEach'), {'x': plan > 0 ? rupees(plan) : '₹…'}),
                bal <= 0 || plan <= 0
                    ? '—'
                    : '${spanText(s.lang, planned.months)} · ${rupees(planned.interest)}',
                bColor: AppColors.success,
              ),
              const SizedBox(height: 10),
              AmountBox(question: l('wiPlanQ'), controller: _plan),
              const SizedBox(height: 10),
              _hero('${l('wiPayAllNow')} · ${rupees(bal)}', l('wiNoInterest'),
                  bal <= 0 ? '' : _f(l('wiSavesVsMin'), {'x': rupees(minOnly.interest)})),
              const SizedBox(height: 10),
              _note(_f(l('wiCardNote'), {'r': qtyText(_rate)})),
            ]),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Next 12 months ───────────────────────────────

class YearAheadScreen extends StatefulWidget {
  const YearAheadScreen({super.key});
  @override
  State<YearAheadScreen> createState() => _YearAheadState();
}

class _YearAheadState extends State<YearAheadScreen> {
  double _saved = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final f = s.forecast();
    final maxT = f.fold(0.0, (a, m) => m.total > a ? m.total : a);
    final usual = f.isEmpty ? 0.0 : f.map((m) => m.usual).reduce((a, b) => a + b) / f.length;
    final heavy = [for (final m in f) if (m.items.isNotEmpty) m];
    double cumulative = 0, monthly = 0;
    int deposits = 0;
    for (var i = 0; i < f.length; i++) {
      cumulative += f[i].extra;
      final needed = (cumulative - _saved) / (i + 1);
      if (needed > monthly) {
        monthly = needed;
        deposits = i + 1;
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(l('wiYearTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // One row a month (name, bar, amount): easy to read in any
          // language, and big enough for elders.
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            decoration: AppDecor.card(radius: 18),
            child: Column(children: [
              for (final m in f)
                InkWell(
                  // Tap a month: what it is made of.
                  onTap: () => _monthParts(context, s, m),
                  child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    SizedBox(
                      width: 92,
                      child: Text(monthNames[s.lang]![m.month.month - 1],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: m.items.isNotEmpty ? FontWeight.w800 : FontWeight.w500)),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: maxT <= 0 ? 0 : m.total / maxT,
                          minHeight: 12,
                          color: m.extra > 0
                              ? AppColors.warn
                              : m.items.isNotEmpty
                                  ? AppColors.gold
                                  : AppColors.primary,
                          backgroundColor: AppColors.primarySoft,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 84,
                      child: Text(rupees(m.total.roundToDouble()),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontFamily: amountFont, fontSize: 13.5, fontWeight: FontWeight.w700)),
                    ),
                    Icon(Icons.chevron_right, size: 16, color: AppColors.muted),
                  ]),
                ),
                ),
              const SizedBox(height: 4),
              Text(_f(l('wiUsualMonth'), {'x': rupees(usual.roundToDouble())}),
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ]),
          ),
          const SizedBox(height: 14),
          if (heavy.isNotEmpty) ...[
            SectionLabel(l('wiHeavy')),
            Container(
              decoration: AppDecor.card(radius: 18),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                for (final m in heavy)
                  for (final x in m.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        SizedBox(
                          width: 54,
                          child: Text(monthNames[s.lang]![m.month.month - 1],
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                        Text(x.emoji, style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 6),
                        Expanded(child: Text(x.unpriced ? '${x.text} · ${l('unknownCost')}' : x.text,
                            style: const TextStyle(fontSize: 14))),
                        if (x.amount > 0)
                          Text(rupees(x.amount),
                              style: const TextStyle(fontFamily: amountFont, fontWeight: FontWeight.w700)),
                      ]),
                    ),
              ]),
            ),
            const SizedBox(height: 12),
          ],
          if (heavy.any((m) => m.extra > 0))
            TextField(keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l('setAside'), prefixText: '₹ '),
              onChanged: (v) => setState(() => _saved = parseAmount(v) ?? 0)),
          _note([
            l('wiYearFrom'),
            if (deposits > 0)
              _f(l('savingDeposits'), {'x': rupees(monthly.ceilToDouble()), 'n': '$deposits',
                'm': monthNames[s.lang]![f[deposits - 1].month.month - 1]}),
            if (heavy.isEmpty) l('wiYearNoHistory'),
          ].join(' ')),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Save ₹… a month ───────────────────────────────

class GoalScreen extends StatefulWidget {
  const GoalScreen({super.key});

  @override
  State<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends State<GoalScreen> {
  final _goal = TextEditingController(text: '5000');

  @override
  void dispose() {
    _goal.dispose();
    super.dispose();
  }

  /// Last full month's spending that can bend (not rent, EMIs, fees or
  /// bills), with how much a fair cut would save.
  List<(String, String, double)> _ideas(AppState s) {
    String l(String k) => tr(s.lang, k);
    final t = s.now();
    final m = DateTime(t.year, t.month - 1);
    final key = ymd(m).substring(0, 7);
    final out = <(String, String, double)>[];
    final g = grocerySpend(s.groceries, m);
    if (g > 0) out.add(('🛒', _f(l('wiCutGroceries'), {'x': rupees(g)}), roundRupees(g * 0.1)));
    const fixed = {'rent', 'emi', 'school', 'society', 'card', 'electricity', 'water', 'gas'};
    final byCat = <String, double>{};
    for (final e in s.expenses) {
      if (e.billId != null || !e.date.startsWith(key) || fixed.contains(e.category)) continue;
      if (e.category == cardRepay) continue;
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    }
    for (final e in byCat.entries) {
      final c = expenseCat(e.key);
      // Eating out and gifts bend more than medicines or travel.
      final pct = const {'food': 0.3, 'gifts': 0.3, 'other': 0.2}[e.key] ?? 0.15;
      out.add((
        c.emoji,
        _f(l('wiCutCat'), {'c': c.name(s.lang), 'x': rupees(e.value), 'p': '${(pct * 100).round()}'}),
        roundRupees(e.value * pct)
      ));
    }
    out.sort((a, b) => b.$3.compareTo(a.$3));
    return [for (final x in out) if (x.$3 >= 50) x];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final ideas = _ideas(s);
    return Scaffold(
      appBar: AppBar(title: Text(l('wiGoal'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          AmountBox(question: l('wiGoalQ'), controller: _goal),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final x in [2000, 5000, 10000])
              ActionChip(label: Text(rupees(x.toDouble())), onPressed: () => _goal.text = '$x'),
          ]),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: _goal,
            builder: (_, __) {
              final goal = parseAmount(_goal.text) ?? 0;
              var sum = 0.0;
              final pick = <(String, String, double)>[];
              for (final x in ideas) {
                if (sum >= goal) break;
                pick.add(x);
                sum += x.$3;
              }
              if (ideas.isEmpty) return _note(l('wiGoalNoData'));
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  decoration: AppDecor.card(radius: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Column(children: [
                    for (final (e, t, a) in pick)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(children: [
                          Text(e, style: const TextStyle(fontSize: 20)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(t, style: const TextStyle(fontSize: 14.5))),
                          Text('−${rupees(a)}',
                              style: TextStyle(
                                  fontFamily: amountFont,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.success)),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 10),
                _hero(l('wiGoalSaves'), rupees(roundRupees(sum)),
                    sum >= goal
                        ? _f(l('wiGoalReached'), {'x': rupees(goal)})
                        : _f(l('wiGoalShort'), {'x': rupees(roundRupees(goal - sum))})),
                const SizedBox(height: 10),
                _note(l('wiGoalNote')),
              ]);
            },
          ),
        ],
      ),
    );
  }
}

/// One forecast month, line by line.
Future<void> _monthParts(BuildContext context, AppState s, FcMonth m) {
  String l(String k) => tr(s.lang, k);
  final parts = s.forecastParts(m.month);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
        Text('${monthNames[s.lang]![m.month.month - 1]} ${m.month.year} · ${rupees(m.total.roundToDouble())}',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final (e, name, x) in parts)
          ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Text(e, style: const TextStyle(fontSize: 20)),
              title: Text(name, style: const TextStyle(fontSize: 15)),
              trailing: Text(rupees(x.roundToDouble()),
                  style: const TextStyle(fontFamily: amountFont, fontWeight: FontWeight.w700))),
        for (final x in m.items)
          ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Text(x.emoji, style: const TextStyle(fontSize: 20)),
              title: Text(x.unpriced ? '${x.text} · ${l('unknownCost')}' : x.text,
                  style: const TextStyle(fontSize: 15)),
              trailing: x.amount > 0
                  ? Text(rupees(x.amount), style: const TextStyle(fontFamily: amountFont, fontWeight: FontWeight.w700))
                  : null),
      ]),
    ),
  );
}
