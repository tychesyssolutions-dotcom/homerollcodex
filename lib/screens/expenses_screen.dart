// Household expenses and monthly bills: add an expense (type, speak or scan),
// bills due soon on Today, and the Payments tab (helpers / bills / expenses).

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../bill_scan.dart';
import '../billing.dart' show roundRupees;
import '../expenses.dart';
import '../grocery.dart' show grocerySpend;
import '../models.dart' show ymd;
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import '../voice_parse.dart' show parseNumber;
import 'bills_screen.dart';
import 'cards_screen.dart';
import 'add_sheet.dart';
import 'grocery_screen.dart' show openGroceries;
import 'voice_screen.dart' show MicInField;
import 'widgets.dart';

String _fill(String s, Map<String, String> v) {
  var out = s;
  v.forEach((k, x) => out = out.replaceAll('{$k}', x));
  return out;
}

String _shortDate(String lang, DateTime d) => '${d.day} ${monthNames[lang]![d.month - 1]}';

Future<void> openAddExpense(BuildContext context, {Expense? edit}) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => AddExpenseScreen(edit: edit)));

/// Asks the amount actually paid, marks the bill paid, offers undo.
Future<void> payBillFlow(BuildContext context, RecurringBill b) async {
  final s = context.read<AppState>();
  final r = await showModalBottomSheet<_BillPay>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PayBillSheet(bill: b),
  );
  if (r == null || r.paid <= 0 || !context.mounted) return;
  final candidate = s.expenses.where((e) => e.billId == null &&
      e.category == b.category && (e.amount - r.paid).abs() < 0.005 &&
      DateTime.parse(e.date).difference(s.now()).inDays.abs() <= 10).firstOrNull;
  Expense? existing;
  if (candidate != null) {
    final reuse = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(tr(s.lang, 'existingExpenseQ')),
      content: Text('${b.fullTitle(s.lang)} · ${rupees(candidate.amount)}\n${shortDate(s.lang, DateTime.parse(candidate.date))}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'newPayment'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(s.lang, 'linkExpense'))),
      ]));
    if (reuse == null || !context.mounted) return;
    if (reuse) existing = candidate;
  }
  final e = await s.payBill(b, r.paid,
      billTotal: r.total, existing: existing, method: r.method, paidOn: r.date);
  if (!context.mounted) return;
  final left = s.billLeft(b);
  showSaved(context, s.lang,
      text: left > 0
          ? _fill(tr(s.lang, 'partSaved'), {'x': rupees(r.paid), 'y': rupees(left)})
          : _fill(tr(s.lang, 'expBillPaid'), {'x': rupees(r.paid)}),
      onUndo: () => s.undoPayBill(b, e));
}

/// Several bills of a kind due together: tick the ones paid, each with its
/// own amount; one Save writes one expense per bill (all undone together).
Future<void> paidAllFlow(BuildContext context, List<RecurringBill> bills) async {
  final s = context.read<AppState>();
  final r = await showModalBottomSheet<List<(RecurringBill, double)>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PaidAllSheet(bills: bills),
  );
  if (r == null || r.isEmpty || !context.mounted) return;
  final done = <(RecurringBill, Expense)>[];
  for (final (b, amount) in r) {
    done.add((b, await s.payBill(b, amount)));
  }
  if (!context.mounted) return;
  final total = r.fold(0.0, (a, x) => a + x.$2);
  showSaved(context, s.lang,
      text: _fill(tr(s.lang, 'paidAllDone'), {'n': '${r.length}', 'x': rupees(total)}),
      onUndo: () async {
    for (final (b, e) in done.reversed) {
      await s.undoPayBill(b, e);
    }
  });
}

class _PaidAllSheet extends StatefulWidget {
  const _PaidAllSheet({required this.bills});
  final List<RecurringBill> bills;

  @override
  State<_PaidAllSheet> createState() => _PaidAllSheetState();
}

class _PaidAllSheetState extends State<_PaidAllSheet> {
  late final List<bool> _on = [for (final _ in widget.bills) true];
  late final List<TextEditingController> _amt = [
    for (final b in widget.bills)
      TextEditingController(text: b.amount > 0 ? qtyText(b.amount) : ''),
  ];

  @override
  void dispose() {
    for (final c in _amt) {
      c.dispose();
    }
    super.dispose();
  }

