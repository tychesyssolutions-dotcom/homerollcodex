import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../upi.dart';
import 'bill_card.dart';
import 'brand_card.dart' show sendCard;
import 'pay_screen.dart';
import 'vendor_form_screen.dart';
import 'widgets.dart';

/// Builds the plain-text bill sent to the helper.
String billMessage(MonthBill b, String lang, {double previous = 0}) {
  String l(String k) => tr(lang, k);
  final v = b.vendor;
  final lines = <String>['${v.fullName(lang)} · ${billTitle(b, lang)} ${l('bill')}'];

  if (v.kind == VendorKind.delivery) {
    lines.add(
        '${l('daysWorked')}: ${qtyText(b.daysWorked)} · ${l('total')}: ${qtyText(b.units)} ${v.unitText(lang)}');
  }
  for (final r in billRows(b, lang, previous: previous)) {
    lines.add(r.value.isEmpty ? r.label : '${r.label}: ${r.value}');
  }
  if (v.kind == VendorKind.delivery) {
    if (b.skippedDays.isNotEmpty) {
      lines.add('${l('skippedOn')}: ${datesText(b, lang, b.skippedDates)}');
    }
    if (b.changedQtyDays.isNotEmpty) {
      final parts = b.changedQtyDates.entries
          .map((e) => '${dayText(b, lang, e.key)} (${qtyText(e.value)} ${v.unitText(lang)})')
          .join(', ');
      lines.add('${l('changedOn')}: $parts');
    }
  }
  lines.add('${l('payable')}: ${rupees(b.due < 0 ? 0 : b.due)}');
  lines.add('');
  lines.add(l('sentWith'));
  return lines.join('\n');
}

/// "November 2026" for calendar-month bills, else the period "10 Nov – 9 Dec".
String billTitle(MonthBill b, String lang) => b.vendor.billStartDay == 1
    ? '${monthNames[lang]![b.month - 1]} ${b.year}'
    : periodText(lang, b.period.start, b.period.end);

/// A day inside a bill: just the number when the period is one calendar
/// month, else "3 Dec" so days across the month boundary stay clear.
String dayText(MonthBill b, String lang, DateTime d) =>
    b.vendor.billStartDay == 1 ? '${d.day}' : shortDate(lang, d);

String datesText(MonthBill b, String lang, List<DateTime> dates) =>
    dates.map((d) => dayText(b, lang, d)).join(', ');

/// wa.me needs the number with country code and digits only.
String? whatsappNumber(String raw) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (digits.length == 11 && digits.startsWith('0')) digits = digits.substring(1);
  if (digits.length == 10) digits = '91$digits';
  return digits;
}

class BillScreen extends StatefulWidget {
  const BillScreen({super.key, required this.vendorId, required this.month});
  final int vendorId;
  final DateTime month;

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  String? _msgLang; // null = app language
  final _cardKey = GlobalKey();
  bool _sharing = false;

