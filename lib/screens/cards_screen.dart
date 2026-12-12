// Credit cards (bill date, pay-by date, total and minimum), loans from banks
// and apps, and EMIs on cards. Only a card's last 4 digits are ever kept.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../models.dart' show ymd;
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import 'widgets.dart';

String _f(String s, Map<String, String> v) {
  var out = s;
  v.forEach((k, x) => out = out.replaceAll('{$k}', x));
  return out;
}

String _d(String lang, DateTime d) => shortDate(lang, d);

/// Banks to tap, with a colour each (so two cards look different at once).
const cardBanks = <String, Color>{
  'HDFC': Color(0xFF1F3B7A),
  'SBI Card': Color(0xFF1A6FB5),
  'ICICI': Color(0xFFB0452A),
  'Axis': Color(0xFF8E2453),
  'Kotak': Color(0xFFC62D2D),
  'Amex': Color(0xFF1C7C8C),
  'IDFC First': Color(0xFF7A1F2B),
  'AU': Color(0xFFD9822B),
};

/// [shade]: a second (third…) card of the same bank is lighter, so two
/// HDFC cards don't look the same.
Color bankColor(String bank, [int shade = 0]) => Color.lerp(
    cardBanks[bank] ?? const Color(0xFF6B4A2B), Colors.white, (shade % 3) * 0.3)!;

/// Which of the user's cards from this bank [b] is (0 = the first).
int cardShade(AppState s, RecurringBill b) {
  final same = s.cards.where((c) => c.bank == b.bank).toList();
  final i = same.indexWhere((c) => c.id == b.id);
  return i < 0 ? 0 : i;
}

/// A small card in the bank's colour.
class CardChip extends StatelessWidget {
  const CardChip(this.bank, {super.key, this.size = 40, this.shade = 0});
  final String bank;
  final double size;
  final int shade;

  @override
  Widget build(BuildContext context) {
    final c = bankColor(bank, shade);
    return Container(
      width: size,
      height: size * 0.68,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.black, 0.35)!]),
      ),
    );
  }
}

/// "Pay by tomorrow · min ₹920", "Bill comes on 12 Dec", "✓ Paid in full 25 Nov".
String cardLine(AppState s, RecurringBill b, CardNow c) {
  String l(String k) => tr(s.lang, k);
  switch (c.state) {
    case CardState.waiting:
      return b.stmtTotal > 0 && b.lastPaid.isNotEmpty &&
              !DateTime.parse(b.lastPaid).isBefore(c.stmt.subtract(const Duration(days: 40)))
          ? _f(l('cardPaidFull'), {'d': _d(s.lang, DateTime.parse(b.lastPaid))})
          : _f(l('cardWaiting'), {'d': _d(s.lang, c.stmt)});
    case CardState.noteAmount:
      return l('cardNoteRow');
    case CardState.due:
      final when = c.daysLeft < 0
          ? l('expLate').replaceAll('{n}', '${-c.daysLeft}')
          : c.daysLeft == 0
              ? l('expDueToday')
              : c.daysLeft == 1
                  ? l('expDueTomorrow')
                  : _f(l('cardPayByD'), {'d': _d(s.lang, c.due)});
      return [
        when,
        if (b.minDue > 0 && c.paid == 0) _f(l('cardMinX'), {'x': rupees(b.minDue)})
      ].join(' · ');
    case CardState.paid:
      return l('cardNothingDue');
  }
}

// ─────────────────────────────── Simple: a card due ───────────────────────────────

