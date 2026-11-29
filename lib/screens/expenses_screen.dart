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
import '../models.dart' show ymd;
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import '../voice_parse.dart' show parseNumber;
import 'bills_screen.dart';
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
  final r = await showModalBottomSheet<({double paid, double total})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PayBillSheet(bill: b),
  );
  if (r == null || r.paid <= 0 || !context.mounted) return;
  final e = await s.payBill(b, r.paid, billTotal: r.total);
  if (!context.mounted) return;
  final left = s.billLeft(b);
  showSaved(context, s.lang,
      text: left > 0
          ? _fill(tr(s.lang, 'partSaved'), {'x': rupees(r.paid), 'y': rupees(left)})
          : _fill(tr(s.lang, 'expBillPaid'), {'x': rupees(r.paid)}),
      onUndo: () => s.undoPayBill(b, e));
}

/// "Paid all" or "Paid part" for a monthly bill. For a bill already paid
/// in part, just how much more was paid.
class _PayBillSheet extends StatefulWidget {
  const _PayBillSheet({required this.bill});
  final RecurringBill bill;

  @override
  State<_PayBillSheet> createState() => _PayBillSheetState();
}

class _PayBillSheetState extends State<_PayBillSheet> {
  late final TextEditingController _total;
  late final TextEditingController _now;
  bool _part = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final b = widget.bill;
    final usual = b.partTotal > 0 ? b.partTotal : b.amount;
    _total = TextEditingController(text: usual > 0 ? qtyText(usual) : '');
    _now = TextEditingController(text: b.partTotal > 0 ? qtyText(s.billLeft(b)) : '');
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

