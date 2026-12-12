// Today's "Needs attention" (bills due, earlier bills unpaid, nudges) and
// "Next 7 days" (bills and pay days) cards.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../models.dart';
import '../nudges.dart';
import '../strings.dart';
import '../theme.dart';
import 'cards_screen.dart' show loanEmoji, noteStatementFlow, payCardFlow;
import 'expenses_screen.dart' show PaymentsScreen, paidAllFlow, payBillFlow;
import 'budgets_screen.dart' show BudgetsScreen;
import 'grocery_screen.dart' show GroceryHomeScreen;
import 'todos_screen.dart' show completeTodoFlow, editTodo, todoLine;
import '../attention.dart' show Upcoming;
import '../vault.dart' show Appliance, HomeDoc, Todo, ymKey;
import 'home_vault_screen.dart' show ApplianceScreen, DocForm, logServiceFlow;
import 'pay_screen.dart';
import 'vendor_detail_screen.dart';
import 'widgets.dart';

/// "Your monthly payments are now bills": what moved, and what was in two
/// places. Shown once; OK also clears the note on Today.
Future<void> showMovedSheet(BuildContext context, AppState s) async {
  String l(String k) => tr(s.lang, k);
  final moved = s.movedRepeats;
  final id = s.movedNoteId;
  final now = [for (final m in moved) if (m['twice'] != true) m];
  final twice = [for (final m in moved) if (m['twice'] == true) m];
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l('movedTitle'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(l('movedSub'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
          const SizedBox(height: 12),
          if (now.isNotEmpty)
            Container(
              decoration: AppDecor.card(radius: 18),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                for (final m in now)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${m['emoji']}', style: const TextStyle(fontSize: 24)),
                    title: Text('${m['name']} ${rupees((m['amount'] as num).toDouble())}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(l('movedWas')),
                    trailing: Text(l('tagAuto'),
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.success)),
                  ),
              ]),
            ),
          for (final m in twice)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.warn, width: 2),
              ),
              child: Text(l('movedTwice').replaceAll('{list}', '${m['emoji']} ${m['name']}'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx),
            child: Text(l('okGotIt'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    ),
  );
  await s.dismissNudge(id); // seen, however it was closed
}

/// "You have 2 Electricity bills — name them": each bill with names to tap.
Future<void> showNameBillsSheet(BuildContext context, AppState s, String category) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NameBillsSheet(category: category),
    );

class _NameBillsSheet extends StatefulWidget {
  const _NameBillsSheet({required this.category});
  final String category;

  @override
  State<_NameBillsSheet> createState() => _NameBillsSheetState();
}

class _NameBillsSheetState extends State<_NameBillsSheet> {
  late final List<RecurringBill> _bills =
      context.read<AppState>().bills.where((b) => b.category == widget.category).toList();
  late final Map<int, String> _names = {for (final b in _bills) b.id!: b.name};

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final c = expenseCat(widget.category);
    final labels = widget.category == 'gas'
        ? const ['Indane', 'HP', 'Bharat']
        : [for (final k in ['lblHome', 'lblParents', 'lblShop', 'lblUpstairs', 'lblOffice']) l(k)];
    final picked = _names.values.where((n) => n.isNotEmpty).map((n) => n.toLowerCase()).toList();
    final clash = picked.length != picked.toSet().length;
    final allNamed = _names.values.every((n) => n.trim().isNotEmpty);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l('nameBillsNudge').replaceAll('{n}', '${_bills.length}').replaceAll('{c}', c.name(s.lang)),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final b in _bills) ...[
            Text(
                [
                  '${c.emoji} ${b.amount > 0 ? rupees(b.amount) : c.name(s.lang)}',
                  b.everyDays > 0
                      ? l('expEveryN').replaceAll('{n}', '${b.everyDays}')
                      : l('expOnDay').replaceAll('{d}', dayNth(s.lang, b.dueDay)),
                  if (b.ref.isNotEmpty) b.refText,
                ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in {...labels, if (b.name.isNotEmpty) b.name})
                ChoiceChip(
                  label: Text(x),
                  selected: _names[b.id] == x,
                  showCheckmark: false,
                  selectedColor: AppColors.primarySoft,
                  onSelected: (_) => setState(() => _names[b.id!] = x),
                ),
            ]),
            const SizedBox(height: 14),
          ],
          if (clash)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(l('billNamesSame'),
                  style: TextStyle(color: AppColors.warn)),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white),
            onPressed: clash || !allNamed
                ? null
                : () async {
                    for (final b in _bills) {
                      if (b.name != _names[b.id]) {
                        b.name = _names[b.id]!;
                        await s.saveBill(b);
                      }
                    }
                    if (context.mounted) Navigator.pop(context);
                  },
            child: Text(l('doneBtn'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }
}

