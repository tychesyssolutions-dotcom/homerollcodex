// The one "＋ Add" on Today: a sheet with everything that can be added.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../expenses.dart';
import '../grocery.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'home_vault_screen.dart';
import 'todos_screen.dart' show editTodo;
import 'days_flow_screen.dart';
import 'expenses_screen.dart'
    show AddBillScreen, AddExpenseScreen, PaymentsScreen, openAddExpense, payBillFlow;
import 'grocery_screen.dart' show GroceryPickScreen;
import 'pay_screen.dart';
import 'vendor_form_screen.dart';
import 'voice_screen.dart';
import 'widgets.dart' show SectionLabel;
import 'today_screen.dart' show vendorNeedsRate;
import 'cards_screen.dart';
import 'contacts_screen.dart';

Future<void> showAddSheet(BuildContext context, {bool paymentsOnly = false}) async {
  final s = context.read<AppState>();
  String l(String k) => tr(s.lang, k);
  void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  // "I paid someone": straight to the helper when there is only one.
  Future<void> paid() async {
    final helpers = s.vendors.where((v) => v.worksOn(s.now()) || s.outstandingFor(v) != 0).toList();
    if (helpers.isEmpty) {
      go(const VendorFormScreen());
      return;
    }
    final owedCount = helpers.where((h) => s.outstandingFor(h) > 0.5).length;
    final v = helpers.length == 1
        ? helpers.single
        : await showModalBottomSheet<Object>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text(l('addWhoPaid'),
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  ),
                  // Month end: everyone owed, one Save.
                  if (owedCount >= 2)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white),
                        onPressed: () => Navigator.pop(ctx, 'all'),
                        icon: const Icon(Icons.done_all),
                        label: Text(l('payAllDueN').replaceAll('{n}', '$owedCount'),
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  for (final h in helpers)
                    ListTile(
                      leading: Text(workPicture(h.presetKey, h.kind),
                          style: const TextStyle(fontSize: 26)),
                      title: Text(h.fullName(s.lang),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      // What they are owed now, so the right person is easy to pick.
                      trailing: Builder(builder: (_) {
                        final due = s.outstandingFor(h);
                        if (vendorNeedsRate(h)) {
                          return Text(l('noPriceYet'),
                              style: TextStyle(fontSize: 14, color: AppColors.muted));
                        }
                        return Text(
                            due > 0.5
                                ? rupees(due.roundToDouble())
                                : due < -0.5
                                    ? l('aheadX').replaceAll('{x}', rupees((-due).roundToDouble()))
                                    : l('settledTick'),
                            style: TextStyle(
                                fontFamily: amountFont,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: due > 0.5 ? AppColors.warnText : AppColors.success));
                      }),
                      onTap: () => Navigator.pop(ctx, h),
                    ),
                ],
              ),
            ),
          );
    if (!context.mounted || v == null) return;
    if (v == 'all') {
      go(const PayAllScreen());
      return;
    }
    if (v is! Vendor) return;
    final r = await Navigator.push<Object>(
        context, MaterialPageRoute(builder: (_) => PayScreen(vendorId: v.id!)));
    // "Someone else": pick again.
    if (r == 'someoneElse' && helpers.length > 1 && context.mounted) await paid();
  }

  if (paymentsOnly) {
    final dueBills = s.billsDue
        .where((b) => !b.isCard && !b.isCardEmi && !s.loanDone(b))
        .take(2)
        .toList();
    final dueCards = s.cards
        .where((c) => s.cardNow(c).state == CardState.due)
        .take(2)
        .toList();
    final destination = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l('paidPurpose'),
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
              if (dueBills.isNotEmpty || dueCards.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final b in dueBills)
                      ActionChip(
                        avatar: Text(expenseCat(b.category).emoji),
                        label: Text(
                            '${b.fullTitle(s.lang)} · ${rupees(b.partTotal > 0 ? s.billLeft(b) : b.amount)}'),
                        onPressed: () => Navigator.pop(ctx, ('bill', b)),
                      ),
                    for (final c in dueCards)
                      ActionChip(
                        avatar: const Text('💳'),
                        label: Text('${c.cardTitle} · ${rupees(s.cardNow(c).left)}'),
                        onPressed: () => Navigator.pop(ctx, ('card', c)),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.9 /
                    MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
                children: [
                  for (final (emoji, label, target) in <(String, String, Object)>[
                    ('👥', l('payHelperChoice'), 'helper'),
                    ('⚡', l('householdBills'), 'bills'),
                    ('🧾', l('purchaseChoice'), const AddExpenseScreen()),
                    ('💳', l('cardLoanChoice'), 'cards'),
                  ])
                    Material(
                      color: AppColors.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: AppColors.line, width: 1.5),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(ctx, target),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              Text(emoji, style: const TextStyle(fontSize: 24)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 14, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SectionLabel(l('setupNew')),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (emoji, label, target) in <(String, String, Object)>[
                    ('⚡', l('recurringBill'), const AddBillScreen()),
                    ('🏦', l('loansTitle'), const LoansScreen()),
                    ('👥', l('addHelperTile'), const VendorFormScreen()),
                    ('🛒', l('groceries'),
                        GroceryPickScreen(list: GroceryList(date: ymd(s.now()), lines: []))),
                  ])
                    ActionChip(
                      avatar: Text(emoji),
                      label: Text(label),
                      onPressed: () => Navigator.pop(ctx, target),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted || destination == null) return;
    if (destination == 'helper') {
      await paid();
    } else if (destination == 'bills' || destination == 'cards') {
      await _pickBillToPay(context, s, cards: destination == 'cards');
    } else if (destination is (String, RecurringBill)) {
      if (destination.$1 == 'bill') {
        await payBillFlow(context, destination.$2);
      } else {
        await payCardFlow(context, destination.$2);
      }
    } else if (destination is Widget) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => destination));
    }
    return;
  }

  final tiles = <(String, String, VoidCallback)>[
    ('🧾', 'addExpenseTile', () => openAddExpense(context)),
    ('⚡', 'recurringBill', () => go(const AddBillScreen())),
    ('💵', 'paidHelper', paid),
    (
      '🛒',
      'groceries',
      () => go(GroceryPickScreen(list: GroceryList(date: ymd(s.now()), lines: [])))
    ),
    ('👥', 'addHelperTile', () => go(const VendorFormScreen())),
    ('✓', 'todoTile', () => editTodo(context, null)),
  ];
  final more = <(String, String, VoidCallback)>[
    ('💳', 'cardsTitle', () => go(const AddCardScreen())),
    ('🏦', 'loansTitle', () => go(const AddLoanScreen())),
    (
      '🥕',
      'vegList',
      () => go(GroceryPickScreen(list: GroceryList(kind: 'veg', date: ymd(s.now()), lines: [])))
    ),
    ('📅', 'severalDays', () => go(const DaysFlowScreen())),
    ('🎤', 'speakToTell', () => go(const VoiceScreen())),
    ('📄', 'documents', () => go(const DocForm())),
    ('📞', 'contactsTitle', () => editContact(context, null)),
    ('🧊', 'appliances', () => go(const ApplianceForm())),
  ];

  Widget grid(BuildContext sheet, Iterable<(String, String, VoidCallback)> options) =>
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95 /
            MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0), // taller with large text
        children: [
          for (final (emoji, key, onTap) in options)
            Material(
              color: AppColors.card,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: AppColors.line, width: 1.5)),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  Navigator.pop(sheet);
                  onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 30)),
                      const SizedBox(height: 6),
                      Text(l(key),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700, height: 1.25)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('addWhat'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            for (final group in [('moneyTab', tiles.take(4)), ('myHome', tiles.skip(4))]) ...[
              SectionLabel(l(group.$1)),
              grid(ctx, group.$2),
            ],
            ExpansionTile(title: Text(l('otherActions')), children: [grid(ctx, more)]),
          ],
        ),
      ),
    ),
  );
}

