import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../upi.dart';
import 'package:url_launcher/url_launcher.dart';
import 'bill_card.dart' show billRows;
import 'bill_screen.dart' show billTitle, datesText, whatsappNumber;
import 'brand_card.dart';
import 'signature_screen.dart';
import 'widgets.dart';
import '../numbers.dart';

/// "డబ్బులు ఇచ్చాను" (I paid): the ONE way to record money given to a
/// helper, whether before the month ends (advance), at month end, or on the
/// spot. Balances carry from bill to bill, so the app works out the rest.
class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.vendorId, this.periodMonth});
  final int vendorId;

  /// The bill the money is for; the running bill when null.
  final DateTime? periodMonth;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  String _step = 'choose'; // choose → other → confirm → done
  final _amount = TextEditingController();
  Payment? _saved;
  bool _saving = false;
  DateTime? _paidOn;
  String _method = 'cash';

  /// The helper's signature for this payment, once taken.
  File? _signature;
  double _left = 0;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _value => parseAmount(_amount.text.trim()) ?? 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final matches = s.vendors.where((x) => x.id == widget.vendorId);
    if (matches.isEmpty) return const Scaffold();
    final v = matches.first;
    final name = v.whoIn(s.lang);
    // Opened for a particular bill (the "earlier bill not paid" reminder):
    // what that bill and the ones before it still owe, not the month that is
    // still running.
    final pm = widget.periodMonth;
    final owed =
        pm == null ? s.outstandingFor(v) : s.previousBalanceFor(v, DateTime(pm.year, pm.month + 1));

    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(t,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.5)),
        );
    ButtonStyle bigGreen() => FilledButton.styleFrom(
        backgroundColor: AppColors.success,
        foregroundColor: AppColors.onStrong,
        minimumSize: const Size.fromHeight(64));

    final sentence = (_paidOn == null ? l('paySentence') : l('gaveOn'))
        .replaceAll('{d}', shortDate(s.lang, _paidOn ?? s.now()))
        .replaceAll('{name}', name).replaceAll('{x}', rupees(_value));
    Widget body;
    Future<void> record({String note = ''}) async {
      if (_saving) return;
      setState(() => _saving = true);
      try {
        final how = note.isNotEmpty ? note : (_method == 'cash' ? '' : payMethodLabel(s.lang, _method, emoji: false));
        final p = await s.recordPaid(v, _value, periodMonth: widget.periodMonth, paidOn: _paidOn, note: how);
        if (!mounted) return;
        setState(() {
          _saved = p;
          _left = s.outstandingFor(s.vendors.firstWhere((x) => x.id == v.id));
          _step = 'done';
        });
        s.say(sentence.split('\n').first);
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }

    switch (_step) {
      case 'choose':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title(l('payHowMuch')),
            if (owed > 0) ...[
              BigChoice(
                background: AppColors.successSoft,
                border: AppColors.success,
                borderWidth: 3,
                onTap: () => setState(() {
                  _amount.text = qtyText(owed);
                  _step = 'confirm';
                }),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Mid-month a salary is only part earned: say so, or ₹774
                    // looks like the whole month's pay.
                    Text(
                        pm == null && v.kind == VendorKind.staff
                            ? l('payEarnedSoFar').replaceAll('{d}', shortDate(s.lang, s.now()))
                            : l('payFull'),
                        style: TextStyle(fontSize: 18, color: AppColors.success)),
                    Text(rupees(owed),
                        style: TextStyle(
                            fontFamily: amountFont,
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  backgroundColor: AppColors.card,
                  side: BorderSide(color: AppColors.line, width: 2)),
              onPressed: () => setState(() {
                _amount.clear();
                _step = 'other';
              }),
              child: Text(owed > 0 ? l('payOther') : l('payAmount'),
                  style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(height: 16),
            Text(l('payHint'), style: TextStyle(fontSize: 15, color: AppColors.muted, height: 1.6)),
          ],
        );
      case 'other':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title(l('payHowMuch')),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(
                  fontFamily: amountFont, fontSize: 36, fontWeight: FontWeight.w700),
              decoration:
                  InputDecoration(prefixText: '₹ ', errorText: amountError(s.lang, _amount.text)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: bigGreen(),
              onPressed: _value <= 0 ? null : () => setState(() => _step = 'confirm'),
              child: Text(l('next'), style: const TextStyle(fontSize: 20)),
            ),
          ],
        );
      case 'confirm':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: AppColors.dark ? Border.all(color: AppColors.border) : null,
                boxShadow: AppDecor.shadow,
              ),
              child: Text(
                  sentence,
                  style: const TextStyle(fontSize: 22, height: 1.6)),
            ),
            // Less than owed: show what is still left before saving.
            if (owed > 0 && owed - _value > 0.5) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: AppColors.primarySoft, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Expanded(child: Text(l('leftAfterThis'), style: const TextStyle(fontSize: 16))),
                  Text(rupees((owed - _value).roundToDouble()),
                      style: TextStyle(
                          fontFamily: amountFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.warnText)),
                ]),
              ),
            ],
            // More than earned so far: say plainly that it is an advance.
            if (_value - (owed > 0 ? owed : 0) > 0.5) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: AppColors.warnSoft, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Icon(Icons.info_outline, color: AppColors.warnText),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        l('advanceWarn')
                            .replaceAll('{x}', rupees((_value - (owed > 0 ? owed : 0)).roundToDouble())),
                        style: TextStyle(fontSize: 15, color: AppColors.warnText, height: 1.4)),
                  ),
                ]),
              ),
            ],
            const SizedBox(height: 16),
            Text(l('howPaid'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            PayMethodChips(lang: s.lang, value: _method, onChanged: (m) {
              FocusManager.instance.primaryFocus?.unfocus();
              setState(() => _method = m);
            }),
            const SizedBox(height: 4),
            PayDateTile(
                lang: s.lang,
                date: _paidOn ?? s.now(),
                today: s.now(),
                onChanged: (d) => setState(() => _paidOn = d)),
            const SizedBox(height: 8),
            // UPI chosen, paying now, and a UPI ID saved: open GPay / PhonePe.
            if (_method == 'upi' && isValidUpiId(v.upiId) && (_paidOn == null || ymd(_paidOn!) == ymd(s.now()))) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary, minimumSize: const Size.fromHeight(64)),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  var ok = false;
                  try {
                    ok = await launchUrl(
                        upiPayUri(upiId: v.upiId, name: name, amount: _value, note: 'Homeroll'),
                        mode: LaunchMode.externalApplication);
                  } catch (_) {}
                  if (!ok) {
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(l('noUpiApp'))));
                    return;
                  }
                  if (!context.mounted) return;
                  // UPI apps don't reliably tell us: ask.
                  final paid = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      content: Text('${l('didYouPay')}\n${rupees(_value)} → $name',
                          style: const TextStyle(fontSize: 18)),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, false), child: Text(l('notYet'))),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true), child: Text(l('yesPaid'))),
                      ],
                    ),
                  );
                  if (paid == true) await record(note: 'UPI');
                },
                icon: const Icon(Icons.qr_code_2, size: 28),
                label: Text(l('payByUpiApp'), style: const TextStyle(fontSize: 19)),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton(
              style: bigGreen(),
              onPressed: _saving ? null : () => record(),
              child: Text(
                  _method == 'upi' && isValidUpiId(v.upiId) && (_paidOn == null || ymd(_paidOn!) == ymd(s.now()))
                      ? l('alreadyPaidSave')
                      : l('yesSave'),
                  style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () => setState(() => _step = 'choose'),
                  child: Text(l('changeAmount'), textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () => Navigator.pop(context, 'someoneElse'),
                  child: Text(l('someoneElse'), textAlign: TextAlign.center),
                ),
              ),
            ]),
          ],
        );
      default: // done
        body = Column(
          children: [
            const SizedBox(height: 24),
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: AppColors.successSoft, shape: BoxShape.circle),
              child: Icon(Icons.check, size: 56, color: AppColors.success),
            ),
            const SizedBox(height: 14),
            Text(l('saved'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
                _left > 0
                    ? l('payLeft').replaceAll('{x}', rupees(_left))
                    : _left < 0
                        ? l('payExtra').replaceAll('{x}', rupees(-_left))
                        : l('payAllDone'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, height: 1.6)),
            const SizedBox(height: 24),
            // The receipt (the same card that is sent).
            Center(
              child: FittedBox(
                child: RepaintBoundary(key: _receiptKey, child: _receipt(s, v, name)),
              ),
            ),
            const SizedBox(height: 16),
            // Cash: the helper can sign to confirm (shown on the receipt).
            if (_saved?.id != null && _signature == null) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: () async {
                  final ok = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                          builder: (_) => SignatureScreen(
                              paymentId: _saved!.id!, who: name, amount: rupees(_value))));
                  if (ok == true) {
                    final f = await existingSignature(_saved!.id!);
                    if (mounted) setState(() => _signature = f);
                  }
                },
                icon: const Icon(Icons.draw_outlined),
                label: Text(l('signGet'), style: const TextStyle(fontSize: 17)),
              ),
              const SizedBox(height: 10),
            ],
            // Send it: straight to the helper's chat when we have their number.
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.whatsapp,
                  foregroundColor: AppColors.onStrong,
                  minimumSize: const Size.fromHeight(64)),
              onPressed: () => _sendReceipt(s, v, name),
              icon: const Icon(Icons.send),
              label: Text(l(whatsappNumber(v.phone) != null ? 'sendReceipt' : 'shareReceipt'),
                  style: const TextStyle(fontSize: 19)),
            ),
            const SizedBox(height: 10),
            // Month end: straight on to the next helper still owed.
            Builder(builder: (context) {
              final next = s.vendors
                  .where((x) => x.id != v.id && s.outstandingFor(x) > 0.5)
                  .firstOrNull;
              if (next == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () => Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (_) => PayScreen(vendorId: next.id!))),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(
                      l('payNext')
                          .replaceAll('{name}', next.whoIn(s.lang))
                          .replaceAll('{x}', rupees(s.outstandingFor(next).roundToDouble())),
                      style: const TextStyle(fontSize: 17)),
                ),
              );
            }),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(220, 60)),
              onPressed: () => Navigator.pop(context),
              child: Text(l('done')),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () async {
                final sure = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(l('removePaymentQ')),
                    content: Text('${rupees(_value)} → $name'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('remove'))),
                    ],
                  ),
                );
                if (sure != true) return;
                if (_saved != null) await s.deletePayment(_saved!);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(l('mistakeRemove'), style: const TextStyle(fontSize: 17)),
            ),
            Text(l('editLaterHint'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
        );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l('payTitle').replaceAll('{name}', name))),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [body]),
        ),
      ),
    );
  }

  final _receiptKey = GlobalKey();

  /// The receipt as the app's branded card, straight to the helper's chat.
  Future<void> _sendReceipt(AppState s, Vendor v, String name) async {
    String l(String k) => tr(s.lang, k);
    final caption = l('receiptText')
        .replaceAll('{name}', name)
        .replaceAll('{d}', shortDate(s.lang, DateTime.parse(_saved!.date)))
        .replaceAll('{x}', rupees(_value))
        .replaceAll('{left}', rupees(_left > 0 ? _left : 0));
    try {
      await sendCard(_receiptKey,
          fileName: 'receipt_${v.id}_${_saved!.date}',
          caption: caption,
          number: whatsappNumber(v.phone));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l('shareFailed'))));
    }
  }

  /// The receipt card (also what is sent).
  Widget _receipt(AppState s, Vendor v, String name) {
    String l(String k) => tr(s.lang, k);
    final lang = s.lang;
    final pm = widget.periodMonth ?? s.currentPeriodMonth(v);
    final bill = s.billFor(v, pm);
    final previous = s.previousBalanceFor(v, pm);
    TextStyle t(double size,
            {FontWeight w = FontWeight.w400, Color c = LightColors.ink, String? f}) =>
        BrandCard.text(lang, size, w: w, c: c, f: f);
    Widget row(String a, String b, {Color c = LightColors.ink}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration:
              const BoxDecoration(border: Border(bottom: BorderSide(color: LightColors.divider))),
          child: Row(children: [
            Expanded(child: Text(a, style: t(14))),
            Text(b, style: t(14, w: FontWeight.w600, f: amountFont, c: c)),
          ]),
        );
    return BrandCard(
      lang: lang,
      emoji: '🧾',
      title: l('receiptTitle'),
      subtitle:
          '${v.fullName(lang)} · ${l('paidOnDate').replaceAll('{d}', shortDate(lang, DateTime.parse(_saved!.date)))}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: LightColors.cream,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l('receiptGiven'), style: t(13, c: LightColors.muted)),
                      Text(rupees(_value),
                          style: t(34, w: FontWeight.w700, f: amountFont, c: LightColors.success)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    border: Border.all(color: _left > 0.5 ? LightColors.warn : LightColors.success, width: 2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_left > 0.5 ? l('partPaidBadge') : '${l('paid')} ✓',
                      style: t(14, w: FontWeight.w700, c: _left > 0.5 ? LightColors.warn : LightColors.success)),
                ),
              ],
            ),
          ),
          // The whole bill this payment is for: litres × rate, days not
          // come, salary and leaves, bonuses, earlier balance.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                    '${l('bill')[0].toUpperCase()}${l('bill').substring(1)} · ${billTitle(bill, lang)}',
                    style: t(13, w: FontWeight.w700, c: LightColors.muted)),
                for (final r in billRows(bill, lang, previous: previous))
                  row(r.label, r.value,
                      c: r.tone < 0
                          ? LightColors.warn
                          : r.tone > 0
                              ? LightColors.success
                              : LightColors.ink),
                if (bill.vendor.kind == VendorKind.delivery && bill.skippedDates.isNotEmpty)
                  row('${l('skippedOn')}: ${datesText(bill, lang, bill.skippedDates)}', ''),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: Column(children: [
              row(l('receiptTo'), name),
              if (_saved?.note.isNotEmpty ?? false) row(l('receiptHow'), _saved!.note),
              if (_left > 0)
                row(l('billLeft'), rupees(_left), c: LightColors.warn)
              else if (_left < 0)
                row(l('receiptExtra'), rupees(-_left), c: LightColors.success)
              else
                row(l('billLeft'), rupees(0), c: LightColors.success),
            ]),
          ),
          if (_signature != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l('signedBy').replaceAll('{name}', name),
                      style: t(12, c: LightColors.muted)),
                  const SizedBox(height: 4),
                  Container(
                    height: 70,
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: LightColors.border)),
                    ),
                    child: Image.file(_signature!,
                        fit: BoxFit.contain, alignment: Alignment.centerLeft),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Month end: every helper still owed, ticked with the full amount; change