/// Simple version: a card whose bill is out or due soon, big and alone:
/// "HDFC కార్డు ••1234 · రేపటి లోపు కట్టాలి ₹18,450" with two big buttons.
class SimpleCardsDue extends StatelessWidget {
  const SimpleCardsDue({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final show = [
      for (final b in s.cards)
        if (s.cardNow(b) case final c
            when c.state == CardState.noteAmount || (c.state == CardState.due && c.daysLeft <= 3))
          (b, c),
    ];
    if (show.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final (b, c) in show)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c.daysLeft <= 1 ? AppColors.warn : AppColors.primary, width: 2),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              CardChip(b.bank, size: 44, shade: cardShade(s, b)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${b.bank} ${l('cardShort')} ${b.refText}',
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  Text(cardLine(s, b, c).split(' · ').first,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.daysLeft <= 1 ? AppColors.warn : AppColors.muted)),
                ]),
              ),
            ]),
            if (c.state == CardState.due) ...[
              const SizedBox(height: 8),
              Text(rupees(c.left),
                  style: const TextStyle(fontFamily: amountFont, fontSize: 32, fontWeight: FontWeight.w800)),
              if (b.minDue > 0 && c.paid == 0)
                Text(_f(l('cardNoInterest'), {'m': rupees(b.minDue)}),
                    style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(60),
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white),
                onPressed: () async {
                  final e = await s.payCard(b, c.left);
                  if (context.mounted) {
                    showSaved(context, s.lang,
                        text: _f(l('cardPaidSaved'), {'x': rupees(c.left), 'name': b.cardTitle}),
                        onUndo: () => s.undoPayBill(b, e));
                  }
                },
                child: Text(l('cardPaidAllBig'), style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => payCardFlow(context, b),
                child: Text(l('cardPaidSomeBig'), style: const TextStyle(fontSize: 17)),
              ),
            ] else ...[
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white),
                onPressed: () => noteStatementFlow(context, b),
                child: Text(l('cardNoteBig'), style: const TextStyle(fontSize: 17)),
              ),
            ],
          ]),
        ),
    ]);
  }
}

// ─────────────────────────────── Cards list ───────────────────────────────

class CardsScreen extends StatelessWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final rows = [for (final b in s.cards) (b, s.cardNow(b))]..sort((a, b) {
        int rank(CardNow c) => switch (c.state) {
              CardState.due || CardState.noteAmount => 0,
              CardState.waiting => 1,
              CardState.paid => 2,
            };
        final r = rank(a.$2).compareTo(rank(b.$2));
        return r != 0 ? r : a.$2.due.compareTo(b.$2.due);
      });
    final toPay = rows.fold(0.0, (a, r) => a + r.$2.left);
    final next = rows.where((r) => r.$2.state == CardState.due).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(l('cardsTitle'))),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addCard',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const AddCardScreen())),
        icon: const Icon(Icons.add),
        label:
            Text(l('addCard'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  Text('💳\n\n${l('cardsNone')}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: AppColors.muted)),
                ],
              ),
            )
          else ...[
            HeroCard(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l('cardsToPay').toUpperCase(),
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700)),
                Text(rupees(toPay),
                    style: const TextStyle(
                        color: Colors.white,
                        fontFamily: amountFont,
                        fontSize: 30,
                        fontWeight: FontWeight.w700)),
                if (next != null)
                  Text(
                      _f(l('cardsNext'), {
                        'name': next.$1.cardTitle,
                        'when': cardLine(s, next.$1, next.$2).split(' · ').first,
                      }),
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: AppDecor.card(radius: 18),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.divider),
                  _CardRow(rows[i].$1, rows[i].$2),
                ],
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _CardRow extends StatelessWidget {
  const _CardRow(this.b, this.c);
  final RecurringBill b;
  final CardNow c;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final late = c.state == CardState.due && c.daysLeft <= 1;
    Widget? action;
    if (c.state == CardState.noteAmount) {
      action = FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary, foregroundColor: Colors.white),
          onPressed: () => noteStatementFlow(context, b),
          child: Text(l('cardNoteBtn')));
    } else if (c.state == CardState.due) {
      action = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(rupees(c.left),
                style: const TextStyle(
                    fontFamily: amountFont, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            SizedBox(
              height: 36,
              child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success, foregroundColor: Colors.white),
                  onPressed: () => payCardFlow(context, b),
                  child: Text(l('recordPayment'))),
            ),
          ]);
    }
    return InkWell(
      onTap: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => AddCardScreen(edit: b))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          CardChip(b.bank, shade: cardShade(s, b)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.cardTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(cardLine(s, b, c),
                  style: TextStyle(
                      fontSize: 13,
                      color: late
                          ? AppColors.warn
                          : c.state == CardState.paid
                              ? AppColors.success
                              : AppColors.muted,
                      fontWeight: late ? FontWeight.w700 : FontWeight.w400)),
            ]),
          ),
          if (action != null) ...[const SizedBox(width: 8), action],
        ]),
      ),
    );
  }
}

// ─────────────────────────────── Add / change a card ───────────────────────────────

class AddCardScreen extends StatefulWidget {
  const AddCardScreen({super.key, this.edit});
  final RecurringBill? edit;

  @override
  State<AddCardScreen> createState() => _AddCardScreenState();
}