  List<(RecurringBill, double)> get _picked => [
        for (var i = 0; i < widget.bills.length; i++)
          if (_on[i] && (parseNum(_amt[i].text.trim()) ?? 0) > 0)
            (widget.bills[i], parseNum(_amt[i].text.trim())!),
      ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final picked = _picked;
    final bad = [
      for (var i = 0; i < widget.bills.length; i++)
        if (_on[i] && amountError(s.lang, _amt[i].text) != null) i,
    ];
    final total = picked.fold(0.0, (a, x) => a + x.$2);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l('paidAllQ'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(l('paidAllSub'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 8),
              for (var i = 0; i < widget.bills.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Checkbox(value: _on[i], onChanged: (v) => setState(() => _on[i] = v ?? false)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.bills[i].title(s.lang),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        if (widget.bills[i].ref.isNotEmpty)
                          Text(widget.bills[i].refText,
                              style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ]),
                    ),
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: _amt[i],
                        enabled: _on[i],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.end,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                            fontFamily: amountFont, fontSize: 18, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                            prefixText: '₹ ',
                            isDense: true,
                            errorText: bad.contains(i) ? '!' : null),
                      ),
                    ),
                  ]),
                ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white),
                onPressed:
                    picked.isEmpty || bad.isNotEmpty ? null : () => Navigator.pop(context, picked),
                child: Text(_fill(l('paidAllSave'), {'n': '${picked.length}', 'x': rupees(total)}),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Paid all" or "Paid part" for a monthly bill. For a bill already paid
/// in part, just how much more was paid.
typedef _BillPay = ({double paid, double total, String method, DateTime? date});

class _PayBillSheet extends StatefulWidget {
  const _PayBillSheet({required this.bill, this.paying, this.askHow = true});

  /// Show the Cash / UPI / Card / Bank chips and the payment date.
  final bool askHow;
  final double? paying;
  final RecurringBill bill;

  @override
  State<_PayBillSheet> createState() => _PayBillSheetState();
}

class _PayBillSheetState extends State<_PayBillSheet> {
  late final TextEditingController _total;
  late final TextEditingController _now;
  bool _part = false;

  /// The bill-amount box, once shown for paying too much, stays while they
  /// type a bigger bill (it would vanish at ₹1,100 on the way to ₹1,200).
  bool _raising = false;
  String _method = 'cash';
  DateTime? _date;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final b = widget.bill;
    _method = b.method.isEmpty ? 'cash' : b.method;
    final usual = b.partTotal > 0 ? b.partTotal : b.amount;
    _total = TextEditingController(text: usual > 0 ? qtyText(usual) : '');
    _now = TextEditingController(text: widget.paying != null ? qtyText(widget.paying!) : b.partTotal > 0 ? qtyText(s.billLeft(b)) : '');
    _part = widget.paying != null;
    if (widget.paying != null && widget.paying! > usual) _total.text = qtyText(widget.paying!);
  }

  @override
  void dispose() {
    _total.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final b = widget.bill;
    final inParts = b.partTotal > 0;
    final paidSoFar = s.billPaidSoFar(b);

    _BillPay? result() {
      final total = parseAmount(_total.text);
      if (total == null || total <= 0) return null;
      if (!inParts && !_part) return (paid: total, total: total, method: _method, date: _date);
      final now = parseAmount(_now.text);
      if (now == null || now <= 0 || now + paidSoFar > total + 0.005) return null;
      return (paid: now, total: total, method: _method, date: _date);
    }

    Widget choice(String text, bool on, VoidCallback tap) => Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: on ? AppColors.primarySoft : AppColors.card,
              side:
                  BorderSide(color: on ? AppColors.primary : AppColors.line, width: on ? 2.5 : 1.5),
            ),
            onPressed: tap,
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: Listenable.merge([_total, _now]),
          builder: (context, _) {
            final r = result();
            final total = parseAmount(_total.text) ?? 0;
            final now = parseAmount(_now.text) ?? 0;
            final left = total - paidSoFar - (inParts || _part ? now : total);
            // More than what's left: say so, and let them raise the bill.
            final over = inParts && now > 0 && now + paidSoFar > total + 0.005;
            if (over) _raising = true;
            // Paying part of a new bill, but more than the whole bill.
            final partOver = !inParts && _part && now > 0 && total > 0 && now > total + 0.005;
            Widget tooMuch(double left) => Text(
                _fill(l('partTooMuch'), {
                  'x': rupees(now),
                  'y': rupees(roundRupees(left < 0 ? 0 : left)),
                }),
                key: const Key('partTooMuch'),
                style: TextStyle(fontSize: 15, color: AppColors.warn, fontWeight: FontWeight.w600));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${expenseCat(b.category).emoji} ${b.fullTitle(s.lang)}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                if (inParts) ...[
                  Text(_fill(l('partSoFar'), {'x': rupees(paidSoFar), 'y': rupees(b.partTotal)}),
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                  const SizedBox(height: 10),
                  AmountBox(question: l('partHowMuchNow'), controller: _now),
                  if (over) ...[
                    const SizedBox(height: 10),
                    tooMuch(total - paidSoFar),
                  ],
                  if (_raising) ...[
                    const SizedBox(height: 10),
                    AmountBox(question: l('partBillAmount'), controller: _total),
                  ],
                ] else ...[
                  AmountBox(question: l('partBillAmount'), controller: _total),
                  const SizedBox(height: 12),
                  Row(children: [
                    choice(l('partAll'), !_part, () => setState(() => _part = false)),
                    const SizedBox(width: 10),
                    choice(l('partSome'), _part, () => setState(() => _part = true)),
                  ]),
                  if (_part) ...[
                    const SizedBox(height: 12),
                    AmountBox(question: l('partHowMuchNow'), controller: _now),
                    if (partOver) ...[const SizedBox(height: 10), tooMuch(total)],
                  ],
                ],
                if ((inParts || _part) && r != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: Text(l(left > 0.005 ? 'partLeft' : 'fullyPaidNow'), style: const TextStyle(fontSize: 16))),
                    Text(left > 0.005 ? rupees(roundRupees(left)) : '✓',
                        style: TextStyle(
                            fontFamily: amountFont,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: left > 0.005 ? AppColors.warn : AppColors.success)),
                  ]),
                ],
                if (widget.askHow) ...[
                  const SizedBox(height: 16),
                  Text(l('howPaid'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  PayMethodChips(
                      lang: s.lang,
                      value: _method,
                      onChanged: (m) {
                        // Done typing: drop the number pad so Save shows.
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(() => _method = m);
                      }),
                  const SizedBox(height: 6),
                  PayDateTile(
                      lang: s.lang,
                      date: _date ?? s.now(),
                      today: s.now(),
                      onChanged: (d) => setState(() => _date = d)),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(58),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white),
                  // Read the boxes at the moment of the tap.
                  onPressed: r == null ? null : () => Navigator.pop(context, result() ?? r),
                  child: Text(l('save'), style: const TextStyle(fontSize: 18)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────── Today pieces ───────────────────────────────

/// "+ Add an expense" and "🛒 Grocery list", side by side (Full Today).
class ExpenseActionsRow extends StatelessWidget {
  const ExpenseActionsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    const text = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    return Row(
      children: [
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: AppColors.success,
                foregroundColor: AppColors.onStrong,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            onPressed: () => showAddSheet(context, paymentsOnly: true),
            child: FittedBox(
                fit: BoxFit.scaleDown, child: Text('＋ ${l('recordMoney')}', style: text, maxLines: 1)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: AppColors.card,
                foregroundColor: AppColors.ink,
                side: BorderSide(color: AppColors.line, width: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            onPressed: () => openGroceries(context, s),
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('🛒 ${l('groceries')}', style: text, maxLines: 1)),
          ),
        ),
      ],
    );
  }
}

/// One big green "➕ Write an expense" button (Simple Today).
class BigExpenseButton extends StatelessWidget {
  const BigExpenseButton({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(72),
              backgroundColor: AppColors.success,
              foregroundColor: AppColors.onStrong,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
          // Same words and choices as Full mode: pay a helper, a bill or
          // write any other expense.
          onPressed: () => showAddSheet(context, paymentsOnly: true),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('＋  ${tr(s.lang, 'recordMoney')}',
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(60),
              backgroundColor: AppColors.card,
              foregroundColor: AppColors.ink,
              side: BorderSide(color: AppColors.line, width: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
          onPressed: () => openGroceries(context, s),
          child: Text('🛒  ${tr(s.lang, 'groceries')}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

// ─────────────────────────────── Add expense ───────────────────────────────

class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({super.key, this.edit});
  final Expense? edit;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  final _form = GlobalKey<FormState>();
  String? _cat;
  String _method = 'cash';
  late DateTime _date;
  bool _scanning = false;
  bool _catMissing = false;
  bool _saving = false;
  bool _discard = false;
  RecurringBill? _selectedBill;
  final _billHintKey = GlobalKey();

  void _chooseCategory(String category) {
    setState(() {
      _cat = category;
      _catMissing = false;
      if (_selectedBill?.category != category) _selectedBill = null;
    });
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _billHintKey.currentContext;
      if (target != null) Scrollable.ensureVisible(target,
          duration: const Duration(milliseconds: 250), alignment: 0.1);
    });
  }

  bool get _dirty => _amount.text != (widget.edit == null ? '' : qtyText(widget.edit!.amount)) ||
      _note.text != (widget.edit?.note ?? '') || _cat != (widget.edit?.category == cardRepay ? 'card' : widget.edit?.category) ||
      _method != (widget.edit?.method ?? 'cash');

  Future<void> _confirmLeave() async {
    final lang = context.read<AppState>().lang;
    final discard = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(tr(lang, 'discardDraft')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(lang, 'keepEditing'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(lang, 'discard'))),
      ]));
    if (discard == true && mounted) {
      setState(() => _discard = true);
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) Navigator.pop(context); });
    }
  }

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    final s = context.read<AppState>();
    _amount = TextEditingController(text: e == null ? '' : qtyText(e.amount));
    _amount.addListener(() { if (mounted) setState(() {}); });
    _note = TextEditingController(text: e?.note ?? '');
    _cat = e?.category == cardRepay ? 'card' : e?.category;
    _method = e?.method ?? 'cash';
    _date = e == null ? s.now() : DateTime.parse(e.date);
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _spoken(AppState s, String text) {
    final r = parseExpenseSpeech(text, parseNumber);
    setState(() {
      if (r.amount != null) _amount.text = qtyText(r.amount!);
      if (r.category != null) {
        _cat = r.category;
        _catMissing = false;
      }
    });
  }

  Future<void> _scan(AppState s, ImageSource source) async {
    String l(String k) => tr(s.lang, k);
    final messenger = ScaffoldMessenger.of(context);
    final shot = await pickHouseholdPhoto(context, source);
    if (shot == null) return;
    setState(() => _scanning = true);
    final reader = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = await reader.processImage(InputImage.fromFilePath(shot.path));
      final total = scanTotal([
        for (final b in text.blocks)
          for (final line in b.lines) line.text
      ]);
      if (!mounted) return;
      if (total == null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l('scanNone'))));
      } else {
        setState(() => _amount.text = qtyText(total));
        messenger
            .showSnackBar(SnackBar(content: Text(_fill(l('scanFound'), {'x': rupees(total)}))));
        s.say(_fill(l('scanFound'), {'x': rupees(total)}));
      }
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l('scanNone'))));
    } finally {
      await reader.close();
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _pickDate(AppState s) async {
    // Close the number pad first so it doesn't pop back over Save.
    FocusManager.instance.primaryFocus?.unfocus();
    final now = s.now();
    final d = await safeDatePicker(
        context: context, initialDate: _date, firstDate: DateTime(now.year - 2), lastDate: now);
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (d != null) setState(() => _date = d);
  }

  Future<void> _submit(AppState s) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final selected = _selectedBill;
      if (selected != null && selected.category == _cat) {
        await _payBill(s, selected);
      } else {
        await _save(s);
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(s.lang, 'saveRetry'))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save(AppState s) async {
    final ok = _form.currentState!.validate();
    if (_cat == null) setState(() => _catMissing = true);
    if (!ok || _cat == null) return;
    if (widget.edit == null) {
      // Paid from a bill reminder and then added here too: ask first.
      final amt = parseNum(_amount.text.trim())!;
      final paid = s.expenses.where((x) {
        if (x.billId == null || x.category != _cat) return false;
        final gap = DateTime.parse(x.date).difference(_date).inDays.abs();
        return gap <= 3 || (gap <= 10 && (x.amount - amt).abs() < 0.5);
      }).firstOrNull;
      if (paid != null) {
        final c = expenseCat(paid.category);
        final again = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr(s.lang, 'dupBillQ')),
            content: Text(_fill(tr(s.lang, 'dupBillNote'), {
              'x': '${c.emoji} ${c.name(s.lang)} ${rupees(paid.amount)}',
              'd': _shortDate(s.lang, DateTime.parse(paid.date)),
            })),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'dupNo'))),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(tr(s.lang, 'dupAddAgain'))),
            ],
          ),
        );
        if (!mounted) return;
        if (again != true) {
          if (again == false) Navigator.pop(context); // nothing to add
          return;
        }
      }
    }
    final e = widget.edit ?? Expense(date: '', category: '', amount: 0);
    e
      ..date = ymd(_date)
      ..category = _cat!
      ..amount = parseNum(_amount.text.trim())!
      ..note = _note.text.trim()
      ..method = _method;
    await s.saveExpense(e);
    if (!mounted) return;
    showSaved(context, s.lang,
        text: _fill(tr(s.lang, 'expSaved'),
            {'x': rupees(e.amount), 'c': expenseCat(e.category).name(s.lang)}));
    Navigator.pop(context);
  }

  /// "This one": the amount typed here pays that bill (one expense, linked
  /// to it). A bill already paid asks first; "yes" saves a separate expense.
  Future<void> _payBill(AppState s, RecurringBill b) async {
    if (!_form.currentState!.validate()) return;
    final amt = parseNum(_amount.text.trim())!;
    if (!_billOpen(s, b)) {
      final again = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(_fill(tr(s.lang, 'expPaidAgainQ'), {'x': b.fullTitle(s.lang)})),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'dupNo'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: Text(tr(s.lang, 'dupAddAgain'))),
          ],
        ),
      );
      if (!mounted) return;
      if (again == true) {
        final e = Expense(
            date: ymd(_date),
            category: b.isCard && !b.counts ? cardRepay : _cat!,
            amount: amt,
            note: _note.text.trim(),
            method: _method);
        await s.saveExpense(e);
      }
      if (mounted) Navigator.pop(context);
      return;
    }
    double? total;
    var paying = amt;
    if (!b.isCard) {
      // The form already asked how and when: the sheet only asks how much.
      final result = await showModalBottomSheet<_BillPay>(
        context: context, isScrollControlled: true, showDragHandle: true,
        builder: (_) => _PayBillSheet(bill: b, paying: amt, askHow: false));
      if (result == null || !mounted) return;
      total = result.total;
      paying = result.paid;
    } else if (amt > s.cardNow(b).left) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(s.lang, 'billTotalBad'))));
      return;
    }
    final e = b.isCard
        ? await s.payCard(b, paying, method: _method, paidOn: _date)
        : await s.payBill(b, paying, method: _method, paidOn: _date, billTotal: total);
    if (!mounted) return;
    final left = b.isCard ? s.cardNow(s.bills.firstWhere((x) => x.id == b.id)).left
        : s.billLeft(s.bills.firstWhere((x) => x.id == b.id));
    final undo = await showDialog<bool>(context: context, barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.check_circle, color: AppColors.success, size: 48),
        title: Text(tr(s.lang, 'saved')),
        content: Text('${b.fullTitle(s.lang)}\n${tr(s.lang, 'recordPayment')} ${rupees(paying)}\n${tr(s.lang, 'payLeft').replaceAll('{x}', rupees(left))}\n${shortDate(s.lang, _date)} · ${_method.toUpperCase()}'),
        actions: [
          TextButton(onPressed: () => showModalBottomSheet<void>(context: ctx,
            showDragHandle: true, isScrollControlled: true,
            builder: (_) => SafeArea(child: ListView(shrinkWrap: true, children: [
              ListTile(title: Text(tr(s.lang, 'paymentHistory'))),
              for (final payment in s.expenses.where((x) => x.billId == b.id))
                ListTile(title: Text(rupees(payment.amount)),
                    subtitle: Text('${shortDate(s.lang, DateTime.parse(payment.date))} · ${payMethodLabel(s.lang, payment.method, emoji: false)}')),
            ]))), child: Text(tr(s.lang, 'paymentHistory'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(s.lang, 'undo'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'done'))),
        ]));
    if (undo == true) await s.undoPayBill(b, e);
    if (mounted) Navigator.pop(context);
  }

  /// Can be paid now: not one that writes itself, and not paid recently
  /// (paid and the next one more than a week away).
  bool _billOpen(AppState s, RecurringBill b) => b.isCard
      ? s.cardNow(b).state == CardState.due
      : !b.writesItself && (b.partTotal > 0 || b.lastPaid.isEmpty || b.daysLeft(s.now()) <= 7);

  /// Under the category: the user's bills of that kind ("This one"), or for
  /// a kind that usually repeats, "Comes every month? Make it a bill".
  Widget _billHint(AppState s) {
    String l(String k) => tr(s.lang, k);
    if (widget.edit != null || _cat == null) return const SizedBox.shrink();
    final mine =
        s.bills.where((b) => b.category == _cat && !b.isCardEmi && !s.loanDone(b)).toList();
    final box = BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.primary, width: 2),
    );
    if (mine.isEmpty) {
      if (!const {
        'electricity',
        'rent',
        'phone',
        'emi',
        'society',
        'water',
        'gas',
        'school',
        'card'
      }.contains(_cat)) {
        return const SizedBox.shrink();
      }
      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: box.copyWith(border: Border.all(color: AppColors.border)),
        child: Row(children: [
          const Text('🔁', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l('expMakeBillQ'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(l('expMakeBillSub'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ]),
          ),
          OutlinedButton(
            onPressed: () async {
              final before = s.bills.length;
              await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => _cat == 'card'
                          ? const AddCardScreen()
                          : AddBillScreen(category: _cat, amount: parseNum(_amount.text.trim()))));
              if (!mounted) return;
              // A new bill/card was just created — return cleanly instead of
              // asking "Is this one of your bills?" on the expense form.
              if (s.bills.length > before) Navigator.pop(context);
            },
            child: Text(l('expMakeBill')),
          ),
        ]),
      );
    }
    final today = s.now();
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      decoration: box,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l('expHasBills'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        for (final b in mine)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // A card's title already ends in its last 4 digits.
                  Text(b.isCard ? b.cardTitle : [b.title(s.lang), if (b.ref.isNotEmpty) b.refText].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                      b.isCard
                          // Same words as the Cards page: what's left, or
                          // "Bill comes on 3 Dec", or "Paid in full".
                          ? [
                              cardLine(s, b, s.cardNow(b)).split(' · ').first,
                              if (s.cardNow(b).state == CardState.due) rupees(s.cardNow(b).left),
                            ].join(' · ')
                          : b.writesItself
                          ? _fill(l('expBillAutoNote'), {'d': dayNth(s.lang, b.dueDay)})
                          : _billOpen(s, b)
                              ? '${_fill(l('expBillDue'), {
                                      'd': _shortDate(s.lang, b.nextDue(today))
                                    })}'
                                  '${b.amount > 0 ? ' · ${rupees(b.partTotal > 0 ? s.billLeft(b) : b.amount)}' : ''}'
                              : _fill(l('expBillPaidOn'),
                                  {'d': _shortDate(s.lang, DateTime.parse(b.lastPaid))}),
                      style: TextStyle(
                          fontSize: 13,
                          color: _billOpen(s, b) ? AppColors.muted : AppColors.success)),
                ]),
              ),
              Radio<int>(value: b.id!, groupValue: _selectedBill?.id,
                onChanged: _saving ? null : (_) => setState(() => _selectedBill = b)),
            ]),
          ),
        const SizedBox(height: 6),
        Material(color: Colors.transparent, child: RadioListTile<bool>(value: true, groupValue: _selectedBill == null,
            title: Text(l('expOrSeparate')),
            onChanged: _saving ? null : (_) => setState(() => _selectedBill = null))),
      ]),
    );
  }

  Future<void> _delete(AppState s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(s.lang, 'expDeleteQ')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warn),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(s.lang, 'delete'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    _discard = true;
    final e = widget.edit!;
    final binId = await s.deleteExpense(e);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(tr(s.lang, 'movedToBin')),
        duration: const Duration(seconds: 8), // time to notice and undo
        persist: false,
        action: SnackBarAction(label: tr(s.lang, 'undo'), onPressed: () => s.restoreFromBin(binId)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final isToday = ymd(_date) == ymd(today);
    Widget chip(String label, bool on, VoidCallback tap) => ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          selected: on,
          showCheckmark: false,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          selectedColor: AppColors.primarySoft,
          side: BorderSide(color: on ? AppColors.primary : AppColors.line, width: on ? 2 : 1),
          onSelected: (_) => tap(),
        );

    return PopScope(canPop: _discard || _saving || !_dirty,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _confirmLeave(); },
      child: Scaffold(
      appBar: AppBar(
        title: Text(widget.edit == null ? l('expAdd') : l('expEdit')),
        actions: [
          if (widget.edit != null)
            IconButton(
                tooltip: l('delete'),
                icon: Icon(Icons.delete_outline, color: AppColors.warn),
                onPressed: () => _delete(s)),
        ],
      ),
      // Lifted above the keyboard so Save is never hidden under it.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(60),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            onPressed: _saving ? null : () => _submit(s),
            child:
                Text('${_selectedBill != null && _selectedBill!.category == _cat ? l('recordPayment') : l('save')} · ${rupees(parseAmount(_amount.text) ?? 0)}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            AmountBox(
              question: l('expHowMuch'),
              controller: _amount,
              validator: (v) {
                final n = parseNum((v ?? '').trim());
                if (n == null || n <= 0) return l('invalidNumber');
                if (n > maxAmount) return l('tooBig');
                return null;
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (s.voiceIn) ...[
                  Expanded(
                    child: Container(
                      height: 56,
                      decoration: BoxDecoration(
                          color: AppColors.successSoft,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border)),
                      child: Row(
                        children: [
                          MicInField(onText: (t) => _spoken(s, t)),
                          Expanded(
                            child: Text(l('expSayHint'),
                                maxLines: 2,
                                style: TextStyle(fontSize: 13, color: AppColors.muted)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 56),
                      backgroundColor: AppColors.card,
                      foregroundColor: AppColors.ink,
                      side: BorderSide(color: AppColors.line, width: 2),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: _scanning
                      ? null
                      : () async {
                          final src = await showModalBottomSheet<ImageSource>(
                            context: context,
                            showDragHandle: true,
                            builder: (ctx) => SafeArea(
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                ListTile(
                                    leading: const Icon(Icons.photo_camera_outlined),
                                    title: Text(l('scanBill')),
                                    onTap: () => Navigator.pop(ctx, ImageSource.camera)),
                                ListTile(
                                    leading: const Icon(Icons.photo_library_outlined),
                                    title: Text(l('scanFromGallery')),
                                    onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
                              ]),
                            ),
                          );
                          if (src != null) await _scan(s, src);
                        },
                  icon: _scanning
                      ? const SizedBox(
                          width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.document_scanner_outlined),
                  label: Text(l('expScan'), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              key: ValueKey(_cat),
              initialValue: _cat,
              isExpanded: true,
              decoration: InputDecoration(labelText: l('expWhatFor'),
                  errorText: _catMissing ? l('expPickCat') : null),
              items: [for (final category in expenseCats)
                DropdownMenuItem(value: category.key,
                    child: Row(children: [Text(category.emoji), const SizedBox(width: 10), Text(category.name(s.lang))]))],
              onChanged: _saving || widget.edit?.billId != null
                  ? null
                  : (value) { if (value != null) _chooseCategory(value); },
            ),
            KeyedSubtree(key: _billHintKey, child: _billHint(s)),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in payMethods)
                  chip(payMethodLabel(s.lang, m), _method == m, () => setState(() => _method = m)),
                chip('📅 ${isToday ? l('today') : _shortDate(s.lang, _date)}', !isToday,
                    () => _pickDate(s)),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                  labelText: l('note'),
                  hintText: l('expNoteHint'),
                  suffixIcon:
                      s.voiceIn ? MicInField(onText: (t) => setState(() => _note.text = t)) : null),
            ),
          ],
        ),
      ),
    ));
  }
}

