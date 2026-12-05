import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'widgets.dart';
import '../numbers.dart';

/// Change a helper's rate (or salary / fixed amount) on ONE screen:
/// the amount (with − / +), from when (today is already chosen), Save.
/// A first price needs no "from when": it covers every day.
class RateChangeScreen extends StatefulWidget {
  const RateChangeScreen({super.key, required this.vendorId, this.proposed});
  final double? proposed;
  final int vendorId;

  @override
  State<RateChangeScreen> createState() => _RateChangeScreenState();
}

class _RateChangeScreenState extends State<RateChangeScreen> {
  final _amount = TextEditingController();
  DateTime? _from; // null = today

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final v = s.vendors.where((x) => x.id == widget.vendorId).firstOrNull;
    if (v == null) return;
    final p = widget.proposed ?? priceOn(v, s.now());
    _amount.text = p > 0 ? qtyText(p) : '';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _value => parseAmount(_amount.text.trim()) ?? 0;

  String _what(String lang, Vendor v) => tr(lang, 'word_${v.kind.name}');

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final matches = s.vendors.where((x) => x.id == widget.vendorId);
    if (matches.isEmpty) return const Scaffold();
    final v = matches.first;
    final today = s.now();
    final todayD = DateTime(today.year, today.month, today.day);
    final current = priceOn(v, today);
    final firstPrice = current == 0 && v.rateChanges.isEmpty;
    final step = v.kind == VendorKind.staff || v.kind == VendorKind.fixed ? 100.0 : 1.0;
    final pm = s.currentPeriodMonth(v);
    final periodStart = DateTime(pm.year, pm.month, v.billStartDay);
    final start = DateTime.parse(v.startDate);
    final from = firstPrice ? start : (_from ?? todayD);
    final billChip = periodStart.isBefore(todayD) && periodStart.isAfter(start);
    // The day the current price began (to allow moving it to another date).
    final currentFrom = v.rateChanges
            .map((c) => DateTime.parse(c.from))
            .where((d) => !d.isAfter(todayD))
            .fold<DateTime?>(null, (a, d) => a == null || d.isAfter(a) ? d : a) ??
        start;
    final fixChip = currentFrom != todayD && !(billChip && currentFrom == periodStart);
    // The price on the days just before [from] (what "old days" keep).
    final before = priceOn(v, from.subtract(const Duration(days: 1)));
    // Saving makes sense if the amount OR the date is different.
    final changed = firstPrice ? _value > 0 : (_value != current || from != currentFrom);
    final question = switch (v.kind) {
      VendorKind.staff => 'askSalary',
      VendorKind.fixed => 'askMonthly',
      VendorKind.dhobi => 'askPiece',
      VendorKind.delivery => 'askRate',
    };

