// "Share month" as a picture card for WhatsApp, in the same look as the bill,
// receipt and grocery cards: what the month cost, each helper's bill and
// whether it is paid, and where the money went. The full detail stays in the
// PDF and Excel.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../expenses.dart' show cardRepay, expenseCat, expenseSpend;
import '../grocery.dart' show grocerySpend;
import '../month_export.dart';
import '../strings.dart';
import '../theme.dart';
import 'brand_card.dart';

/// The month's numbers the card shows, worked out once.
class MonthCardData {
  MonthCardData(AppState s, this.export) {
    final m = export.month;
    final key = '${m.year}-${m.month.toString().padLeft(2, '0')}';
    helpers = 0;
    for (final v in s.vendors) {
      helpers += s.helperSpend(v, m);
    }
    groceries = grocerySpend(s.groceries, m);
    final billPays = [
      for (final e in s.expenses)
        if (e.billId != null && e.category != cardRepay && e.date.startsWith(key)) e
    ];
    bills = billPays.fold(0.0, (a, e) => a + e.amount);
    other = expenseSpend(s.expenses, m) - bills;
    if (other < 0) other = 0;
    // The biggest bills and EMIs paid, by what they were for.
    final byNote = <String, double>{};
    for (final e in billPays) {
      final name = e.note.isNotEmpty ? e.note : expenseCat(e.category).name(s.lang);
      byNote[name] = (byNote[name] ?? 0) + e.amount;
    }
    topBills = byNote.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  final MonthExport export;
  late double helpers, groceries, bills, other;
  late List<MapEntry<String, double>> topBills;
  double get total => (helpers + groceries + bills + other).roundToDouble();
}

/// The card itself (also what is sent).
class MonthCard extends StatelessWidget {
  const MonthCard({super.key, required this.data, required this.lang});
  final MonthCardData data;
  final String lang;

  @override
  Widget build(BuildContext context) {
    String l(String k) => tr(lang, k);
    final e = data.export;
    TextStyle t(double size, {FontWeight w = FontWeight.w400, Color c = LightColors.ink, String? f}) =>
        BrandCard.text(lang, size, w: w, c: c, f: f);
    Widget row(String a, String b,
            {Color c = LightColors.ink, bool bold = false, double size = 14, Color? labelColor}) =>
        Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration:
              const BoxDecoration(border: Border(bottom: BorderSide(color: LightColors.divider))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Text(a,
                    style: t(size,
                        w: bold ? FontWeight.w700 : FontWeight.w400,
                        c: labelColor ?? LightColors.ink))),
            const SizedBox(width: 10),
            Text(b, style: t(size, w: bold ? FontWeight.w700 : FontWeight.w600, f: amountFont, c: c)),
          ]),
        );
    Widget section(String title) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 2),
          child: Text(title.toUpperCase(),
              style: t(11.5, w: FontWeight.w700, c: LightColors.muted)),
        );
    final month = '${monthNames[lang]![e.month.month - 1]} ${e.month.year}';
    return BrandCard(
      lang: lang,
      emoji: '📒',
      title: l('monthCardTitle'),
      subtitle: e.household.trim().isEmpty ? month : '${e.household.trim()} · $month',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: LightColors.cream,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l('monthCardSpent'), style: t(13, c: LightColors.muted)),
            Text(rupees(data.total), style: t(32, w: FontWeight.w700, f: amountFont)),
            if (e.helpers.isNotEmpty)
              Text(
                  e.owed > 0.5
                      ? l('monthCardHelpersOwed')
                          .replaceAll('{p}', rupees(e.paid))
                          .replaceAll('{x}', rupees(e.owed))
                      : l('monthCardHelpersPaid').replaceAll('{p}', rupees(e.paid)),
                  style: t(13,
                      w: FontWeight.w600,
                      c: e.owed > 0.5 ? LightColors.warn : LightColors.success)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (e.helpers.isNotEmpty) ...[
              section(l('wiHelpers')),
              for (final h in e.helpers)
                row(
                  '${h.vendor.fullName(lang)}\n${h.owed > 0.5 ? l('monthCardToGive').replaceAll('{x}', rupees(h.owed)) : '${l('paid')} ✓'}',
                  rupees(h.amount),
                ),
            ],
            section(l('monthCardWhere')),
            if (data.helpers > 0) row('👥 ${l('wiHelpers')}', rupees(data.helpers.roundToDouble())),
            if (data.bills > 0) ...[
              row('🧾 ${l('monthCardBills')}', rupees(data.bills.roundToDouble())),
              for (final b in data.topBills.take(4))
                row('    ${b.key}', rupees(b.value.roundToDouble()),
                    size: 12.5, c: LightColors.muted, labelColor: LightColors.muted),
            ],
            if (data.groceries > 0) row('🛒 ${l('wiGroceries')}', rupees(data.groceries.roundToDouble())),
            if (data.other > 0) row('💸 ${l('wiOtherSpend')}', rupees(data.other.roundToDouble())),
            row(l('monthCardTotal'), rupees(data.total), bold: true),
          ]),
        ),
      ]),
    );
  }
}

/// The card on screen, and Send.
class MonthCardScreen extends StatefulWidget {
  const MonthCardScreen({super.key, required this.month, required this.lang, required this.caption});
  final DateTime month;
  final String lang;

  /// The month as text, sent with the picture.
  final String caption;

  @override
  State<MonthCardScreen> createState() => _MonthCardScreenState();
}

class _MonthCardScreenState extends State<MonthCardScreen> {
  final _key = GlobalKey();
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    final m = widget.month;
    try {
      await sendCard(_key,
          fileName: 'Homeroll-month-${m.year}-${m.month.toString().padLeft(2, '0')}',
          caption: widget.caption);
    } catch (_) {
      await SharePlus.instance.share(ShareParams(text: widget.caption));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final data = MonthCardData(s, buildMonthExport(s, widget.month));
    return Scaffold(
      appBar: AppBar(title: Text(l('shareMonth'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            key: const Key('sendMonthCard'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.send),
            label: Text(l('monthCardSend'), style: const TextStyle(fontSize: 17)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // Fixed-width card, scaled to fit small phones.
          FittedBox(
            child: RepaintBoundary(key: _key, child: MonthCard(data: data, lang: widget.lang)),
          ),
        ],
      ),
    );
  }
}