// ─────────────────────────────── Add bill ───────────────────────────────

class AddBillScreen extends StatefulWidget {
  const AddBillScreen({super.key, this.edit, this.category, this.amount});
  final RecurringBill? edit;

  /// From Add expense ("Comes every month? Make it a bill").
  final String? category;
  final double? amount;

  @override
  State<AddBillScreen> createState() => _AddBillScreenState();
}

class _AddBillScreenState extends State<AddBillScreen> {
  late final TextEditingController _amount;
  late final TextEditingController _name;
  late final TextEditingController _days;
  String _cat = 'electricity';
  bool _monthly = true;
  int _dueDay = 5;
  DateTime? _firstDue;
  bool _autoConsent = false;
  bool _auto = false;
  String _method = 'cash';
  late final TextEditingController _ref;

  /// A name for the user's first bill of this kind (it had none).
  String? _firstName;

  /// Other bills of the kind being added (not this one).
  List<RecurringBill> _siblings(AppState s) =>
      s.bills.where((b) => b.category == _cat && b.id != widget.edit?.id).toList();

  /// Names to tap: gas by company, the rest by place.
  List<String> _labels(String lang) => _cat == 'gas'
      ? const ['Indane', 'HP', 'Bharat']
      : [
          for (final k in ['lblHome', 'lblParents', 'lblShop', 'lblUpstairs', 'lblOffice'])
            tr(lang, k)
        ];