/// "Household bills" / "A credit card" in Record money paid: the bills
/// themselves, one tap to pay, instead of the full Payments page.
Future<void> _pickBillToPay(BuildContext context, AppState s, {required bool cards}) async {
  String l(String k) => tr(s.lang, k);
  final all = cards
      ? s.cards.toList()
      : s.bills.where((b) => !b.isCard && !b.isCardEmi && !s.loanDone(b)).toList();
  if (all.isEmpty) {
    await Navigator.push(context, MaterialPageRoute(
        builder: (_) => cards ? const AddCardScreen() : const AddBillScreen()));
    return;
  }
  final due = cards ? s.unpaidCards : s.unpaidHouseholdBills;
  // Only one card and its bill is out: straight to paying it.
  if (cards && all.length == 1 && due.length == 1) {
    await payCardFlow(context, due.single);
    return;
  }
  double amountOf(RecurringBill b) => cards
      ? s.cardNow(b).left
      : (b.partTotal > 0 ? s.billLeft(b) : b.amount);
  final rest = all.where((b) => !due.contains(b)).toList();
  final picked = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 16), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(l(cards ? 'whichCardQ' : 'whichBillQ'),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        ),
        for (final b in [...due, ...rest])
          ListTile(
            leading: Text(cards ? '💳' : expenseCat(b.category).emoji, style: const TextStyle(fontSize: 24)),
            title: Text(cards ? b.cardTitle : b.fullTitle(s.lang),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            subtitle: Text(due.contains(b)
                ? l('dueNowLabel')
                : cards
                    ? l('cardNotDueYet')
                    : shortDate(s.lang, b.nextDue(s.now()))),
            trailing: due.contains(b)
                ? Text(rupees(amountOf(b)),
                    style: TextStyle(
                        fontFamily: amountFont, fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.warnText))
                : const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(ctx, b),
          ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'list'),
          child: Text(l(cards ? 'allCardsLink' : 'allBillsLink')),
        ),
      ]),
    ),
  );
  if (!context.mounted || picked == null) return;
  if (picked == 'list') {
    await Navigator.push(context, MaterialPageRoute(
        builder: (_) => cards ? const CardsScreen() : const PaymentsScreen(initialPart: 1)));
  } else if (picked is RecurringBill) {
    if (!cards) {
      await payBillFlow(context, picked);
    } else if (due.contains(picked)) {
      await payCardFlow(context, picked);
    } else {
      // Bill not out yet: the card's page asks for the amounts first.
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const CardsScreen()));
    }
  }
}