    ({double paid, double total})? result() {
      final total = parseAmount(_total.text);
      if (total == null || total <= 0) return null;
      if (!inParts && !_part) return (paid: total, total: total);
      final now = parseAmount(_now.text);
      if (now == null || now <= 0) return null;
      return (paid: now, total: total);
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
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${expenseCat(b.category).emoji} ${b.title(s.lang)}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                if (inParts) ...[
                  Text(_fill(l('partSoFar'), {'x': rupees(paidSoFar), 'y': rupees(b.partTotal)}),
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                  const SizedBox(height: 10),
                  AmountBox(question: l('partHowMuchNow'), controller: _now),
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
                  ],
                ],
                if ((inParts || _part) && r != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: Text(l('partLeft'), style: const TextStyle(fontSize: 16))),
                    Text(left > 0.005 ? rupees(roundRupees(left)) : '✓',
                        style: TextStyle(
                            fontFamily: amountFont,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: left > 0.005 ? AppColors.warn : AppColors.success)),
                  ]),
                ],
                const SizedBox(height: 18),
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
            onPressed: () => showAddSheet(context),
            child: FittedBox(
                fit: BoxFit.scaleDown, child: Text('＋ ${l('addAny')}', style: text, maxLines: 1)),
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
          onPressed: () => openAddExpense(context),
          child: Text('＋  ${tr(s.lang, 'expWrite')}',
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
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

  /// "Same every month" (school van, tea money): written on the 1st.
  late bool _repeat =
      widget.edit?.repeatId != null && context.read<AppState>().repeatOf(widget.edit!) != null;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    final s = context.read<AppState>();
    _amount = TextEditingController(text: e == null ? '' : qtyText(e.amount));
    _note = TextEditingController(text: e?.note ?? '');
    _cat = e?.category;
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
    final shot = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 85);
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
    final now = s.now();
    final d = await showDatePicker(
        context: context, initialDate: _date, firstDate: DateTime(now.year - 2), lastDate: now);
    if (d != null) setState(() => _date = d);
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
    final rep = s.repeatOf(e);
    if (_repeat && rep == null) {
      await s.startRepeat(e);
    } else if (!_repeat && rep != null) {
      await s.stopRepeat(rep.id!);
    } else if (rep != null) {
      // Keep the next months the same as this one.
      rep
        ..amount = e.amount
        ..category = e.category
        ..note = e.note
        ..method = e.method;
      await s.saveRepeatChanges(rep);
    }
    if (!mounted) return;
    showSaved(context, s.lang,
        text: _fill(tr(s.lang, 'expSaved'),
            {'x': rupees(e.amount), 'c': expenseCat(e.category).name(s.lang)}));
    Navigator.pop(context);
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

    return Scaffold(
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
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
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
            SectionLabel(l('expWhatFor')),
            if (_catMissing)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(l('expPickCat'), style: TextStyle(color: AppColors.warn)),
              ),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              // Taller tiles with large text, so two-line names fit.
              childAspectRatio: 0.82 / MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
              children: [
                for (final c in expenseCats)
                  Material(
                    color: _cat == c.key ? AppColors.primarySoft : AppColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                          color: _cat == c.key ? AppColors.primary : AppColors.border,
                          width: _cat == c.key ? 2 : 1),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() {
                        _cat = c.key;
                        _catMissing = false;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(c.emoji, style: const TextStyle(fontSize: 28)),
                            const SizedBox(height: 4),
                            Text(c.name(s.lang),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: _cat == c.key ? FontWeight.w700 : FontWeight.w500)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                chip('💵 ${l('expCash')}', _method == 'cash',
                    () => setState(() => _method = 'cash')),
                chip('📱 UPI', _method == 'upi', () => setState(() => _method = 'upi')),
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
            const SizedBox(height: 4),
            Material(
              color: AppColors.card,
              elevation: AppColors.dark ? 0 : 2,
              shadowColor: const Color(0x55502D0A),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: AppColors.dark ? BorderSide(color: AppColors.border) : BorderSide.none),
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                secondary: const Text('🔁', style: TextStyle(fontSize: 22)),
                title:
                    Text(l('repeatMonthly'), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(l('repeatMonthlySub')),
                value: _repeat,
                onChanged: (v) => setState(() => _repeat = v),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────── Add bill ───────────────────────────────

class AddBillScreen extends StatefulWidget {
  const AddBillScreen({super.key, this.edit});
  final RecurringBill? edit;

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
    _amount = TextEditingController(text: b == null || b.amount == 0 ? '' : qtyText(b.amount));
    _name = TextEditingController(text: b?.name ?? '');
    _days = TextEditingController(text: b != null && b.everyDays > 0 ? '${b.everyDays}' : '45');
    if (b != null) {
      _cat = b.category;
      _monthly = b.everyDays == 0;
      if (b.dueDay > 0) _dueDay = b.dueDay;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    final every = int.tryParse(parseNum(_days.text.trim())?.round().toString() ?? '') ?? 0;
    String? problem;
    if (!_monthly && (every < 1 || every > 366)) problem = 'expEveryBad';
    if (amountError(s.lang, _amount.text) != null) problem = 'tooBig';
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(s.lang, problem))));
      return;
    }
    final b = widget.edit ?? RecurringBill(category: _cat, since: ymd(s.now()));
    b
      ..category = _cat
      ..name = _name.text.trim()
      ..amount = parseNum(_amount.text.trim()) ?? 0
      ..dueDay = _monthly ? _dueDay : 0
      ..everyDays = _monthly ? 0 : every;
    await s.saveBill(b);
    if (!mounted) return;
    showSaved(context, s.lang);
    Navigator.pop(context);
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
    if (yes != true) return;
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
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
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
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            maxLength: 40,
            decoration: InputDecoration(
                labelText: l('expBillName'),
                hintText: l('expBillNameHint'),
                suffixIcon:
                    s.voiceIn ? MicInField(onText: (t) => setState(() => _name.text = t)) : null),
          ),
          const SizedBox(height: 14),
          AmountBox(question: l('expUsual'), controller: _amount, hint: l('expUsualHint')),
          const SizedBox(height: 18),
          SectionLabel(l('expWhenDue')),
          BigChoice(
            onTap: () async {
              setState(() => _monthly = true);
              final d =
                  await pickBillDay(context, s.lang, _dueDay, maxDay: 31, titleKey: 'expWhenDue');
              if (d != null) setState(() => _dueDay = d);
            },
            background: _monthly ? AppColors.primarySoft : null,
            border: _monthly ? AppColors.primary : null,
            child: Text(_fill(l('expMonthlyOn'), {'d': '$_dueDay'}),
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
  late int _part = widget.initialPart;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(
        title:
            Text(l('payments'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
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
                      value: 1, label: Text(l('expMonthlyBills'), textAlign: TextAlign.center)),
                  ButtonSegment(value: 2, label: Text(l('expenses'))),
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
              backgroundColor: _part == 1 ? AppColors.primary : AppColors.success,
              foregroundColor: Colors.white,
              onPressed: () => _part == 1
                  ? Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const AddBillScreen()))
                  : openAddExpense(context),
              icon: const Icon(Icons.add),
              label: Text(l(_part == 1 ? 'expAddBill' : 'expAdd'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
      body: IndexedStack(
        index: _part,
        children: const [
          BillsScreen(embedded: true),
          MonthlyBillsList(),
          ExpensesList(),
        ],
      ),
    );
  }
}

/// All monthly bills, with paid / due state.
class MonthlyBillsList extends StatelessWidget {
  const MonthlyBillsList({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final bills = [...s.bills]..sort((a, b) => a.daysLeft(today).compareTo(b.daysLeft(today)));
    if (bills.isEmpty) {
      return _EmptyNote(emoji: '⚡', text: l('expNoBills'));
    }
    final month = ymd(today).substring(0, 7);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      children: [
        Material(
          color: AppColors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18), side: BorderSide(color: AppColors.border)),
          child: Column(
            children: [
              for (final b in bills) ...[
                if (b != bills.first) Divider(height: 1, color: AppColors.divider),
                Builder(builder: (_) {
                  final paid = s.expenses
                      .where((e) => e.billId == b.id && e.date.startsWith(month))
                      .fold(0.0, (a, e) => a + e.amount);
                  final when = b.everyDays > 0
                      ? _fill(l('expEveryN'), {'n': '${b.everyDays}'})
                      : _fill(l('expOnDay'), {'d': '${b.dueDay}'});
                  final d = b.daysLeft(today);
                  return ListTile(
                    minVerticalPadding: 12,
                    leading:
                        Text(expenseCat(b.category).emoji, style: const TextStyle(fontSize: 26)),
                    title: Text(b.title(s.lang),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    subtitle: Text(when),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => AddBillScreen(edit: b))),
                    trailing: b.partTotal > 0
                        ? FilledButton(
                            style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                            onPressed: () => payBillFlow(context, b),
                            child:
                                Text(l('partLeftShort').replaceAll('{x}', rupees(s.billLeft(b)))))
                        : paid > 0 && b.everyDays == 0
                            ? Text('✓ ${rupees(paid)}',
                                style: TextStyle(
                                    fontSize: 14,
                                    color: AppColors.success,
                                    fontWeight: FontWeight.w700))
                            : d <= 7
                                ? FilledButton(
                                    style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white),
                                    onPressed: () => payBillFlow(context, b),
                                    child: Text(l('expPaid')))
                                : Text(_shortDate(s.lang, b.nextDue(today)),
                                    style: TextStyle(fontSize: 14, color: AppColors.muted)),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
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
    final total = list.fold(0.0, (a, e) => a + e.amount);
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
        HeroCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Expanded(
                child: Text(l('expenses').toUpperCase(),
                    style: TextStyle(
                        color: AppColors.gold,
                        fontSize: 12,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700)),
              ),
              Text(rupees(total),
                  style: const TextStyle(
                      color: Colors.white,
                      fontFamily: amountFont,
                      fontSize: 26,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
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
                                            e.method == 'upi' ? 'UPI' : l('expCash'),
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