    Widget fromChip(String label, DateTime d) {
      final on = from == d;
      return ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 16)),
        selected: on,
        onSelected: (_) => setState(() => _from = d),
      );
    }

    Future<void> save() async {
      await s.setPrice(v, _value, from);
      if (!context.mounted) return;
      final sentence = l('rateSentence')
          .replaceAll('{d}', shortDate(s.lang, from))
          .replaceAll('{name}', v.displayName(s.lang))
          .replaceAll('{what}', _what(s.lang, v))
          .replaceAll('{x}', rupees(_value));
      s.say(sentence);
      showSaved(context, s.lang, text: '✓ $sentence');
      Navigator.pop(context);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l('changeRateTitle').replaceAll('{name}', v.fullName(s.lang)))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(l(question),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.5)),
          if (!firstPrice)
            Text('${l('rateNow')}: ${rupees(current)}',
                style: TextStyle(fontSize: 17, color: AppColors.muted)),
          const SizedBox(height: 16),
          Row(
            children: [
              _round(Icons.remove, l('less'), () {
                final n = (_value - step).clamp(0, 1e9).toDouble();
                setState(() => _amount.text = qtyText(n));
              }),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _amount,
                  autofocus: firstPrice,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                      fontFamily: amountFont, fontSize: 36, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                      prefixText: '₹ ',
                      hintText: '0',
                      errorText: amountError(s.lang, _amount.text)),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              _round(Icons.add, l('more'),
                  () => setState(() => _amount.text = qtyText(_value + step))),
            ],
          ),
          // From when (only for a real change; today is already picked).
          if (!firstPrice) ...[
            const SizedBox(height: 22),
            Text(l('rateFromShort'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                fromChip('${l('today')} (${shortDate(s.lang, todayD)})', todayD),
                if (billChip)
                  fromChip('${l('rateFromBill')} (${shortDate(s.lang, periodStart)})', periodStart),
                // A typo in the current price: replace it on every day it covered.
                if (fixChip) fromChip(l('rateFixMistake'), currentFrom),
                ChoiceChip(
                  // Picked a date of your own: this chip is the selected one.
                  selected: _from != null && _from != todayD && !(billChip && _from == periodStart) && !(fixChip && _from == currentFrom),
                  avatar: const Icon(Icons.calendar_month, size: 18),
                  label: Text(
                      _from != null && _from != todayD && !(billChip && _from == periodStart) && !(fixChip && _from == currentFrom)
                          ? shortDate(s.lang, _from!)
                          : l('priceFromPick'),
                      style: const TextStyle(fontSize: 16)),
                  onSelected: (_) async {
                    final picked = await safeDatePicker(
                      context: context,
                      initialDate: _from ?? todayD,
                      firstDate: start,
                      lastDate: DateTime(today.year, today.month + 2, today.day),
                      locale: Locale(s.lang),
                    );
                    if (picked != null) setState(() => _from = picked);
                  },
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          // What will happen, in one plain line.
          if (_value > 0)
            Text(
                firstPrice || !from.isAfter(start)
                    ? l('rateSentenceAll')
                    : l('rateSentenceOld').replaceAll('{old}', rupees(before)),
                style: TextStyle(fontSize: 16, color: AppColors.muted, height: 1.5)),
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(64)),
            onPressed: _value <= 0 || !changed ? null : save,
            child: Text(l('save'), style: const TextStyle(fontSize: 20)),
          ),
          if (v.rateChanges.isNotEmpty) ...[
            const SizedBox(height: 24),
            RateHistory(vendor: v),
          ],
        ],
      ),
    );
  }

  Widget _round(IconData icon, String label, VoidCallback onTap) => SizedBox(
        width: 64,
        height: 64,
        child: IconButton.outlined(
          tooltip: label,
          iconSize: 30,
          style: IconButton.styleFrom(
              backgroundColor: AppColors.card, side: BorderSide(color: AppColors.line, width: 2)),
          onPressed: onTap,
          icon: Icon(icon),
        ),
      );
}

/// "Rate history": newest first. A later change can be removed if it was a
/// mistake (the earlier price applies again).
class RateHistory extends StatelessWidget {
  const RateHistory({super.key, required this.vendor});
  final Vendor vendor;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = vendor;
    final rows = <({String from, double value, RateChange? change})>[
      (from: v.startDate, value: v.kind == VendorKind.staff ? v.salary : v.rate, change: null),
      for (final c in v.rateChanges) (from: c.from, value: c.value, change: c),
    ].reversed.toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l(v.kind == VendorKind.staff ? 'salaryHistory' : 'rateHistory'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                          l('fromDate')
                              .replaceAll('{d}', shortDate(s.lang, DateTime.parse(r.from))),
                          style: const TextStyle(fontSize: 16)),
                    ),
                    Text(rupees(r.value),
                        style: const TextStyle(
                            fontFamily: amountFont, fontSize: 17, fontWeight: FontWeight.w700)),
                    if (r.change != null)
                      IconButton(
                        tooltip: l('delete'),
                        icon: Icon(Icons.delete_outline, color: AppColors.warn),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              content: Text(l('rateDeleteQ')
                                  .replaceAll('{d}', shortDate(s.lang, DateTime.parse(r.from)))),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: Text(l('cancel'))),
                                FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: Text(l('delete'))),
                              ],
                            ),
                          );
                          if (ok == true) await s.deletePriceChange(r.change!);
                        },
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