  static const _billCats = [
    'electricity',
    'rent',
    'society',
    'phone',
    'gas',
    'water',
    'emi',
    'school',
    'other'
  ];

  @override
  void initState() {
    super.initState();
    final b = widget.edit;
    final start = b?.amount ?? widget.amount ?? 0;
    _amount = TextEditingController(text: start == 0 ? '' : qtyText(start));
    if (widget.category != null) {
      _cat = widget.category!;
      _monthly = _cat != 'gas';
      _auto = false;
    }
    _amount.addListener(() { if (mounted) setState(() {}); });
    _name = TextEditingController(text: b?.name ?? '');
    _ref = TextEditingController(text: b?.ref ?? '');
    final t = context.read<AppState>().now();
    if (b == null) _firstDue = RecurringBill(category: _cat, since: ymd(t),
        dueDay: _dueDay, everyDays: _monthly ? 0 : 30).nextDue(t);
    _days = TextEditingController(text: b != null && b.everyDays > 0 ? '${b.everyDays}' : '30');
    if (b != null) {
      _cat = b.category;
      _monthly = b.everyDays == 0;
      if (b.dueDay > 0) _dueDay = b.dueDay;
      _auto = b.autoPay;
      _method = b.method;
      _autoConsent = b.autoPay;
      _firstDue = b.nextDue(context.read<AppState>().now());
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _days.dispose();
    _ref.dispose();
    super.dispose();
  }

  bool _saving = false;

  Future<void> _submit(AppState s) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _save(s);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(s.lang, 'saveRetry'))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save(AppState s) async {
    final every = parseIntAny(_days.text) ?? 0;
    String? problem;
    if (!_monthly && (every < 1 || every > 366)) problem = 'expEveryBad';
    if (_amount.text.trim().isNotEmpty && parseAmount(_amount.text) == null) problem = 'invalidNumber';
    if (_monthly && _auto && (parseAmount(_amount.text) ?? 0) <= 0) problem = 'invalidNumber';
    if (_monthly && _auto && !_autoConsent) problem = 'autoConsent';

    // Two of a kind must be told apart: a name, not one already used.
    final others = _siblings(s);
    final name = _name.text.trim();
    String? taken;
    if (others.isNotEmpty) {
      if (name.isEmpty) problem = 'billNeedName';
      final clash = others.where((o) => o.name.trim().toLowerCase() == name.toLowerCase());
      if (name.isNotEmpty && clash.isNotEmpty) taken = name;
      if (_firstName != null && _firstName!.toLowerCase() == name.toLowerCase()) taken = name;
    }
    if (problem != null || taken != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(taken != null
                ? tr(s.lang, 'billNameTaken').replaceAll('{n}', taken)
                : tr(s.lang, problem!))));
      return;
    }
    // The first one gets its name too ("Electricity" → "Home").
    if (_firstName != null) {
      final first = others.where((o) => o.name.isEmpty).firstOrNull;
      if (first != null) {
        first.name = _firstName!;
        await s.saveBill(first);
      }
    }
    if (_firstDue == null) {
      final preview = RecurringBill(category: _cat, since: ymd(s.now()),
          dueDay: _monthly ? _dueDay : 0, everyDays: _monthly ? 0 : every);
      _firstDue = preview.nextDue(s.now());
    }
    final b = widget.edit == null ? RecurringBill(category: _cat, since: ymd(s.now()))
        : RecurringBill.fromMap(widget.edit!.toMap());
    b
      ..category = _cat
      ..name = _name.text.trim()
      ..amount = parseNum(_amount.text.trim()) ?? 0
      ..dueDay = _monthly ? _dueDay : 0
      ..everyDays = _monthly ? 0 : every
      ..autoPay = _monthly && _auto
      ..method = _method
      ..ref = _ref.text.trim();
    if (widget.edit == null && _firstDue != null) {
      b.since = ymd(_monthly ? _firstDue! : _firstDue!.subtract(Duration(days: every)));
      b.lastPaid = '';
      b.paidDue = '';
    }
    await s.saveBill(b);
    if (!mounted) return;
    showSaved(context, s.lang);
    Navigator.pop(context);
  }

  /// A second bill of a kind: "You already have Electricity. Which one is
  /// this?" with names to tap, and a name for the first one if it has none.
  List<Widget> _nameHelp(AppState s) {
    String l(String k) => tr(s.lang, k);
    final others = _siblings(s);
    if (others.isEmpty) return const [];
    final cat = expenseCat(_cat).name(s.lang);
    final used = {for (final o in others) o.name.trim().toLowerCase()};
    Widget pick(String label, bool on, VoidCallback tap) => ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 16)),
          selected: on,
          showCheckmark: false,
          selectedColor: AppColors.primarySoft,
          side: BorderSide(color: on ? AppColors.primary : AppColors.line, width: on ? 2 : 1),
          onSelected: (_) => tap(),
        );
    final unnamed = others.where((o) => o.name.isEmpty).firstOrNull;
    return [
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.primary, width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l('billWhichOne').replaceAll('{c}', cat),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final x in _labels(s.lang))
              if (!used.contains(x.toLowerCase()))
                pick(x, _name.text.trim() == x, () => setState(() => _name.text = x)),
          ]),
          if (unnamed != null) ...[
            const SizedBox(height: 14),
            Text(l('billFirstIs').replaceAll('{c}', cat),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in _labels(s.lang))
                if (x != _name.text.trim())
                  pick(x, _firstName == x, () => setState(() => _firstName = x)),
              pick(l('leaveIt'), _firstName == null, () => setState(() => _firstName = null)),
            ]),
          ],
        ]),
      ),
    ];
  }

  Future<void> _delete(AppState s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(s.lang, 'expBillDeleteQ')),
        content: Text(tr(s.lang, 'expBillDeleteNote')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warn),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(s.lang, 'delete'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final binId = await s.deleteBill(widget.edit!);
    if (mounted) Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(tr(s.lang, 'movedToBin')),
        duration: const Duration(seconds: 8), // time to notice and undo
        persist: false,
        action: SnackBarAction(label: tr(s.lang, 'undo'), onPressed: () => s.restoreFromBin(binId)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.edit == null ? l('expAddBill') : l('expEditBill')),
        actions: [
          if (widget.edit != null)
            IconButton(
                tooltip: l('delete'),
                icon: Icon(Icons.delete_outline, color: AppColors.warn),
                onPressed: () => _delete(s)),
        ],
      ),
      // Lifted above the keyboard so Save is never hidden under it.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(60),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            onPressed: _saving ? null : () => _submit(s),
            child:
                Text(l(widget.edit != null ? 'save' : _monthly && _auto ? 'enableAuto' : 'createReminder'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SectionLabel(l('expWhichBill')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in _billCats)
                ChoiceChip(
                  label: Text('${expenseCat(k).emoji} ${expenseCat(k).name(s.lang)}',
                      style: const TextStyle(fontSize: 16)),
                  selected: _cat == k,
                  showCheckmark: false,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  selectedColor: AppColors.primarySoft,
                  side: BorderSide(
                      color: _cat == k ? AppColors.primary : AppColors.line,
                      width: _cat == k ? 2 : 1),
                  onSelected: (_) => setState(() {
                    _cat = k;
                    if (k == 'gas') _monthly = false;
                    // A new bill: the usual kind for it (rent writes itself).
                    if (widget.edit == null) {
                      _auto = false;
                    }
                  }),
                ),
            ],
          ),
          ..._nameHelp(s),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            maxLength: 40,
            decoration: InputDecoration(
                // A second bill of a kind needs a name: not "if you want".
                labelText: _siblings(s).isEmpty ? l('expBillName') : l('billNameReq'),
                hintText: l('expBillNameHint'),
                suffixIcon:
                    s.voiceIn ? MicInField(onText: (t) => setState(() => _name.text = t)) : null),
          ),
          TextField(
            controller: _ref,
            // Service and account numbers run to 12+ characters and can
            // carry letters (e.g. BESCOM, MSEDCL, gas consumer IDs).
            maxLength: 20,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: l('billRef'), hintText: l('billRefHint')),
          ),
          const SizedBox(height: 6),
          AmountBox(question: l(_auto ? 'autoAmount' : 'billAmount'), controller: _amount, hint: l('billAmountHint')),
          const SizedBox(height: 18),
          SectionLabel(l('expWhenDue')),
          ListTile(leading: const Icon(Icons.calendar_today_outlined),
            title: Text(l(widget.edit != null ? 'nextDueLabel' : _auto ? 'firstRecording' : 'firstPaymentDue')),
            subtitle: Text(_firstDue == null ? l('chooseDate') : shortDate(s.lang, _firstDue!)),
            onTap: widget.edit != null ? null : () async {
              final t = s.now();
              final picked = await safeDatePicker(context: context, initialDate: _firstDue ?? t,
                  firstDate: DateTime(t.year - 2), lastDate: DateTime(t.year + 5));
              if (picked != null && mounted) setState(() {
                _firstDue = picked;
                _dueDay = picked.day;
              });
            }),

          BigChoice(
            onTap: () async {
              final d =
                  await pickBillDay(context, s.lang, _dueDay, maxDay: 31, titleKey: 'expWhenDue');
              if (d != null) setState(() { _dueDay = d; _monthly = true;
                final t = _firstDue ?? s.now();
                final last = DateTime(t.year,t.month + 1,0).day;
                _firstDue = DateTime(t.year,t.month,d > last ? last : d);
              });
            },
            background: _monthly ? AppColors.primarySoft : null,
            border: _monthly ? AppColors.primary : null,
            child: Text(_fill(l('expMonthlyOn'), {'d': dayNth(s.lang, _dueDay)}),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 10),
          BigChoice(
            onTap: () => setState(() => _monthly = false),
            background: !_monthly ? AppColors.primarySoft : null,
            border: !_monthly ? AppColors.primary : null,
            child: Row(
              children: [
                Text(l('expEvery'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(width: 10),
                SizedBox(
                  width: 70,
                  child: TextField(
                    controller: _days,
                    enabled: !_monthly,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    decoration: const InputDecoration(isDense: true),
                  ),
                ),
                const SizedBox(width: 10),
                Text(l('expDays'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          // Only a monthly bill can write itself (an "every N days" one, like
          // a gas cylinder, is booked when needed).
          if (_monthly) ...[
            const SizedBox(height: 18),
            SectionLabel(l('billKindQ')),
            for (final auto in [false, true]) ...[
              BigChoice(
                onTap: () => setState(() => _auto = auto),
                background: _auto == auto ? AppColors.primarySoft : null,
                border: _auto == auto ? AppColors.primary : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l(auto ? 'billAuto' : 'billRemind'),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(l(auto ? 'billAutoSub' : 'billRemindSub'),
                        style: TextStyle(fontSize: 14, color: AppColors.muted)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_firstDue != null)
              Card(child: Padding(padding: const EdgeInsets.all(16),
                child: Text('${l(_auto ? 'billAuto' : 'billRemind')} · ${shortDate(s.lang, _firstDue!)}\n${rupees(parseAmount(_amount.text) ?? 0)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)))),
            if (_auto)
              CheckboxListTile(value: _autoConsent, title: Text(l('autoConsent')),
                onChanged: (v) => setState(() => _autoConsent = v ?? false)),
            if (_auto)
              PayMethodChips(lang: s.lang, value: _method, onChanged: (m) => setState(() => _method = m)),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────── Payments tab ───────────────────────────────

/// Helpers' bills, monthly bills, and expenses — one tab.
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key, this.initialPart = 0});
  final int initialPart;

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  // Two parts now: helpers, and bills with expenses on one page.
  late int _part = widget.initialPart > 0 ? 1 : 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(
        title:
            Text(l('payments'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        bottom: PreferredSize(
          // Taller with large text, so the tabs aren't cut off.
          preferredSize:
              Size.fromHeight(66 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: AppColors.primary,
                  selectedForegroundColor: Colors.white,
                  backgroundColor: AppColors.card,
                  minimumSize: const Size(0, 46),
                ),
                segments: [
                  ButtonSegment(value: 0, label: Text(l('vendors'))),
                  ButtonSegment(
                      value: 1,
                      label: Text(l('expBillsAndExpenses'), textAlign: TextAlign.center)),
                ],
                selected: {_part},
                onSelectionChanged: (v) => setState(() => _part = v.first),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: _part == 0
          ? null
          : FloatingActionButton.extended(
              heroTag: 'payAdd',
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              onPressed: () => openAddExpense(context),
              icon: const Icon(Icons.add),
              label: Text(l('expAdd'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
      body: IndexedStack(
        index: _part,
        children: const [
          BillsScreen(embedded: true),
          ExpensesList(),
        ],
      ),
    );
  }
}

/// All monthly bills, with paid / due state. Bills of the same kind sit
/// together under a small heading ("⚡ Electricity · 3 bills"), each with its
/// own Paid button; nothing is folded away.
class MonthlyBillsList extends StatelessWidget {
  const MonthlyBillsList({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final plain = s.bills.where((b) => !b.ownScreen).toList();
    // Groups by kind, the group with the soonest bill first.
    final byCat = <String, List<RecurringBill>>{};
    for (final b in [...s.bills.where((b) => !b.ownScreen)]
      ..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today)))) {
      byCat.putIfAbsent(b.category, () => []).add(b);
    }
    final month = ymd(today).substring(0, 7);

    Widget tile(RecurringBill b, bool inGroup) {
      final paid = s.expenses
          .where((e) => e.billId == b.id && e.date.startsWith(month))
          .fold(0.0, (a, e) => a + e.amount);
      final when = [
        b.everyDays > 0
            ? _fill(l('expEveryN'), {'n': '${b.everyDays}'})
            : _fill(l(b.writesItself ? 'autoOnDay' : 'expOnDay'), {'d': dayNth(s.lang, b.dueDay)}),
        if (b.ref.isNotEmpty) b.refText,
      ].join(' · ');
      final d = b.daysLeft(today);
      final payBtn = FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary, foregroundColor: Colors.white),
          onPressed: () => payBillFlow(context, b),
          child: Text(b.partTotal > 0
              ? l('partLeftShort').replaceAll('{x}', rupees(s.billLeft(b)))
              : l('expPaid')));
      Text note(String t, {bool ok = false}) => Text(t,
          style: TextStyle(
              fontSize: 14,
              color: ok ? AppColors.success : AppColors.muted,
              fontWeight: ok ? FontWeight.w700 : FontWeight.w400));
      return ListTile(
        minVerticalPadding: 12,
        contentPadding: EdgeInsets.only(left: inGroup ? 28 : 16, right: 12),
        leading: inGroup
            ? null
            : Text(expenseCat(b.category).emoji, style: const TextStyle(fontSize: 26)),
        title: Text.rich(TextSpan(children: [
          TextSpan(
              text: '${b.title(s.lang)}  ',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          WidgetSpan(alignment: PlaceholderAlignment.middle, child: BillTag(auto: b.writesItself)),
        ])),
        subtitle: Text(when),
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => AddBillScreen(edit: b))),
        // Due now comes first: a payment earlier this month may have been
        // for the last one.
        trailing: b.writesItself
            ? note(paid > 0 ? '✓ ${rupees(paid)}' : _shortDate(s.lang, b.nextDue(today)),
                ok: paid > 0)
            : b.partTotal > 0 || d <= 7
                ? payBtn
                : paid > 0
                    ? note('✓ ${rupees(paid)}', ok: true)
                    : note(_shortDate(s.lang, b.nextDue(today))),
      );
    }

    final rows = <Widget>[];
    for (final e in byCat.entries) {
      if (rows.isNotEmpty) rows.add(Divider(height: 1, color: AppColors.divider));
      final group = e.value.length > 1;
      if (group) {
        final c = expenseCat(e.key);
        final total = e.value.fold(0.0, (a, b) => a + b.amount);
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(children: [
            Text(c.emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  '${c.name(s.lang)} · ${_fill(l('billsCount'), {'n': '${e.value.length}'})}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            if (total > 0)
              Flexible(
                child: Text(_fill(l('billsGroupDue'), {'x': rupees(total)}),
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ),
          ]),
        ));
      }
      for (final b in e.value) {
        rows.add(tile(b, group));
      }
    }
    // A section of the Bills & expenses page.
    return plain.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l('expNoBills'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
          )
        : Material(
            color: AppColors.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18), side: BorderSide(color: AppColors.border)),
            child: Column(children: rows),
          );
  }
}

/// This month's expenses, grouped by day, with month arrows.
class ExpensesList extends StatefulWidget {
  const ExpensesList({super.key});

  @override
  State<ExpensesList> createState() => _ExpensesListState();
}

class _ExpensesListState extends State<ExpensesList> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = context.read<AppState>().now();
    _month = DateTime(now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final now = s.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final key = ymd(_month).substring(0, 7);
    final list = s.expenses.where((e) => e.date.startsWith(key)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final total = expenseSpend(s.expenses, _month); // card repayments aren't spending again
    final byDay = <String, List<Expense>>{};
    for (final e in list) {
      byDay.putIfAbsent(e.date, () => []).add(e);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
      children: [
        Row(
          children: [
            IconButton(
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: Text('${monthNames[s.lang]![_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            IconButton(
                onPressed: isCurrent
                    ? null
                    : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                icon: const Icon(Icons.chevron_right)),
          ],
        ),
        // The whole month, as in Reports: helpers and groceries are spent
        // too, though they're kept in their own places.
        Builder(builder: (_) {
          final all = s.totalSpend(_month);
          final groceries = grocerySpend(s.groceries, _month);
          final helpers = roundRupees(all - groceries - total);
          const white = TextStyle(color: Colors.white, fontSize: 13);
          return HeroCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l('spentSoFar').toUpperCase(),
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700)),
                Text(rupees(all.roundToDouble()),
                    style: const TextStyle(
                        color: Colors.white,
                        fontFamily: amountFont,
                        fontSize: 28,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 14, runSpacing: 4, children: [
                  Text('👥 ${l('splitHelpers')} ${rupees(helpers.roundToDouble())}', style: white),
                  Text('🛒 ${l('splitGroceries')} ${rupees(groceries.roundToDouble())}', style: white),
                  Text('🧾 ${l('splitOther')} ${rupees(total.roundToDouble())}', style: white),
                ]),
              ],
            ),
          );
        }),
        // This month: the rule, cards and loans, and the bills, then what
        // was spent (as in the mockup: one page).
        if (isCurrent) ...[
          const SizedBox(height: 12),
          const BillRule(),
          const SizedBox(height: 12),
          const CardsLoansTiles(),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: SectionLabel(l('expMonthlyBills'))),
            TextButton.icon(
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AddBillScreen())),
              icon: const Icon(Icons.add),
              label: Text(l('expAddBill')),
            ),
          ]),
          const MonthlyBillsList(),
          const SizedBox(height: 16),
          SectionLabel(l('expenses')),
        ],
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(l('expNone'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: AppColors.muted)),
          )
        else
          Material(
              color: AppColors.card,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: AppColors.border)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final day in byDay.keys) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 2),
                        child: Text(
                            (day == ymd(now)
                                    ? '${l('today')} · ${_shortDate(s.lang, DateTime.parse(day))}'
                                    : _shortDate(s.lang, DateTime.parse(day)))
                                .toUpperCase(),
                            style: TextStyle(
                                fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w700)),
                      ),
                      for (final e in byDay[day]!)
                        InkWell(
                          onTap: () => openAddExpense(context, edit: e),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Text(expenseCat(e.category).emoji,
                                    style: const TextStyle(fontSize: 24)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(expenseCat(e.category).name(s.lang),
                                          style: const TextStyle(
                                              fontSize: 16, fontWeight: FontWeight.w600)),
                                      Text(
                                          [
                                            if (e.note.isNotEmpty) e.note,
                                            payMethodLabel(s.lang, e.method, emoji: false),
                                            if (e.billId != null) l('billMark'),
                                            if (e.repeatId != null) '🔁',
                                          ].join(' · '),
                                          style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                    ],
                                  ),
                                ),
                                Text(rupees(e.amount),
                                    style: const TextStyle(
                                        fontFamily: amountFont,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              )),
      ],
    );
  }
}