class _AddCardScreenState extends State<AddCardScreen> {
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late final _last4 = TextEditingController(text: widget.edit?.ref ?? '');
  String? _problem;
  late final _otherBank = TextEditingController(
      text: cardBanks.containsKey(widget.edit?.bank) ? '' : widget.edit?.bank ?? '');
  late String? _bank = widget.edit == null
      ? null
      : cardBanks.containsKey(widget.edit!.bank)
          ? widget.edit!.bank
          : '';
  late int _stmtDay = widget.edit?.stmtDay ?? 3;
  late int _dueDay = widget.edit?.dueDay ?? 21;
  late bool _counts = widget.edit?.counts ?? true;

  @override
  void dispose() {
    _name.dispose();
    _last4.dispose();
    _otherBank.dispose();
    super.dispose();
  }

  String get _bankName => _bank == '' ? _otherBank.text.trim() : _bank ?? '';

  Future<void> _save(AppState s) async {
    String? problem;
    final last4 = _last4.text.trim();
    if (_bankName.isEmpty) problem = 'cardBankMissing';
    if (!RegExp(r'^\d{4}$').hasMatch(last4)) problem = 'cardLast4Bad';
    if (problem == null &&
        s.cards.any((c) => c.id != widget.edit?.id && c.ref == last4 && c.bank == _bankName)) {
      problem = 'cardSame';
    }
    setState(() => _problem = problem);
    if (problem != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(tr(s.lang, problem))));
      return;
    }
    final b = widget.edit ?? RecurringBill(category: 'card', since: ymd(s.now()), method: 'upi');
    b
      ..bank = _bankName
      ..name = _name.text.trim()
      ..ref = last4
      ..stmtDay = _stmtDay
      ..dueDay = _dueDay
      ..everyDays = 0
      ..autoPay = false
      ..counts = _counts;
    await s.saveBill(b);
    if (!mounted) return;
    showSaved(context, s.lang);
    Navigator.pop(context);
  }

  Future<void> _delete(AppState s) async {
    final emis = s.cardEmis.where((b) => b.parentId == widget.edit!.id).length;
    if (!await confirmDeleteBill(context, s.lang,
        tr(s.lang, emis == 0 ? 'deleteCardQ' : emis == 1 ? 'deleteCardEmiQ' : 'deleteCardEmisQ').replaceAll('{n}', '$emis'))) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final binId = await s.deleteBill(widget.edit!);
    if (mounted) Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(tr(s.lang, 'movedToBin')),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(label: tr(s.lang, 'undo'), onPressed: () => s.restoreFromBin(binId)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    Widget chip(String label, bool on, VoidCallback tap) => ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 16)),
          selected: on,
          showCheckmark: false,
          selectedColor: AppColors.primarySoft,
          side: BorderSide(color: on ? AppColors.primary : AppColors.line, width: on ? 2 : 1),
          onSelected: (_) => tap(),
        );
    Widget day(String label, int d, ValueChanged<int> set) => SizedBox(
          width: double.infinity,
          child: BigChoice(
            onTap: () async {
              final x = await pickBillDay(context, s.lang, d, maxDay: 31, titleKey: 'expWhenDue');
              if (x != null) setState(() => set(x));
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 13, color: AppColors.muted)),
              Text(_f(l('cardDayOf'), {'d': dayNth(s.lang, d)}),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    final color = widget.edit == null ? bankColor(_bankName) : bankColor(_bankName, cardShade(s, widget.edit!));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.edit == null ? l('addCard') : l('editCard')),
        actions: [
          if (widget.edit != null)
            IconButton(
                tooltip: l('delete'),
                icon: Icon(Icons.delete_outline, color: AppColors.warn),
                onPressed: () => _delete(s)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(60),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            onPressed: () => _save(s),
            child:
                Text(l('save'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          // What it will look like.
          Container(
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.35)!]),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_bankName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13)),
              Text(_name.text.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              Text('•••• •••• •••• ${_last4.text.trim().padRight(4, '•')}',
                  style: const TextStyle(
                      color: Colors.white, fontFamily: amountFont, fontSize: 18, letterSpacing: 2)),
            ]),
          ),
          const SizedBox(height: 14),
          SectionLabel(l('cardBank')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in cardBanks.keys) chip(b, _bank == b, () => setState(() => _bank = b)),
            chip(l('cardOtherBank'), _bank == '', () => setState(() => _bank = '')),
          ]),
          if (_bank == '') ...[
            const SizedBox(height: 8),
            TextField(
              controller: _otherBank,
              maxLength: 30,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l('cardBankName')),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            maxLength: 30,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l('cardName'), hintText: l('cardNameHint')),
          ),
          TextField(
            controller: _last4,
            maxLength: 4,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() => _problem = null),
            style: const TextStyle(fontFamily: amountFont, fontSize: 20, letterSpacing: 4),
            decoration: InputDecoration(
                labelText: l('cardLast4'),
                // Stays under the box, not only in a toast that goes away.
                errorText: _problem == 'cardLast4Bad' || _problem == 'cardSame' ? l(_problem!) : null),
          ),
          const SizedBox(height: 8),
          day(l('cardStmtDay'), _stmtDay, (x) => _stmtDay = x),
          const SizedBox(height: 10),
          day(l('cardDueDay'), _dueDay, (x) => _dueDay = x),
          const SizedBox(height: 18),
          SectionLabel(l('cardCountsQ')),
          for (final yes in [false, true]) ...[
            BigChoice(
              onTap: () => setState(() => _counts = !yes),
              background: _counts == !yes ? AppColors.primarySoft : null,
              border: _counts == !yes ? AppColors.primary : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l(yes ? 'cardCountsYes' : 'cardCountsNo'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text(l(yes ? 'cardCountsYesSub' : 'cardCountsNoSub'),
                    style: TextStyle(fontSize: 14, color: AppColors.muted)),
              ]),
            ),
            const SizedBox(height: 8),
          ],
          Text(l('cardCountsWhy'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(l('cardSafe'),
                style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.ink)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────── Bill is out / pay ───────────────────────────────

/// "Your bill came on 3 Dec": its total and minimum.
Future<void> noteStatementFlow(BuildContext context, RecurringBill b) async {
  final s = context.read<AppState>();
  final r = await showModalBottomSheet<(double, double)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _StatementSheet(bill: b),
  );
  if (r == null || !context.mounted) return;
  await s.setStatement(b, r.$1, r.$2);
  if (context.mounted) showSaved(context, s.lang);
}

class _StatementSheet extends StatefulWidget {
  const _StatementSheet({required this.bill});
  final RecurringBill bill;

  @override
  State<_StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<_StatementSheet> {
  final _total = TextEditingController();
  final _min = TextEditingController();
  String? _problem;

  @override
  void initState() {
    super.initState();
    // An old "too big" goes away as soon as the amount is changed.
    void clear() {
      if (_problem != null) setState(() => _problem = null);
    }

    _total.addListener(clear);
    _min.addListener(clear);
  }

  @override
  void dispose() {
    _total.dispose();
    _min.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final stmt = widget.bill.lastStatement(s.now());
    final due = widget.bill.dueAfter(stmt);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.bill.cardTitle,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(_f(l('cardOutTitle'), {'d': _d(s.lang, stmt)}),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(l('cardOutSub'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
            const SizedBox(height: 12),
            AmountBox(question: l('stmtTotal'), controller: _total),
            const SizedBox(height: 10),
            AmountBox(question: l('stmtMin'), controller: _min),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_problem!, style: TextStyle(color: AppColors.warn)),
              ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white),
              onPressed: () {
                final total = parseNum(_total.text.trim());
                final min = parseNum(_min.text.trim()) ?? 0;
                String? p = amountError(s.lang, _total.text) ?? amountError(s.lang, _min.text);
                if (total == null) p ??= l('invalidNumber');
                if (p == null && min > total!) p = l('stmtMinBig');
                if (p != null) {
                  setState(() => _problem = p);
                  return;
                }
                Navigator.pop(context, (total!, min));
              },
              child: Text(_f(l('stmtSave'), {'d': _d(s.lang, due)}),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Full / minimum / other amount; less than full warns about interest.
Future<void> payCardFlow(BuildContext context, RecurringBill b) async {
  final s = context.read<AppState>();
  final result = await showModalBottomSheet<(double, DateTime)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PayCardSheet(bill: b),
  );
  if (result == null || !context.mounted) return;
  final (amount, paidOn) = result;
  final e = await s.payCard(b, amount, paidOn: paidOn);
  if (!context.mounted) return;
  final left = s.cardNow(b).left;
  showSaved(context, s.lang,
      text: [
        _f(tr(s.lang, 'cardPaidSaved'), {'x': rupees(amount), 'name': b.cardTitle}),
        if (left > 0) _f(tr(s.lang, 'cardPartLeft'), {'x': rupees(left)}),
      ].join(' · '),
      onUndo: () => s.undoPayBill(b, e));
}

class _PayCardSheet extends StatefulWidget {
  const _PayCardSheet({required this.bill});
  final RecurringBill bill;

  @override
  State<_PayCardSheet> createState() => _PayCardSheetState();
}

class _PayCardSheetState extends State<_PayCardSheet> {
  DateTime? _paidOn;
  int _pick = 0; // 0 full, 1 minimum, 2 other
  final _other = TextEditingController();

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final b = widget.bill;
    final c = s.cardNow(b);
    final full = c.left;
    final min = b.minDue > c.paid ? roundTo(b.minDue - c.paid) : 0.0;
    final amount = switch (_pick) {
      0 => full,
      1 => min,
      _ => parseNum(_other.text.trim()) ?? 0,
    };
    Widget option(int i, String title, String sub, String value) => InkWell(
          onTap: () => setState(() => _pick = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Icon(_pick == i ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: _pick == i ? AppColors.primary : AppColors.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(sub, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ]),
              ),
              Text(value,
                  style: const TextStyle(
                      fontFamily: amountFont, fontSize: 17, fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l('cardHowMuch'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text(b.cardTitle, style: TextStyle(fontSize: 14, color: AppColors.muted)),
            if (!b.counts) CardNotCountedNote(card: b, amount: 0),
            const SizedBox(height: 8),
            option(0, l('cardFull'), l('cardFullSub'), rupees(full)),
            if (min > 0 && min < full)
              option(1, l('cardMinOnly'),
                  _f(l('cardMinOnlySub'), {'x': rupees(roundTo(full - min))}), rupees(min)),
            option(2, l('cardOther'), '', ''),
            if (_pick == 2)
              TextField(
                controller: _other,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                style: const TextStyle(
                    fontFamily: amountFont, fontSize: 22, fontWeight: FontWeight.w700),
                decoration:
                    InputDecoration(prefixText: '₹ ', errorText: amountError(s.lang, _other.text)),
              ),
            ListTile(leading: const Icon(Icons.calendar_today_outlined),
              contentPadding: EdgeInsets.zero,
              title: Text(l('payOn')), subtitle: Text(shortDate(s.lang, _paidOn ?? s.now())),
              trailing: Text('${l('change')} ›',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.primary)),
              onTap: () async {
                final date = await safeDatePicker(context: context, initialDate: _paidOn ?? s.now(),
                    firstDate: DateTime.tryParse(b.stmtDate) ?? s.now(), lastDate: s.now());
                if (date != null && mounted) setState(() => _paidOn = date);
              }),
            // Below the minimum: a late fee on top of interest.
            if (amount > 0 && min > 0 && amount < min - 0.005)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softRed,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.warn),
                ),
                child: Text(_f(l('cardBelowMinWarn'), {'x': rupees(min)}),
                    style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w700, color: AppColors.ink)),
              )
            else if (amount > 0 && amount < full)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.softRed,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(l('cardMinWarn'),
                    style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.ink)),
              ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white),
              onPressed: amount <= 0 || amount > full || (_pick == 2 && amountError(s.lang, _other.text) != null)
                  ? null
                  : () => Navigator.pop(context, (amount, _paidOn ?? s.now())),
              child: Text('${l('save')} · ${rupees(amount)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }
}

double roundTo(double v) => (v * 100).roundToDouble() / 100;

// ─────────────────────────────── EMIs and loans ───────────────────────────────

const loanKinds = ['home', 'car', 'bike', 'personal', 'gold', 'education', 'app', 'card', 'other'];
const loanEmoji = {
  'home': '🏡',
  'car': '🚗',
  'bike': '🛵',
  'personal': '👤',
  'gold': '🪙',
  'education': '🎓',
  'app': '📱',
  'card': '💳',
  'other': '🏦',
};

/// "Home loan · SBI", "Phone EMI · HDFC ••1234".
String loanTitle(AppState s, RecurringBill b) {
  if (b.isCardEmi) {
    final card = s.cards.where((c) => c.id == b.parentId).firstOrNull;
    return [b.name.isEmpty ? tr(s.lang, 'emiShort') : b.name, if (card != null) card.cardTitle]
        .join(' · ');
  }
  return [
    tr(s.lang, 'loan_${b.loanKind}'),
    if (b.bank.isNotEmpty) b.bank,
    if (b.name.isNotEmpty) b.name,
  ].join(' · ');
}

class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final loans = s.loans, onCards = s.cardEmis;
    final running = [...loans, ...onCards].where((b) => !s.loanDone(b)).toList();
    final monthly = running.fold(0.0, (a, b) => a + b.amount);
    final ends = [for (final b in running) s.loanEnds(b)].whereType<DateTime>().toList()..sort();
    return Scaffold(
      appBar: AppBar(title: Text(l('loansTitle'))),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'addLoan',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const AddLoanScreen())),
        icon: const Icon(Icons.add),
        label:
            Text(l('addLoan'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          if (loans.isEmpty && onCards.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  Text('🏦\n\n${l('loansNone')}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: AppColors.muted)),
                ],
              ),
            )
          else ...[
            HeroCard(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_f(l(running.length == 1 ? 'loansMonthlyOne' : 'loansMonthly'), {'n': '${running.length}'}).toUpperCase(),
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700)),
                Text(rupees(monthly),
                    style: const TextStyle(
                        color: Colors.white,
                        fontFamily: amountFont,
                        fontSize: 30,
                        fontWeight: FontWeight.w700)),
                if (ends.isNotEmpty)
                  Text(
                      _f(l('loansEnd'),
                          {'d': '${monthNames[s.lang]![ends.last.month - 1]} ${ends.last.year}'}),
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
              ]),
            ),
            if (loans.isNotEmpty) ...[
              const SizedBox(height: 14),
              SectionLabel(l('loansFromBank')),
              _LoanList(loans),
            ],
            if (onCards.isNotEmpty) ...[
              const SizedBox(height: 14),
              SectionLabel(l('loansOnCards')),
              _LoanList(onCards),
              const SizedBox(height: 6),
              Text(l('cardEmiNote'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ],
        ],
      ),
    );
  }
}

