import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'bill_history_screen.dart';
import 'today_screen.dart' show KindIcon;
import 'dhobi_photos.dart';
import 'bill_screen.dart';
import 'day_editor.dart';
import '../voice.dart';
import 'days_flow_screen.dart';
import 'pay_screen.dart';
import 'rate_change_screen.dart';
import 'vendor_form_screen.dart';
import 'widgets.dart';
import '../numbers.dart';

class VendorDetailScreen extends StatefulWidget {
  const VendorDetailScreen({super.key, required this.vendorId});
  final int vendorId;

  @override
  State<VendorDetailScreen> createState() => _VendorDetailScreenState();
}

class _VendorDetailScreenState extends State<VendorDetailScreen> {
  /// Period month: names the bill period that starts in this month.
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final now = s.now();
    final v = s.vendors.where((v) => v.id == widget.vendorId);
    _month = v.isEmpty ? DateTime(now.year, now.month) : s.currentPeriodMonth(v.first);
  }

  /// "Stopped coming": pick their last day. Days after it are not counted;
  /// history and money owed stay.
  Future<void> _stop(AppState s, Vendor v) async {
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final start = DateTime.parse(v.startDate);
    final last = await safeDatePicker(
      context: context,
      helpText: l('lastDayTitle'),
      initialDate: start.isAfter(today) ? start : DateTime(today.year, today.month, today.day),
      firstDate: start,
      lastDate: DateTime(today.year, today.month + 1, today.day),
      locale: Locale(s.lang),
    );
    if (last == null) return;
    await s.stopVendor(v, last);
    if (mounted) showSaved(context, s.lang);
  }

  /// "Started again": pick the first day back; the days away count as not
  /// coming.
  Future<void> _restart(AppState s, Vendor v) async {
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final end = DateTime.parse(v.endDate);
    final first = end.add(const Duration(days: 1));
    final from = await safeDatePicker(
      context: context,
      helpText: l('restartTitle'),
      initialDate: first.isAfter(today) ? first : DateTime(today.year, today.month, today.day),
      firstDate: first,
      lastDate: DateTime(today.year, today.month + 1, today.day),
      locale: Locale(s.lang),
    );
    if (from == null) return;
    await s.restartVendor(v, from);
    if (mounted) showSaved(context, s.lang);
  }

  /// New usual quantity, then from which day (days before keep theirs).
  Future<void> _changeQty(AppState s, Vendor v) async {
    String l(String k) => tr(s.lang, k);
    final r = await askNumber(context,
        lang: s.lang,
        title: l('usualQty'),
        label: v.unit.isEmpty ? l('quantity') : v.unitText(s.lang),
        initial: v.defaultQty);
    if (r == null || r.value <= 0 || r.value == v.defaultQty || !mounted) return;
    final t = s.now();
    final today = DateTime(t.year, t.month, t.day);
    // Nothing earlier in this bill to keep: it starts today.
    final from = s.qtyChangeFirstDay(v).isBefore(today)
        ? await askQtyFrom(context, s, v, r.value)
        : today;
    if (from == null) return;
    await s.setUsualQty(v, r.value, from);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(l('qtyChanged')
            .replaceAll('{q}', '${qtyLabel(r.value)} ${v.unitText(s.lang)}'.trim())
            .replaceAll('{d}', shortDate(s.lang, from)))));
  }

  Future<void> _changeMonth(AppState s, Vendor v, int delta) async {
    final m = DateTime(_month.year, _month.month + delta);
    if (m.isAfter(s.currentPeriodMonth(v))) return;
    await s.ensureMonth(m);
    if (!mounted) return;
    setState(() => _month = m);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final matches = s.vendors.where((v) => v.id == widget.vendorId);
    if (matches.isEmpty) return const Scaffold();
    final v = matches.first;
    final bill = s.billFor(v, _month);
    final current = s.currentPeriodMonth(v);
    final isCurrent = _month.year == current.year && _month.month == current.month;
    // No bills before the helper started.
    final first = periodMonthOf(v, DateTime.parse(v.startDate));
    final isFirst = !_month.isAfter(DateTime(first.year, first.month));

    return Scaffold(
      appBar: AppBar(
        title: Text(v.fullName(s.lang)),
        actions: [
          if (s.voiceOut)
            IconButton(
              tooltip: l('readAloud'),
              icon: ValueListenableBuilder<bool>(
                  valueListenable: Voice.speaking,
                  builder: (_, on, __) =>
                      Icon(on ? Icons.stop_circle_outlined : Icons.volume_up_outlined)),
              onPressed: () {
                final owed = s.outstandingFor(v);
                Voice.toggle(
                    l('voiceOwes')
                        .replaceAll('{name}', v.displayName(s.lang))
                        .replaceAll('{x}', rupees(owed < 0 ? 0 : owed)),
                    s.lang);
              },
            ),
          // Same type and price, new name: e.g. a second milkman.
          IconButton(
            tooltip: l('copyHelper'),
            icon: const Icon(Icons.copy_outlined),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => VendorFormScreen(copyFrom: v))),
          ),
          IconButton(
            tooltip: l('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: v))),
          ),
          PopupMenuButton<String>(
            onSelected: (a) => a == 'stop' ? _stop(s, v) : _restart(s, v),
            itemBuilder: (_) => [
              if (v.endDate.isEmpty)
                PopupMenuItem(value: 'stop', child: Text(l('stoppedComing')))
              else
                PopupMenuItem(value: 'restart', child: Text(l('startedAgain'))),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (v.endDate.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warnSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                  l('stoppedOn').replaceAll('{d}', shortDate(s.lang, DateTime.parse(v.endDate))),
                  style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.warnText)),
            ),
          // Who, and what is still to give, in the helper's own colour.
          _HelperHeader(vendor: v),
          const SizedBox(height: 12),
          // The three things people do here, as big buttons.
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(64)),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => PayScreen(vendorId: v.id!))),
            icon: const Icon(Icons.currency_rupee),
            label:
                Text(l('iPaid'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (v.kind == VendorKind.delivery || v.kind == VendorKind.staff) ...[
                Expanded(
                  child: ActionTile(
                    icon: Icons.date_range,
                    tint: const Color(0xFF2F6DB5),
                    label: l('severalDaysBtn'),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => DaysFlowScreen(vendorId: v.id!))),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ActionTile(
                  icon: Icons.currency_rupee,
                  tint: const Color(0xFFD9822B),
                  label: l(v.kind == VendorKind.staff ? 'changeSalary' : 'changeRate'),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => RateChangeScreen(vendorId: v.id!))),
                ),
              ),
            ],
          ),
          // Usual quantity, changed from a date like the price.
          if (v.kind == VendorKind.delivery &&
              !(v.isVisit && v.workDays == 0 && v.weeklyOff == 0)) ...[
            const SizedBox(height: 10),
            ActionTile(
              key: const Key('changeQty'),
              icon: Icons.local_drink_outlined,
              tint: const Color(0xFF2E7D6B),
              label: l('changeQtyBtn')
                  .replaceAll('{q}', '${qtyLabel(v.defaultQty)} ${v.unitText(s.lang)}'.trim()),
              onTap: () => _changeQty(s, v),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                  onPressed: isFirst ? null : () => _changeMonth(s, v, -1),
                  icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text(
                  billTitle(bill, s.lang),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                  onPressed: isCurrent ? null : () => _changeMonth(s, v, 1),
                  icon: const Icon(Icons.chevron_right)),
            ],
          ),
          const SizedBox(height: 8),
          if (v.kind == VendorKind.delivery || v.kind == VendorKind.staff)
            _Calendar(vendor: v, month: _month),
          if (v.kind == VendorKind.dhobi) ...[
            DhobiButtons(vendor: v),
            const SizedBox(height: 12),
            _DhobiSummary(vendor: v, bill: bill),
            BundlePhotoStrip(vendor: v),
            DhobiHistory(vendor: v),
          ],
          const SizedBox(height: 16),
          _Summary(
              vendor: v,
              bill: bill,
              payments: s.paymentsFor(v, _month),
              previous: s.previousBalanceFor(v, _month)),
          const SizedBox(height: 12),
          ActionTile(
            icon: Icons.history_edu,
            tint: const Color(0xFF16A085),
            label: l('billHistory'),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => BillHistoryScreen(vendorId: v.id!))),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              // One-off amount added to this bill: Diwali bonus, extra curd...
              Expanded(
                child: ActionTile(
                  icon: Icons.card_giftcard,
                  tint: const Color(0xFFE84393),
                  label: l('addExtra'),
                  onTap: () async {
                    final res = await askNumber(context,
                        lang: s.lang,
                        title: l('addExtra'),
                        label: l('amount'),
                        withNote: true,
                        noteHint: l('extraHint'));
                    if (res == null || res.value <= 0) return;
                    await s.addPayment(v, _month, res.value, PaymentKind.extra, note: res.note);
                    if (context.mounted) showSaved(context, s.lang);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ActionTile(
                  icon: Icons.receipt_long,
                  tint: const Color(0xFF8E44AD),
                  label: l('bill')[0].toUpperCase() + l('bill').substring(1),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => BillScreen(vendorId: v.id!, month: _month))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          RateHistory(vendor: v),
          const SizedBox(height: 8),
          // Since when they come: tap to change in the form.
          Card(
            child: ListTile(
              leading: Icon(Icons.event_outlined, color: AppColors.primary),
              title: Text(l('sinceWhen')),
              subtitle: Text(shortDate(s.lang, DateTime.parse(v.startDate)),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              trailing: Text(l('change'),
                  style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
              // Straight to a calendar: pick the day, done.
              onTap: () async {
                final t = s.now();
                final picked = await safeDatePicker(
                  context: context,
                  helpText: l('sinceWhen'),
                  initialDate: DateTime.parse(v.startDate),
                  firstDate: DateTime(t.year - 3),
                  lastDate: DateTime(t.year, t.month, t.day),
                  locale: Locale(s.lang),
                );
                if (picked == null || ymd(picked) == v.startDate) return;
                await s.updateVendor(v.copyWith(startDate: ymd(picked)));
                await s.ensureMonth(picked);
                if (context.mounted) showSaved(context, s.lang);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar({required this.vendor, required this.month});
  final Vendor vendor;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final days = {for (final d in s.daysFor(vendor, month)) ymd(d.date): d};
    final period = periodFor(vendor, month.year, month.month);
    final lead = period.start.weekday - 1; // Monday-first grid
    final dates = [
      for (var i = 0; i < period.days; i++)
        DateTime(period.start.year, period.start.month, period.start.day + i),
    ];
    final names = weekdayNames[s.lang]!;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                for (final n in names)
                  Expanded(
                    child: Text(n,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: AppColors.muted)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              children: [
                for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                for (final d in dates)
                  _DayCell(
                    vendor: vendor,
                    date: d,
                    // Mark where a new month begins inside the period.
                    showMonth: d.day == 1 && d != period.start,
                    view: days[ymd(d)],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.vendor, required this.date, this.showMonth = false, this.view});
  final Vendor vendor;
  final DateTime date;
  final bool showMonth;
  final DayView? view;

  int get day => date.day;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    Color bg = AppColors.card;
    Color fg = AppColors.muted;
    BoxBorder? border = Border.all(color: AppColors.border);
    String? sub;

    final today = s.now();
    // Future days and days after the last day can't be marked.
    final future =
        date.isAfter(DateTime(today.year, today.month, today.day)) || !vendor.worksOn(date);
    final v = view;
    if (v == null && !future) sub = '+'; // not tracked yet: tap to start
    if (future) fg = AppColors.line;
    if (v != null) {
      border = null;
      switch (v.status) {
        case DayStatus.came:
          bg = AppColors.calDay;
          fg = AppColors.calDayText;
          if (vendor.kind == VendorKind.delivery && v.qty != vendor.defaultQty) {
            sub = qtyText(v.qty);
          }
          break;
        case DayStatus.skipped:
          // Absent: light red (a free leave may cover it); strong red with
          // ₹✗ is reserved for days that are always cut.
          bg = AppColors.softRed;
          fg = AppColors.warn;
          break;
        case DayStatus.unpaidLeave:
          bg = AppColors.warn;
          fg = Colors.white;
          sub = '₹✗';
          break;
        case DayStatus.halfDay:
          bg = AppColors.calWarm;
          fg = AppColors.warnText;
          sub = '½';
          break;
        case DayStatus.paidLeave:
        case DayStatus.holiday:
          bg = AppColors.offSoft;
          fg = AppColors.ink;
          sub = v.weeklyOff && !v.recorded ? 'off' : null;
          break;
        case DayStatus.given:
        case DayStatus.returned:
          break;
      }
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        // Every past day can be opened, including days before the helper's
        // start date (the editor offers to start counting from there).
        onTap: future ? null : () => editDay(context, s, vendor, date),
        child: Container(
          decoration: BoxDecoration(border: border, borderRadius: BorderRadius.circular(12)),
          alignment: Alignment.center,
          // A small day box: large text shrinks to fit instead of spilling.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$day', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
              if (sub != null)
                Text(sub, style: TextStyle(fontSize: 9, color: fg))
              else if (showMonth)
                Text(shortDate(s.lang, date).split(' ').last,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: TextStyle(fontSize: 8, color: fg)),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _DhobiSummary extends StatelessWidget {
  const _DhobiSummary({required this.vendor, required this.bill});
  final Vendor vendor;
  final MonthBill bill;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    Widget box(String n, String label, {bool warn = false}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: warn ? AppColors.warnSoft : AppColors.card,
              border: AppColors.dark ? Border.all(color: AppColors.border) : null,
              boxShadow: AppDecor.shadow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(n,
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: warn ? AppColors.warnText : AppColors.ink)),
                Text(label,
                    style: TextStyle(
                        fontSize: 12, color: warn ? AppColors.warnText : AppColors.muted)),
              ],
            ),
          ),
        );
    return Row(
      children: [
        box(qtyText(bill.units), l('given')),
        const SizedBox(width: 8),
        box(qtyText(bill.returned), l('returned')),
        const SizedBox(width: 8),
        box(qtyText(s.dhobiPendingFor(vendor)), l('pending'), warn: true),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(
      {required this.vendor, required this.bill, required this.payments, this.previous = 0});
  final Vendor vendor;
  final MonthBill bill;
  final List<Payment> payments;

  /// Carried from earlier bills: + unpaid, − credit.
  final double previous;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final rows = <Widget>[];

    switch (bill.vendor.kind) {
      case VendorKind.delivery:
        rows.add(SummaryRow(l('daysWorked'), qtyText(bill.daysWorked)));
        rows.add(SummaryRow(l('total'), '${qtyText(bill.units)} ${vendor.unitText(s.lang)}'));
        rows.add(SummaryRow(
            l('rate'), '${rupees(priceOn(bill.vendor, bill.period.end))} / ${vendor.unitText(s.lang)}'));
        break;
      case VendorKind.staff:
        rows.add(SummaryRow(l('salary'), rupees(priceOn(bill.vendor, bill.period.end))));
        rows.add(SummaryRow(
            l('leaves'), l('leavesUsedFree').replaceAll('{n}', qtyText(bill.absences)).replaceAll('{m}', qtyText(bill.paidLeaves))));
        if (bill.deduction > 0) {
          rows.add(SummaryRow(l('deduction'), '− ${rupees(bill.deduction)}'));
        }
        break;
      case VendorKind.fixed:
        rows.add(SummaryRow(l('monthlyAmount'), rupees(priceOn(bill.vendor, bill.period.end))));
        break;
      case VendorKind.dhobi:
        rows.add(SummaryRow(l('rate'), '${rupees(priceOn(bill.vendor, bill.period.end))} / pc'));
        break;
    }
    rows.add(SummaryRow(l('earned'), rupees(bill.gross)));
    for (final p in payments) {
      rows.add(Dismissible(
        key: ValueKey('pay${p.id}'),
        direction: DismissDirection.endToStart,
        confirmDismiss: (_) => showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l('delete')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('delete'))),
            ],
          ),
        ),
        background: Container(
            color: AppColors.warnSoft,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            child: const Icon(Icons.delete_outline)),
        onDismissed: (_) => s.deletePayment(p),
        child: InkWell(
          onTap: () => editPaymentSheet(context, s, p),
          child: SummaryRow(
          '${l(switch (p.kind) {
            PaymentKind.advance => 'advancesLabel',
            PaymentKind.settlement => 'paidOneLabel',
            PaymentKind.extra => 'extraLabel'
          })} · ${p.date.substring(8)}/${p.date.substring(5, 7)}${p.note.isEmpty ? '' : ' · ${p.note}'}',
          // Extras add to the bill; advances and payments take off.
          '${p.kind == PaymentKind.extra ? '+' : '−'} ${rupees(p.amount)}  ✎',
        ),
        ),
      ));
    }
    if (previous > 0) rows.add(SummaryRow(l('previousDue'), '+ ${rupees(previous)}'));
    if (previous < 0) rows.add(SummaryRow(l('previousCredit'), '− ${rupees(-previous)}'));
    final total = roundRupees(bill.due + previous);
    // Paid more than owed: say so (it comes off the next bill).
    if (total < 0) {
      rows.add(SummaryRow(l('creditLeft').replaceAll('{x}', rupees(-total)), ''));
    }
    rows.add(SummaryRow(l('payable'), rupees(total < 0 ? 0 : total), highlight: true, last: true));

    return Card(clipBehavior: Clip.antiAlias, child: Column(children: rows));
  }
}