/// Does what a nudge suggests (open the helper, add the bonus...).
Future<void> runNudge(BuildContext context, AppState s, Nudge n) async {
  String l(String k) => tr(s.lang, k);
  final v = s.vendors.where((x) => x.id == n.vendorId).firstOrNull;
  switch (n.action) {
    case NudgeAction.openHelper:
      if (v == null) return;
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!)));
    case NudgeAction.addBonus:
      if (v == null) return;
      final res = await askNumber(context,
          lang: s.lang,
          title: '${l('festivalBonus')} · ${v.fullName(s.lang)}',
          label: '₹',
          initial: n.amount);
      if (res == null || res.value <= 0) return;
      await s.addPayment(v, s.currentPeriodMonth(v), res.value, PaymentKind.extra,
          note: l('festivalBonus'));
      await s.dismissNudge(n.id);
      if (context.mounted) showSaved(context, s.lang);
    case NudgeAction.openGroceries:
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const GroceryHomeScreen()));
    case NudgeAction.openBills:
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => const PaymentsScreen(initialPart: 1)));
      // The move-over note was one-time; "name your bills" stays until done.
      if (n.id.startsWith('moved')) await s.dismissNudge(n.id);
    case NudgeAction.nameBills:
      // 'name-bills-electricity-2' → electricity
      final parts = n.id.split('-');
      await showNameBillsSheet(context, s, parts.sublist(2, parts.length - 1).join('-'));
    case NudgeAction.none:
      break;
  }
}

String _dueWhen(String lang, int days) => switch (days) {
      < 0 => tr(lang, 'expLate').replaceAll('{n}', '${-days}'),
      0 => tr(lang, 'expDueToday'),
      1 => tr(lang, 'expDueTomorrow'),
      _ => tr(lang, 'expDueIn').replaceAll('{n}', '$days'),
    };

/// One row: picture, two lines, one action.
class _Row {
  _Row(this.emoji, this.tint, this.title, this.sub, this.action, this.onAction,
      {this.subColor, this.button = _Btn.saffron, this.onDismiss});
  final String emoji;
  final Color tint;
  final String title;
  final String sub;
  final String action;
  final VoidCallback onAction;
  final Color? subColor;
  final _Btn button;
  final VoidCallback? onDismiss;
}

enum _Btn { saffron, green, plain }

/// Everything that needs doing, in one card. [big]: the Simple version.
/// On Today it shows the 2 most urgent rows (so marking today stays on the
/// first screen); "See all" opens [NeedsAttentionScreen] with everything.
class NeedsAttentionCard extends StatefulWidget {
  const NeedsAttentionCard({super.key, this.big = false, this.all = false});
  final bool big;

  /// The full list (its own page).
  final bool all;

  @override
  State<NeedsAttentionCard> createState() => _NeedsAttentionCardState();
}

class _NeedsAttentionCardState extends State<NeedsAttentionCard> {
  bool get _all => widget.all;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final big = widget.big;
    final rows = <_Row>[];