class _LoanList extends StatelessWidget {
  const _LoanList(this.list);
  final List<RecurringBill> list;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    return Container(
      decoration: AppDecor.card(radius: 18),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(children: [
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) Divider(height: 1, color: AppColors.divider),
          Builder(builder: (_) {
            final b = list[i];
            final paid = s.emisPaid(b);
            final done = s.loanDone(b);
            final end = s.loanEnds(b);
            final card = b.isCardEmi ? s.cards.where((c) => c.id == b.parentId).firstOrNull : null;
            final sub = [
              if (b.isLoan) _f(l(b.writesItself ? 'autoOnDay' : 'expOnDay'), {'d': dayNth(s.lang, b.dueDay)}),
              if (b.emiTotal > 0)
                done
                    ? _f(l('loanDoneTxt'), {'n': '${b.emiTotal}'})
                    : _f(l('loanProgress'),
                        {'a': '${paid > b.emiTotal ? b.emiTotal : paid}', 'b': '${b.emiTotal}'}),
              if (!done && b.emiTotal > 0 && b.emiTotal - paid == 1)
                l('loanLastOne')
              else if (!done && end != null)
                _f(l('loanEnds'), {'d': '${monthNames[s.lang]![end.month - 1]} ${end.year}'}),
            ].join(' · ');
            final dueSoon = b.isLoan && !done && !b.writesItself && b.daysLeft(today) <= 7;
            return InkWell(
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => AddLoanScreen(edit: b))),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(children: [
                  card != null
                      ? CardChip(card.bank, shade: cardShade(s, card))
                      : Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(12)),
                          child: Text(loanEmoji[b.isCardEmi ? 'card' : b.loanKind] ?? '🏦',
                              style: const TextStyle(fontSize: 20))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(loanTitle(s, b),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      Text(sub,
                          style: TextStyle(
                              fontSize: 13, color: done ? AppColors.success : AppColors.muted)),
                      if (b.emiTotal > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (paid / b.emiTotal).clamp(0.0, 1.0),
                              minHeight: 6,
                              color: done ? AppColors.success : AppColors.primary,
                              backgroundColor: AppColors.primarySoft,
                            ),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(rupees(b.amount),
                            style: const TextStyle(
                                fontFamily: amountFont, fontSize: 16, fontWeight: FontWeight.w700)),
                        if (dueSoon)
                          SizedBox(
                            height: 34,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                  foregroundColor: Colors.white),
                              onPressed: () async {
                                final e = await s.payBill(b, b.amount);
                                if (context.mounted) {
                                  showSaved(context, s.lang,
                                      text: _f(l('expBillPaid'), {'x': rupees(b.amount)}),
                                      onUndo: () => s.undoPayBill(b, e));
                                }
                              },
                              child: Text(l('expPaid')),
                            ),
                          ),
                      ]),
                ]),
              ),
            );
          }),
        ],
      ]),
    );
  }
}