/// any amount, untick anyone not paid today, one Save for all.
class PayAllScreen extends StatefulWidget {
  const PayAllScreen({super.key});

  @override
  State<PayAllScreen> createState() => _PayAllScreenState();
}

class _PayAllScreenState extends State<PayAllScreen> {
  late final List<Vendor> _owed;
  final Map<int, bool> _on = {};
  final Map<int, TextEditingController> _amt = {};
  String _method = 'cash';
  DateTime? _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _owed = s.vendors.where((v) => s.outstandingFor(v) > 0.5).toList();
    for (final v in _owed) {
      _on[v.id!] = true;
      _amt[v.id!] = TextEditingController(text: qtyText(s.outstandingFor(v).roundToDouble()));
    }
  }

  @override
  void dispose() {
    for (final c in _amt.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _amountOf(Vendor v) => parseAmount(_amt[v.id!]!.text.trim()) ?? 0;

  /// A ticked helper's amount that can't be paid: empty, 0, minus, words or
  /// too big. Shown under the box, and Save waits for it.
  String? _amountError(Vendor v, String lang) {
    if (!_on[v.id!]!) return null;
    final text = _amt[v.id!]!.text.trim();
    final n = parseNum(text);
    if (n == null || n <= 0) return tr(lang, 'invalidNumber');
    if (n > maxAmount) return tr(lang, 'tooBig');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final picked = _owed.where((v) => _on[v.id!]! && _amountOf(v) > 0).toList();
    final anyBad = _owed.any((v) => _amountError(v, s.lang) != null);
    final total = picked.fold(0.0, (a, v) => a + _amountOf(v));
    return Scaffold(
      appBar: AppBar(title: Text(l('payAllTitle'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(context).bottom * 0),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: AppColors.onStrong,
                    minimumSize: const Size.fromHeight(60)),
                onPressed: picked.isEmpty || anyBad || _saving ? null : () => _save(s, picked),
                child: Text(
                    l('payAllSave')
                        .replaceAll('{n}', '${picked.length}')
                        .replaceAll('{x}', rupees(total)),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Text(l('payAllSub'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
            const SizedBox(height: 10),
            for (final v in _owed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
                  child: Row(children: [
                    Checkbox(
                        value: _on[v.id!],
                        onChanged: (x) => setState(() => _on[v.id!] = x ?? false)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(v.fullName(s.lang),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        Text(l('owedX').replaceAll('{x}', rupees(s.outstandingFor(v).roundToDouble())),
                            style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ]),
                    ),
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: _amt[v.id!],
                        enabled: _on[v.id!],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                            fontFamily: amountFont, fontSize: 18, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                            prefixText: '₹ ', isDense: true, errorText: _amountError(v, s.lang)),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ]),
                ),
              ),
            const SizedBox(height: 14),
            Text(l('howPaid'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            PayMethodChips(lang: s.lang, value: _method, onChanged: (m) {
              FocusManager.instance.primaryFocus?.unfocus();
              setState(() => _method = m);
            }),
            PayDateTile(
                lang: s.lang,
                date: _date ?? s.now(),
                today: s.now(),
                onChanged: (d) => setState(() => _date = d)),
          ]),
        ),
      ),
    );
  }

  Future<void> _save(AppState s, List<Vendor> picked) async {
    setState(() => _saving = true);
    final how = _method == 'cash' ? '' : payMethodLabel(s.lang, _method, emoji: false);
    final done = <Payment>[];
    try {
      for (final v in picked) {
        done.add(await s.recordPaid(v, _amountOf(v), paidOn: _date, note: how));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    final total = done.fold(0.0, (a, p) => a + p.amount);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: Text(tr(s.lang, 'payAllSavedN')
          .replaceAll('{n}', '${done.length}')
          .replaceAll('{x}', rupees(total))),
      action: SnackBarAction(
          label: tr(s.lang, 'undo'),
          onPressed: () async {
            for (final p in done) {
              await s.deletePayment(p, toBin: false);
            }
          }),
    ));
  }
}