    // Same kind due the same day: one row, "Paid…" asks which and how much.
    final due = s.dueBills(days: 3);
    final together = <String, List<RecurringBill>>{};
    for (final b in due) {
      if (b.partTotal > 0) continue;
      together.putIfAbsent('${b.category} ${b.daysLeft(today)}', () => []).add(b);
    }
    final grouped = <RecurringBill>{};
    for (final b in due) {
      if (grouped.contains(b)) continue;
      final d = b.daysLeft(today);
      final group = together['${b.category} $d'];
      if (group != null && group.length > 1) {
        grouped.addAll(group);
        final c = expenseCat(b.category);
        final sum = group.fold(0.0, (a, x) => a + x.amount);
        rows.add(_Row(
          c.emoji,
          const Color(0xFFFFF3E0),
          l('billsGroupRow').replaceAll('{n}', '${group.length}').replaceAll('{c}', c.name(s.lang)),
          [_dueWhen(s.lang, d), if (sum > 0) '~${rupees(sum)}'].join(' · '),
          l('paidDots'),
          () => paidAllFlow(context, group),
          subColor: d <= 1 ? AppColors.warn : null,
        ));
        continue;
      }
      final part = b.partTotal > 0;
      rows.add(_Row(
        b.isLoan ? loanEmoji[b.loanKind] ?? '🏦' : expenseCat(b.category).emoji,
        const Color(0xFFFFF3E0),
        part
            ? l('partRowTitle')
                .replaceAll('{name}', b.fullTitle(s.lang))
                .replaceAll('{x}', rupees(s.billLeft(b)))
            : b.fullTitle(s.lang),
        part
            ? [
                l('partRowSub')
                    .replaceAll('{a}', rupees(s.billPaidSoFar(b)))
                    .replaceAll('{b}', rupees(b.partTotal)),
                _dueWhen(s.lang, d),
              ].join(' · ')
            : [_dueWhen(s.lang, d), if (b.amount > 0) '~${rupees(b.amount)}'].join(' · '),
        l(part
            ? 'partPayRest'
            : big
                ? 'expPaidBig'
                : 'expPaid'),
        () => payBillFlow(context, b),
        subColor: d <= 1 ? AppColors.warn : null,
      ));
    }
    // Credit cards: the bill came (note it), or the pay-by date is near.
    // Simple shows cards due as big cards of their own (above this one).
    for (final b in big ? const <RecurringBill>[] : s.cards) {
      final c = s.cardNow(b);
      if (c.state == CardState.noteAmount) {
        rows.add(_Row(
            '📄',
            const Color(0xFFFFF3E0),
            l('alertCardOut').replaceAll('📄 ', '').replaceAll('{name}', b.cardTitle),
            l('alertCardOutBody'),
            l('cardNoteBtn'),
            () => noteStatementFlow(context, b)));
      } else if (c.state == CardState.due && c.daysLeft <= 3) {
        rows.add(_Row(
          '💳',
          const Color(0xFFFFF3E0),
          b.cardTitle,
          [
            _dueWhen(s.lang, c.daysLeft),
            rupees(c.left),
            if (b.minDue > 0 && c.paid == 0) l('cardMinX').replaceAll('{x}', rupees(b.minDue)),
          ].join(' · '),
          l('paidDots'),
          () => payCardFlow(context, b),
          subColor: c.daysLeft <= 1 ? AppColors.warn : null,
        ));
      }
    }
    // To-dos for today (or late).
    for (final x in s.todosDue) {
      rows.add(_Row(
        '✓',
        AppColors.successSoft,
        x.title,
        todoLine(s.lang, x, today),
        l('doneBtn'),
        () => completeTodoFlow(context, x),
        button: _Btn.green,
      ));
    }
    // Budgets at 80% or crossed (dismissable for the month).
    for (final (k, spent, limit) in s.budgetsNearLimit) {
      final over = spent >= limit;
      final left = DateTime(today.year, today.month + 1, 0).day - today.day;
      rows.add(_Row(
        s.budgetName(k).split(' ').first,
        AppColors.softRed,
        l(over ? 'budgetRowOver' : 'budgetRow')
            .replaceAll('{name}', s.budgetName(k).substring(s.budgetName(k).indexOf(' ') + 1))
            .replaceAll('{p}', '${(spent / limit * 100).floor()}'),
        '${rupees(spent)} / ${rupees(limit)} · ${l('daysLeftN').replaceAll('{n}', '$left')}',
        l('seeWord'),
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BudgetsScreen())),
        button: _Btn.plain,
        subColor: AppColors.warn,
        onDismiss: () => s.dismissNudge('budget-$k-${ymKey(today)}-${over ? 100 : 80}'),
      ));
    }
    // My home: services due within a week, warranties ending, renewals.
    for (final (a, d) in s.servicesDue()) {
      final n = d.difference(DateTime(today.year, today.month, today.day)).inDays;
      rows.add(_Row(
        a.emoji,
        AppColors.primarySoft,
        '${a.name} · ${l('serviceWord')}',
        _dueWhen(s.lang, n),
        l('doneBtn'),
        () => logServiceFlow(context, a, isService: true),
        button: _Btn.plain,
        subColor: n <= 1 ? AppColors.warn : null,
      ));
    }
    for (final a in s.warrantiesEnding()) {
      final n = a.warrantyDaysLeft(today)!;
      rows.add(_Row(
        a.emoji,
        AppColors.primarySoft,
        '${a.name} · ${l('warrantyEnds')}',
        l('expDueIn').replaceAll('{n}', '$n'),
        l('open'),
        () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => ApplianceScreen(id: a.id!))),
        button: _Btn.plain,
        onDismiss: () => s.dismissNudge('warranty-${a.id}-${a.warrantyUntil}'),
      ));
    }
    for (final d in s.renewalsDue()) {
      rows.add(_Row(
        d.emoji,
        AppColors.primarySoft,
        '${d.title} · ${l('renewWord')}',
        _dueWhen(s.lang, d.renewDaysLeft(today)!),
        l('open'),
        () => Navigator.push(context, MaterialPageRoute(builder: (_) => DocForm(edit: d))),
        button: _Btn.plain,
        onDismiss: () => s.dismissNudge('renew-${d.id}-${d.renewDate}'),
      ));
    }
    s.payDue.forEach((v, owed) {
      rows.add(_Row(
        workPicture(v.presetKey, v.kind),
        kindStyle(v.kind).soft,
        l('attnPay').replaceAll('{name}', v.fullName(s.lang)),
        rupees(owed),
        l('attnPayBtn'),
        () {
          final pm = s.currentPeriodMonth(v);
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      PayScreen(vendorId: v.id!, periodMonth: DateTime(pm.year, pm.month - 1))));
        },
        button: _Btn.green,
      ));
    });
    for (final n in s.nudges) {
      rows.add(_Row(
        n.icon,
        AppColors.primarySoft,
        n.text,
        '',
        l(n.action == NudgeAction.addBonus ? 'nudgeAddBonus' : 'nudgeOpen'),
        () => runNudge(context, s, n),
        button: _Btn.plain,
        onDismiss: () => s.dismissNudge(n.id),
      ));
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    final shown = _all ? rows : rows.take(2).toList();
    final hidden = rows.length - shown.length;

    Widget button(_Row r) {
      final style = switch (r.button) {
        _Btn.saffron =>
          FilledButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
        _Btn.green => FilledButton.styleFrom(
            backgroundColor: AppColors.success, foregroundColor: AppColors.onStrong),
        _Btn.plain => FilledButton.styleFrom(
            backgroundColor: AppColors.card,
            foregroundColor: AppColors.ink,
            side: BorderSide(color: AppColors.line, width: 1.5)),
      };
      return FilledButton(
        style: style.copyWith(
          minimumSize: WidgetStatePropertyAll(Size(0, big ? 52 : 40)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
          shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        ),
        onPressed: r.onAction,
        child:
            Text(r.action, style: TextStyle(fontSize: big ? 17 : 14, fontWeight: FontWeight.w700)),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 6),
        decoration: big
            ? BoxDecoration(
                color: AppColors.warnSoft,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE3B77D), width: 2),
                boxShadow: AppDecor.shadow,
              )
            : AppDecor.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // Heading and count take most of the row and shrink a
                // little rather than cut ("Needs atte…"); "See all" gets the
                // rest and shrinks too, so nothing overflows in any language.
                Expanded(
                  flex: 3,
                  child: Row(children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(l('needsAttention'),
                            maxLines: 1,
                            style: TextStyle(fontSize: big ? 19 : 15, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(
                          color: AppColors.warn, borderRadius: BorderRadius.circular(999)),
                      child: Text('${rows.length}',
                          style: TextStyle(
                              color: AppColors.dark ? Colors.black : Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
                if (hidden > 0)
                  Flexible(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => NeedsAttentionScreen(big: big))),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('${l('attnSeeAll')} ›',
                              style: TextStyle(
                                  fontSize: big ? 16 : 13.5, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) Divider(height: 1, color: AppColors.divider),
              Padding(
                padding: EdgeInsets.symmetric(vertical: big ? 10 : 8),
                child: Row(
                  children: [
                    Container(
                      width: big ? 52 : 40,
                      height: big ? 52 : 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: big ? AppColors.card : shown[i].tint,
                          borderRadius: BorderRadius.circular(12)),
                      child: ExcludeSemantics(
                          child: Text(shown[i].emoji, style: TextStyle(fontSize: big ? 28 : 20))),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(shown[i].title,
                              style: TextStyle(
                                  fontSize: big ? 17 : 14.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.35)),
                          if (shown[i].sub.isNotEmpty)
                            Text(shown[i].sub,
                                style: TextStyle(
                                    fontSize: big ? 15 : 13,
                                    fontWeight: FontWeight.w600,
                                    color: shown[i].subColor ?? AppColors.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: button(shown[i])),
                    if (shown[i].onDismiss != null)
                      IconButton(
                        tooltip: l('cancel'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close, size: 18, color: AppColors.muted),
                        onPressed: shown[i].onDismiss,
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Everything that needs doing, on its own page ("See all").
class NeedsAttentionScreen extends StatelessWidget {
  const NeedsAttentionScreen({super.key, this.big = false});
  final bool big;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(tr(s.lang, 'needsAttention'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [NeedsAttentionCard(big: big, all: true)],
      ),
    );
  }
}

/// Opens what an upcoming item is about.
void openUpcoming(BuildContext context, Upcoming u) {
  final r = u.ref;
  Widget? page;
  if (r is RecurringBill) {
    if (r.isCard || r.isCardEmi) {
      payCardFlow(context, r);
    } else {
      payBillFlow(context, r);
    }
    return;
  }
  if (r is Vendor) page = VendorDetailScreen(vendorId: r.id!);
  if (r is Appliance) page = ApplianceScreen(id: r.id!);
  if (r is HomeDoc) page = DocForm(edit: r);
  if (r is Todo) {
    editTodo(context, r);
    return;
  }
  if (page != null) Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
}

/// "Today", "Tomorrow", "In 3 days": the line under an item with no amount.
String upcomingWhen(String lang, DateTime d, DateTime now) {
  final n = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (n <= 0) return tr(lang, 'today');
  if (n == 1) return tr(lang, 'tomorrowCap');
  return tr(lang, 'inNDays').replaceAll('{n}', '$n');
}

/// Bills and pay days in the next 7 days: one swipeable row of small date
/// cards (one line however busy the week); › opens them as a list.
class UpcomingCard extends StatelessWidget {
  const UpcomingCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final items = s.upcoming;
    if (items.isEmpty) return const SizedBox.shrink();
    final total = items.fold(0.0, (a, u) => a + u.amount);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => const UpcomingScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(l('next7'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                  if (total > 0)
                    Text('${l('aboutX').replaceAll('{x}', rupees(total))} ›',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            // Grows with large text (three lines of text).
            height: 92 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final u = items[i];
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: u.ref == null ? null : () => openUpcoming(context, u),
                  child: Ink(
                  width: 128,
                  padding: const EdgeInsets.fromLTRB(12, 9, 10, 8),
                  decoration: AppDecor.card(radius: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${weekdayNames[s.lang]![u.date.weekday - 1]} ${u.date.day}',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary)),
                      const SizedBox(height: 2),
                      Text(u.emoji.isEmpty ? u.title : '${u.emoji} ${u.title}',
                          maxLines: u.amount > 0 || u.emoji.isEmpty ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      if (u.amount > 0 || u.emoji.isEmpty)
                        Text(
                            [
                              if (u.emoji.isEmpty) l('payDayLabel'),
                              if (u.amount > 0) u.approx ? '~${rupees(u.amount)}' : rupees(u.amount),
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    ],
                  ),
                  ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The next 7 days as a list (from "Next 7 days ›").
class UpcomingScreen extends StatelessWidget {
  const UpcomingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final items = s.upcoming;
    final total = items.fold(0.0, (a, u) => a + u.amount);
    return Scaffold(
      appBar: AppBar(title: Text(l('next7'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (total > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(l('aboutX').replaceAll('{x}', rupees(total)),
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: AppDecor.card(radius: 18),
            child: Column(
              children: [
                for (final u in items)
                  InkWell(
                    onTap: u.ref == null ? null : () => openUpcoming(context, u),
                    child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            children: [
                              Text('${u.date.day}',
                                  style: const TextStyle(
                                      fontFamily: amountFont,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1)),
                              Text(weekdayNames[s.lang]![u.date.weekday - 1],
                                  maxLines: 1,
                                  style: TextStyle(fontSize: 10.5, color: AppColors.muted)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(u.emoji.isEmpty ? u.title : '${u.emoji} ${u.title}',
                                  style:
                                      const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                              Text(
                                  [
                                    if (u.emoji.isEmpty) l('payDayLabel'),
                                    if (u.amount > 0)
                                      u.approx ? '~${rupees(u.amount)}' : rupees(u.amount)
                                    else
                                      upcomingWhen(s.lang, u.date, s.now()),
                                  ].join(' · '),
                                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
                            ],
                          ),
                        ),
                        if (u.ref != null) Icon(Icons.chevron_right, color: AppColors.muted),
                      ],
                    ),
                  ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