// ─────────────────────────────── Add / change an EMI ───────────────────────────────

class AddLoanScreen extends StatefulWidget {
  const AddLoanScreen({super.key, this.edit, this.startEmi, this.startMonths});
  final RecurringBill? edit;

  /// From What if › Take a loan: the EMI and how many.
  final double? startEmi;
  final int? startMonths;

  @override
  State<AddLoanScreen> createState() => _AddLoanScreenState();
}

class _AddLoanScreenState extends State<AddLoanScreen> {
  late String _kind = widget.edit == null
      ? (widget.startEmi != null ? 'personal' : 'home')
      : widget.edit!.isCardEmi
          ? 'card'
          : widget.edit!.loanKind;
  late final _bank = TextEditingController(text: widget.edit?.bank ?? '');
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late final _amount = TextEditingController(
      text: (widget.edit?.amount ?? 0) > 0
          ? qtyText(widget.edit!.amount)
          : widget.startEmi != null
              ? qtyText(widget.startEmi!)
              : '');
  late final _total = TextEditingController(
      text: (widget.edit?.emiTotal ?? 0) > 0
          ? '${widget.edit!.emiTotal}'
          : widget.startMonths != null
              ? '${widget.startMonths}'
              : '');
  late final _before = TextEditingController(
      text: (widget.edit?.emiBefore ?? 0) > 0 ? '${widget.edit!.emiBefore}' : '');
  late int _day = widget.edit?.dueDay ?? 5;
  bool _leaving = false;
  late bool _auto = widget.edit?.autoPay ?? true;
  late int? _card = widget.edit?.parentId;