/// Two tiles: Credit cards (what to pay) and EMIs and loans (a month).
class CardsLoansTiles extends StatelessWidget {
  const CardsLoansTiles({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final cards = s.cards;
    final toPay = cards.fold(0.0, (a, b) => a + s.cardNow(b).left);
    final running = [...s.loans, ...s.cardEmis].where((b) => !s.loanDone(b)).toList();
    final monthly = running.fold(0.0, (a, b) => a + b.amount);
    Widget tile(String emoji, String title, String sub, Widget page) => Expanded(
          child: Material(
            color: AppColors.card,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18), side: BorderSide(color: AppColors.border)),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(emoji, style: const TextStyle(fontSize: 24)),
                  const SizedBox(height: 4),
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  Text(sub, style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                ]),
              ),
            ),
          ),
        );
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tile(
            '💳',
            l('cardsTitle'),
            cards.isEmpty
                ? l('cardsTileNone')
                : _fill(l(cards.length == 1 ? 'cardsTileOne' : 'cardsTile'), {'n': '${cards.length}', 'x': rupees(toPay)}),
            const CardsScreen()),
        const SizedBox(width: 10),
        tile(
            '🏦',
            l('loansTitle'),
            running.isEmpty
                ? l('loansTileNone')
                : _fill(l('loansTile'), {'n': '${running.length}', 'x': rupees(monthly)}),
            const LoansScreen()),
      ]),
    );
  }
}

/// "Bills remind you… Paying a bill writes the expense for you."
class BillRule extends StatelessWidget {
  const BillRule({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(tr(s.lang, 'billRule'),
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.ink)),
    );
  }
}

/// "Writes itself" / "Reminds me".
class BillTag extends StatelessWidget {
  const BillTag({super.key, required this.auto});
  final bool auto;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: auto ? AppColors.successSoft : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(tr(s.lang, auto ? 'tagAuto' : 'tagRemind'),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: auto ? AppColors.success : AppColors.primary)),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote({required this.emoji, required this.text});
  final String emoji;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 48)),
              const SizedBox(height: 12),
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, color: AppColors.muted)),
            ],
          ),
        ),
      );
}