class _HelperHeader extends StatelessWidget {
  const _HelperHeader({required this.vendor});
  final Vendor vendor;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = vendor;
    final c = helperColor(v.id);
    final owed = s.outstandingFor(v);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.withValues(alpha: AppColors.dark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        children: [
          KindIcon(v.kind, size: 60, preset: v.presetKey, color: c),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v.displayName(s.lang),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                if (v.person.isNotEmpty)
                  Text(v.personIn(s.lang),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Flexible(
            child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(owed > 0 ? l('billLeft') : owed < -0.5 ? l('paidAheadLabel') : l('payAllDone'),
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
              Text(rupees((owed.abs() > 0.5 ? owed.abs() : 0).roundToDouble()),
                  style: TextStyle(
                      fontFamily: amountFont,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: owed > 0 ? AppColors.primary : AppColors.success)),
            ],
          ),
          ),
          ),
        ],
      ),
    );
  }
}

/// Tap a payment: change the amount, date or how it was paid, or remove it
/// (with Undo). Works any day, not just on the receipt screen.
Future<void> editPaymentSheet(BuildContext context, AppState s, Payment p) async {
  String l(String k) => tr(s.lang, k);
  final amount = TextEditingController(text: qtyText(p.amount));
  final form = GlobalKey<FormState>();
  var date = DateTime.parse(p.date);
  // The method as saved, in any of the app's languages (it may have been
  // saved before the language was changed).
  String? methodOf(String note) {
    if (note.isEmpty) return 'cash';
    for (final lang in const ['en', 'te', 'hi']) {
      for (final m in const ['upi', 'card', 'bank', 'cash']) {
        if (note == payMethodLabel(lang, m, emoji: false)) return m;
      }
    }
    return null;
  }
  // A note of their own ("for Diwali") is kept as it is, so no method chips.
  final known = methodOf(p.note) != null;
  var method = methodOf(p.note) ?? 'cash';
  final r = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l('editPaymentTitle'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            // Empty, 0 or a minus amount: say so, don't close as if saved.
            Form(
              key: form,
              child: AmountBox(
                question: l('amountLabel'),
                controller: amount,
                validator: (x) {
                  final n = parseAmount((x ?? '').trim());
                  if (n == null || n <= 0) return l('invalidNumber');
                  if (n > maxAmount) return l('tooBig');
                  return null;
                },
              ),
            ),
            if (p.kind != PaymentKind.extra && known) ...[
              const SizedBox(height: 12),
              Text(l('howPaid'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              PayMethodChips(lang: s.lang, value: method, onChanged: (m) => set(() => method = m)),
            ],
            PayDateTile(lang: s.lang, date: date, today: s.now(), onChanged: (d) => set(() => date = d)),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, 'save');
              },
              child: Text(l('save'), style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52), foregroundColor: AppColors.warn),
              onPressed: () => Navigator.pop(ctx, 'delete'),
              icon: const Icon(Icons.delete_outline),
              label: Text(l('removePayment')),
            ),
          ]),
        ),
      ),
    ),
  );
  final value = parseAmount(amount.text.trim());
  // The sheet is still sliding away and drawing the box: let go of it after.
  Future.delayed(const Duration(seconds: 1), amount.dispose);
  if (!context.mounted || r == null) return;
  if (r == 'delete') {
    await s.deletePayment(p);
    if (!context.mounted) return;
    showSaved(context, s.lang,
        text: l('paymentRemoved').replaceAll('{x}', rupees(p.amount)),
        onUndo: () => s.restorePayment(p));
    return;
  }
  if (value == null || value <= 0) return;
  final note = p.kind == PaymentKind.extra || !known
      ? p.note
      : method == 'cash'
          ? ''
          : payMethodLabel(s.lang, method, emoji: false);
  await s.updatePayment(Payment(
      id: p.id, vendorId: p.vendorId, date: ymd(date), amount: value,
      kind: p.kind, month: p.month, note: note));
  if (context.mounted) showSaved(context, s.lang);
}