  @override
  void dispose() {
    for (final c in [_bank, _name, _amount, _total, _before]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    final cardEmi = _kind == 'card';
    final total = _total.text.trim().isEmpty ? 0 : parseIntAny(_total.text) ?? -1;
    final before = _before.text.trim().isEmpty ? 0 : parseIntAny(_before.text) ?? -1;
    String? problem = amountError(s.lang, _amount.text);
    if ((parseNum(_amount.text.trim()) ?? 0) <= 0) problem ??= tr(s.lang, 'invalidNumber');
    // "EMIs already paid" only means something with how many in all.
    if (total < 0 || before < 0 || (total > 0 && before > total)) problem ??= tr(s.lang, 'loanCountBad');
    if (total == 0 && before > 0) problem ??= tr(s.lang, 'loanNeedTotal');
    if (cardEmi && _card == null) problem ??= tr(s.lang, 'loanNoCards');
    if (!cardEmi && _bank.text.trim().isEmpty) problem ??= tr(s.lang, 'loanNeedName');
    if (problem != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final b = widget.edit ?? RecurringBill(category: 'emi', since: ymd(s.now()));
    b
      ..category = cardEmi ? 'card_emi' : 'emi'
      ..loanKind = cardEmi ? '' : _kind
      ..parentId = cardEmi ? _card : null
      ..bank = cardEmi ? '' : _bank.text.trim()
      ..name = _name.text.trim()
      ..amount = parseNum(_amount.text.trim())!
      ..dueDay = cardEmi ? 0 : _day
      ..everyDays = 0
      ..autoPay = !cardEmi && _auto
      ..method = 'upi'
      ..emiTotal = total
      ..emiBefore = before;
    final isNew = widget.edit == null;
    await s.saveBill(b);
    if (!mounted) return;
    if (isNew) await askPaidThisMonth(context, s, b);
    if (!mounted) return;
    setState(() => _leaving = true);
    showSaved(context, s.lang);
    // After the rebuild that lets the page close.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _delete(AppState s) async {
    if (!await confirmDeleteBill(context, s.lang, tr(s.lang, 'deleteLoanQ'))) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final binId = await s.deleteBill(widget.edit!);
    if (mounted) Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(tr(s.lang, 'movedToBin')),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(label: tr(s.lang, 'undo'), onPressed: () => s.restoreFromBin(binId)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final cardEmi = _kind == 'card';
    Widget chip(String label, bool on, VoidCallback tap) => ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 15)),
          selected: on,
          showCheckmark: false,
          selectedColor: AppColors.primarySoft,
          side: BorderSide(color: on ? AppColors.primary : AppColors.line, width: on ? 2 : 1),
          onSelected: (_) => tap(),
        );
    // Half-filled: ask before Back throws it away.
    final dirty = widget.edit == null &&
        (_bank.text.trim().isNotEmpty || _name.text.trim().isNotEmpty ||
            (_amount.text.trim().isNotEmpty && widget.startEmi == null) ||
            (_total.text.trim().isNotEmpty && widget.startMonths == null) ||
            _before.text.trim().isNotEmpty);
    return PopScope(
      canPop: !dirty || _leaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l('discardDraft')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('keepEditing'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('discard'))),
            ],
          ),
        );
        if (leave == true && mounted) {
          setState(() => _leaving = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(widget.edit == null ? l('addLoan') : l('editLoan')),
        actions: [
          if (widget.edit != null)
            IconButton(
                tooltip: l('delete'),
                icon: Icon(Icons.delete_outline, color: AppColors.warn),
                onPressed: () => _delete(s)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(60),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            onPressed: () => _save(s),
            child:
                Text(l('save'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SectionLabel(l('loanKindQ')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in loanKinds)
              chip('${loanEmoji[k]} ${l('loan_$k')}', _kind == k, () => setState(() => _kind = k)),
          ]),
          const SizedBox(height: 14),
          if (cardEmi) ...[
            SectionLabel(l('loanWhichCard')),
            if (s.cards.isEmpty) ...[
              Text(l('loanNoCards'), style: TextStyle(color: AppColors.warn)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const AddCardScreen())),
                icon: const Icon(Icons.add),
                label: Text(l('addCard')),
              ),
            ] else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in s.cards)
                  chip(c.cardTitle, _card == c.id, () => setState(() => _card = c.id)),
              ]),
            const SizedBox(height: 10),
          ] else
            TextField(
              controller: _bank,
              maxLength: 30,
              decoration:
                  InputDecoration(labelText: l('loanLender'), hintText: l('loanLenderHint')),
            ),
          TextField(
            controller: _name,
            maxLength: 30,
            decoration: InputDecoration(labelText: l('loanFor'), hintText: l('loanForHint')),
          ),
          AmountBox(question: l('loanEmi'), controller: _amount),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _total,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l('loanTotal')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _before,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l('loanBefore')),
              ),
            ),
          ]),
          if (!cardEmi) ...[
            const SizedBox(height: 14),
            BigChoice(
              onTap: () async {
                final d = await pickBillDay(context, s.lang, _day, maxDay: 31, titleKey: 'loanDay');
                if (d != null) setState(() => _day = d);
              },
              child: Text('${l('loanDay')}: ${_f(l('cardDayOf'), {'d': dayNth(s.lang, _day)})}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 14),
            SectionLabel(l('loanHowQ')),
            for (final auto in [true, false]) ...[
              BigChoice(
                onTap: () => setState(() => _auto = auto),
                background: _auto == auto ? AppColors.primarySoft : null,
                border: _auto == auto ? AppColors.primary : null,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l(auto ? 'loanAuto' : 'loanSelf'),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(l(auto ? 'loanAutoSub' : 'loanSelfSub'),
                      style: TextStyle(fontSize: 14, color: AppColors.muted)),
                ]),
              ),
              const SizedBox(height: 8),
            ],
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(l('cardEmiNote'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ),
        ],
      ),
    ));
  }
}

/// "Delete this card?" before a card or loan goes to Deleted items.
Future<bool> confirmDeleteBill(BuildContext context, String lang, String question) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(question),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(lang, 'cancel'))),
        FilledButton(
            key: const Key('confirmDelete'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(lang, 'delete'))),
      ],
    ),
  );
  return ok == true;
}


/// "This card bill isn't in your spending: you record card purchases one by
/// one · Count the bill". On the pay sheet ([amount] 0) and in Reports.
class CardNotCountedNote extends StatelessWidget {
  const CardNotCountedNote({super.key, required this.card, required this.amount});
  final RecurringBill card;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    String l(String k) => tr(s.lang, k);
    return Container(
      key: Key('cardNotCounted-${card.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
            amount > 0
                ? _f(l('cardNotCountedReport'), {'c': card.cardTitle, 'x': rupees(amount)})
                : l('cardNotCountedPay'),
            style: const TextStyle(fontSize: 14, height: 1.35)),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () async {
              await s.setCardCounts(card, true);
              if (context.mounted) showSaved(context, s.lang, text: l('cardNowCounted'));
            },
            child: Text(l('cardCountIt'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}
