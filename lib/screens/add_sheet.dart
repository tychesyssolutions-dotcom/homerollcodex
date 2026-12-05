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
    final v = helpers.length == 1
        ? helpers.single
        : await showModalBottomSheet<Vendor>(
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
                  for (final h in helpers)
                    ListTile(
                      leading: Text(workPicture(h.presetKey, h.kind),
                          style: const TextStyle(fontSize: 26)),
                      title: Text(h.fullName(s.lang),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      // What they are owed now, so the right person is easy to pick.
                      trailing: Builder(builder: (_) {
                        final due = s.outstandingFor(h);
                        return Text(
                            due > 0.5
                                ? rupees(due.roundToDouble())
                                : due < -0.5
                                    ? '+${rupees((-due).roundToDouble())}'
                                    : '✓',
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
    if (v != null && context.mounted) go(PayScreen(vendorId: v.id!));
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
                    ('⚡', l('householdBills'), const PaymentsScreen(initialPart: 1)),
                    ('🧾', l('purchaseChoice'), const AddExpenseScreen()),
                    ('💳', l('cardLoanChoice'), const CardsScreen()),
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