  /// Shares the card as a picture with a one-line caption.
  Future<void> _shareCard(
      AppState s, MonthBill bill, String lang, double due) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sharing = true);
    try {
      // Straight to the helper's chat when their number is saved.
      await sendCard(
        _cardKey,
        number: whatsappNumber(bill.vendor.phone),
        caption: '${bill.vendor.fullName(lang)} · ${billTitle(bill, lang)} ${tr(lang, 'bill')}'
            ' · ${tr(lang, 'toPay')}: ${rupees(due)}',
        fileName: 'bill_${bill.vendor.displayName('en').replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}_${bill.period.key}',
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(tr(s.lang, 'shareFailed'))));
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final matches = s.vendors.where((v) => v.id == widget.vendorId);
    if (matches.isEmpty) return const Scaffold();
    final v = matches.first;
    final month = widget.month;
    final bill = s.billFor(v, month);
    final msgLang = _msgLang ?? s.lang;
    // Earlier bills' unpaid amount (+) or credit (−) is carried into this one.
    final previous = s.previousBalanceFor(v, month);
    final message = billMessage(bill, msgLang, previous: previous);
    final total = roundRupees(bill.due + previous);
    final due = total < 0 ? 0.0 : total;

    final rows = <Widget>[];
    void row(String label, String value, {Color? color}) => rows.add(Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
              Text(value,
                  style: TextStyle(
                      fontFamily: amountFont,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: color)),
            ],
          ),
        ));
    for (final r in billRows(bill, s.lang, previous: previous)) {
      row(r.label, r.value,
          color: r.tone < 0
              ? AppColors.warn
              : r.tone > 0
                  ? AppColors.success
                  : null);
    }
    if (v.kind == VendorKind.delivery && bill.skippedDays.isNotEmpty) {
      row('${l('skippedOn')}: ${datesText(bill, s.lang, bill.skippedDates)}', '');
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(v.fullName(s.lang),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Text('${billTitle(bill, s.lang)} · ${l('bill')}',
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: AppColors.cream,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l('toPay'),
                          style: TextStyle(fontSize: 14, color: AppColors.muted)),
                      Text(rupees(due),
                          style: TextStyle(
                              fontFamily: amountFont,
                              fontSize: 38,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              color: due <= 0 ? AppColors.success : AppColors.primary)),
                      if (total < 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                              l('creditLeft').replaceAll('{x}', rupees(-total)),
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.success)),
                        )
                      else if (total <= 0 && bill.gross > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(l('allPaid'),
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.success)),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Column(children: rows),
                ),
                // Paid outside the app, or credit already returned?
                if (previous != 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: TextButton.icon(
                      onPressed: () => _settlePrevious(context, s, v, previous),
                      icon: const Icon(Icons.done_all, size: 18),
                      label: Text(l(previous > 0
                          ? 'settlePreviousDue'
                          : 'settlePreviousCredit')),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l('messageLang'),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      for (final code in supportedLangs)
                        ButtonSegment(value: code, label: Text(langNames[code]!)),
                    ],
                    selected: {msgLang},
                    onSelectionChanged: (sel) =>
                        setState(() => _msgLang = sel.first),
                  ),
                  const SizedBox(height: 12),
                  // What gets shared: a picture of this card.
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: RepaintBoundary(
                        key: _cardKey,
                        child: BillCard(
                            bill: bill, lang: msgLang, previous: previous),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // The bill in plain words (in the app's language; the shared
          // picture stays short).
          Builder(builder: (_) {
            final why = billExplain(bill, s.lang, previous: previous, wholeRupees: s.wholeRupees);
            if (why.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                decoration: AppDecor.card(radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('🔍 ${tr(s.lang, 'howWorkedOut')}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final w in why)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('•  ', style: TextStyle(color: AppColors.primary, fontSize: 15)),
                            Expanded(
                                child: Text(w, style: const TextStyle(fontSize: 15, height: 1.45))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.whatsapp, foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(56)),
            onPressed: _sharing ? null : () => _shareCard(s, bill, msgLang, due),
            icon: const Icon(Icons.image_outlined),
            label: Text(l('shareBillCard')),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => _sendWhatsApp(context, s.lang, v.phone, message),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: Text(l('sendAsText')),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.card,
                      minimumSize: const Size.fromHeight(56)),
                  onPressed: due <= 0 ? null : () => _payUpi(context, s, v, due),
                  icon: const Icon(Icons.currency_rupee),
                  label: FittedBox(
                      fit: BoxFit.scaleDown, child: Text(l('payUpi'))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      backgroundColor: AppColors.card,
                      minimumSize: const Size.fromHeight(56)),
                  // The one "I paid" flow, for this bill.
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              PayScreen(vendorId: v.id!, periodMonth: month))),
                  icon: const Icon(Icons.check),
                  label: FittedBox(
                      fit: BoxFit.scaleDown, child: Text(l('iPaid'))),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _sendWhatsApp(
      BuildContext context, String lang, String phone, String message) async {
    final number = whatsappNumber(phone);
    final text = Uri.encodeComponent(message);
    final uri = Uri.parse(number == null
        ? 'https://wa.me/?text=$text'
        : 'https://wa.me/$number?text=$text');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr(lang, 'noWhatsApp'))));
    }
  }

  /// Opens a UPI app with the amount filled in, then asks whether the
  /// payment went through (UPI apps don't reliably report back).
  Future<void> _payUpi(
      BuildContext context, AppState s, Vendor v, double due) async {
    String l(String k) => tr(s.lang, k);
    final messenger = ScaffoldMessenger.of(context);
    if (!isValidUpiId(v.upiId)) {
      messenger.showSnackBar(SnackBar(
        content: Text(l('addUpiFirst')),
        persist: false,
        action: SnackBarAction(
          label: l('edit'),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: v))),
        ),
      ));
      return;
    }
    final month = widget.month;
    final uri = upiPayUri(
      upiId: v.upiId,
      name: v.displayName(s.lang),
      amount: due,
      note: '${v.displayName('en')} ${billTitle(s.billFor(v, month), 'en')}',
    );
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(l('noUpiApp'))));
      return;
    }
    if (!context.mounted) return;
    final paid = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text('${l('didYouPay')}\n${rupees(due)} → ${v.displayName(s.lang)}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(l('notYet'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(l('yesPaid'))),
        ],
      ),
    );
    if (paid != true) return;
    await s.addPayment(v, month, due, PaymentKind.settlement, note: 'UPI');
    if (context.mounted) showSaved(context, s.lang);
  }

  /// Records the earlier balance as settled after asking.
  Future<void> _settlePrevious(
      BuildContext context, AppState s, Vendor v, double previous) async {
    String l(String k) => tr(s.lang, k);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l(previous > 0 ? 'settleDueBody' : 'settleCreditBody')
            .replaceAll('{x}', rupees(previous.abs()))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(l('yesPaid'))),
        ],
      ),
    );
    if (ok != true) return;
    await s.settlePrevious(v, widget.month);
    if (context.mounted) showSaved(context, s.lang);
  }

}
