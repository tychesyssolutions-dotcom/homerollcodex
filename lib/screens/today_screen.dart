import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'dhobi_photos.dart';
import 'calendar_screen.dart';
import 'grocery_screen.dart';
import 'cards_screen.dart' show CardsScreen;
import 'money_screen.dart' show dueWords;
import 'checkin_screen.dart' show CheckInButton;
import 'attention_cards.dart' show NeedsAttentionCard, UpcomingCard;
import '../expenses.dart' show RecurringBill;
import 'expenses_screen.dart' show ExpenseActionsRow, payBillFlow;

import '../app_state.dart';
import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../voice.dart';
import 'reports_screen.dart';
import 'settings_screen.dart' show SettingsScreen, askUserName, runBackup;
import 'voice_screen.dart';
import 'vendor_detail_screen.dart';
import 'vendor_form_screen.dart';
import 'widgets.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  @override
  void initState() {
    super.initState();
    // Last month is needed for the "less/more than last month" chip.
    final s = context.read<AppState>();
    final now = s.now();
    s.ensureMonths([DateTime(now.year, now.month - 1)]);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final vendors = s.activeVendors;
    final dateLabel =
        '${weekdayNames[s.lang]![today.weekday - 1]}, ${today.day} ${monthNames[s.lang]![today.month - 1]}';
    final pendingDhobi = vendors
        .where((v) => v.kind == VendorKind.dhobi)
        .map((v) => s.dhobiPendingFor(v))
        .fold(0.0, (a, b) => a + b);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(dateLabel, style: TextStyle(fontSize: 15, color: AppColors.muted)),
                ),
                if (s.voiceIn)
                  IconButton.outlined(
                    tooltip: l('speakToTell'),
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.successSoft,
                        side: BorderSide(color: AppColors.border),
                        minimumSize: const Size(48, 48)),
                    icon: Icon(Icons.mic, color: AppColors.success),
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const VoiceScreen())),
                  ),
                if (s.voiceOut)
                  IconButton.outlined(
                    tooltip: l('readAloud'),
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.card,
                        side: BorderSide(color: AppColors.border),
                        minimumSize: const Size(48, 48)),
                    icon: ValueListenableBuilder<bool>(
                        valueListenable: Voice.speaking,
                        builder: (_, on, __) =>
                            Icon(on ? Icons.stop_circle_outlined : Icons.volume_up_outlined)),
                    onPressed: () => Voice.toggle(voiceTotalText(s), s.lang),
                  ),
                IconButton(tooltip: l('calendar'), icon: const Icon(Icons.calendar_month_outlined),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen()))),
                const ModeToggle(),
                const SizedBox(width: 4),
                IconButton.outlined(
                  tooltip: l('settings'),
                  style: IconButton.styleFrom(
                      backgroundColor: AppColors.card,
                      side: BorderSide(color: AppColors.border),
                      minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // The greeting gets the whole width (the buttons are on the line above).
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: GreetingText(
                  greeting: s.greetingOnly(),
                  name: s.userName,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            ),
            const NameNudge(),
            const CheckInButton(),
            const SizedBox(height: 10),
            _DueCard(today: today),
            const SizedBox(height: 12),
            const ExpenseActionsRow(),
            const NeedsAttentionCard(),
            if (s.backupNudge) ...[
              const SizedBox(height: 12),
              const BackupNudge(),
            ],
            const SizedBox(height: 18),
            if (vendors.isEmpty)
              _Empty(lang: s.lang)
            else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(l('today'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                    if (vendors.any((v) => !vendorNeedsRate(v)))
                    Flexible(
                      child: Text(l('markToday'),
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Helpers being tracked get full cards; ones still without a
              // rate shrink to one-line rows at the bottom.
              for (final v in vendors.where((v) => !vendorNeedsRate(v))) ...[
                _VendorCard(vendor: v),
                const SizedBox(height: 10),
              ],
              if (vendors.any(vendorNeedsRate)) ...[
                _SetupGroup(vendors: vendors.where(vendorNeedsRate).toList()),
                const SizedBox(height: 10),
              ],
              if (pendingDhobi > 0)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.warnSoft,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: AppColors.dark ? AppColors.border : const Color(0xFFE3B77D)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lightbulb_outline, color: AppColors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(l('dhobiPendingNote').replaceAll('{n}', qtyText(pendingDhobi)),
                            style: TextStyle(fontSize: 14, color: AppColors.warnText)),
                      ),
                    ],
                  ),
                ),
            ],
            // After the helpers: marking today stays on the first screen.
            const UpcomingCard(),
          ],
        ),
      ),
    );
  }
}

Future<void> showDues(BuildContext context, AppState s) async {
  // A screen to open, or a household bill to pay (as Reports does).
  final route = await showModalBottomSheet<Object>(context: context, showDragHandle: true,
    builder: (ctx) => SafeArea(child: ListView(shrinkWrap: true, children: [
      ListTile(title: Text(tr(s.lang, 'allDueTitle'), style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Text(rupees(s.allDueNow()), style: const TextStyle(fontWeight: FontWeight.w700))),
      for (final v in s.vendors)
        if (s.outstandingFor(v) > 0)
          ListTile(leading: Text(workPicture(v.presetKey, v.kind)), title: Text(v.fullName(s.lang)),
              trailing: Text(rupees(s.outstandingFor(v))), onTap: () =>
              Navigator.pop(ctx, VendorDetailScreen(vendorId: v.id!))),
      for (final g in s.groceries)
        if (!g.paid && g.amount > 0)
          ListTile(leading: Text(g.isVeg ? '🥕' : '🛒'),
            title: Text(tr(s.lang, g.isVeg ? 'vegList' : 'groceries')),
            subtitle: Text(shortDate(s.lang, DateTime.parse(g.spendDate))),
            trailing: Text(rupees(g.amount)), onTap: () => Navigator.pop(ctx, GroceryListScreen(list: g))),
      for (final b in s.unpaidHouseholdBills)
        ListTile(leading: const Text('🧾'), title: Text(b.fullTitle(s.lang)),
            subtitle: Text(dueWords(s, b.nextDue(s.now()))),
            trailing: Text(rupees(b.partTotal > 0 ? s.billLeft(b) : b.amount)),
            onTap: () => Navigator.pop(ctx, b)),
      for (final c in s.unpaidCards)
        ListTile(leading: const Text('💳'), title: Text(c.cardTitle),
            subtitle: Text(dueWords(s, s.cardNow(c).due, payBy: true)),
            trailing: Text(rupees(s.cardNow(c).left)),
            onTap: () => Navigator.pop(ctx, const CardsScreen())),
      if (s.allDueNow() <= 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Text(tr(s.lang, 'nothingDueNow'),
              style: TextStyle(color: AppColors.muted, fontSize: 15)),
        ),
    ])));
  if (!context.mounted || route == null) return;
  if (route is RecurringBill) {
    await payBillFlow(context, route);
  } else if (route is Widget) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => route));
  }
}

class _DueCard extends StatelessWidget {
  const _DueCard({required this.today});
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final due = s.allDueNow();

    // Compare spend so far with last month up to the same day is noisy;
    // compare with last month's full spend only once it is loaded.
    final last = DateTime(today.year, today.month - 1);
    String? compare;
    if (s.isMonthLoaded(last)) {
      final lastSpend = s.totalSpend(last);
      // Bills count once and helpers at their whole month; only everyday
      // spending is stretched (rent paid on the 5th is not ×6).
      final projected = s.projectedSpend(today);
      final diff = projected == null ? 0.0 : roundRupees(projected - lastSpend);
      if (projected != null && lastSpend > 0 && diff.abs() >= 1) {
        compare = tr(s.lang, diff < 0 ? 'vsLastMonthLess' : 'vsLastMonthMore')
            .replaceAll('{x}', rupees(diff.abs().roundToDouble()));
      }
    }
    final monthSpend = s.totalSpend(today);
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => showDues(context, s),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.receipt_long_outlined, color: AppColors.gold, size: 15),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(l('dueToPay'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: AppColors.gold,
                                      fontSize: 11.5,
                                      letterSpacing: s.lang == 'en' ? 1.1 : 0,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(rupees(due),
                              style: const TextStyle(
                                  fontFamily: amountFont,
                                  color: Colors.white,
                                  fontSize: 34,
                                  height: 1.1,
                                  letterSpacing: -0.6,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(height: 2),
                        Text(l('breakdownLink'),
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
              Container(width: 1, height: 64, color: Colors.white.withValues(alpha: 0.22)),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l('spentSoFar').toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: AppColors.gold,
                                fontSize: 11.5,
                                letterSpacing: s.lang == 'en' ? 1.1 : 0,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(rupees(monthSpend.roundToDouble()),
                              style: const TextStyle(
                                  fontFamily: amountFont,
                                  color: Colors.white,
                                  fontSize: 34,
                                  height: 1.1,
                                  letterSpacing: -0.6,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                            s.paidOutIn(today) > 0
                                ? '${l('paidOutShort').replaceAll('{x}', rupees(s.paidOutIn(today).roundToDouble()))} · ${l('reportsLink')}'
                                : l('reportsLink'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (compare != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip('${l('estimatedSpend')} · $compare'),
              ],
            ),
          ],
          const BudgetBar(),
        ],
      ),
    );
  }

  Widget _chip(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text, style: const TextStyle(color: Color(0xFFFFF8EF), fontSize: 13)),
      );
}

/// "Last backup was N days ago" with Back up now / Later.
class BackupNudge extends StatelessWidget {
  const BackupNudge({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final days = s.daysSinceBackup;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
      decoration: BoxDecoration(
        color: AppColors.warnSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.dark ? AppColors.border : const Color(0xFFE3B77D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_upload_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    days == null
                        ? l('backupNudgeNever')
                        : l('backupNudgeDays').replaceAll('{n}', '$days'),
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.warnText)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 2),
            child: Text(l('backupNudgeSub'),
                style: TextStyle(fontSize: 13, color: AppColors.warnText)),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: s.snoozeBackup, child: Text(l('later'))),
              const SizedBox(width: 4),
              FilledButton(
                onPressed: () => runBackup(context, s),
                child: Text(l('backupNow')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.lang});
  final String lang;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(tr(lang, 'noVendors'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(tr(lang, 'addFirst'),
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const VendorFormScreen())),
              icon: const Icon(Icons.add),
              label: Text(tr(lang, 'addHelper')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Square tinted icon for a helper kind.
class KindIcon extends StatelessWidget {
  const KindIcon(this.kind, {super.key, this.size = 48, this.preset = '', this.color});
  final VendorKind kind;
  final double size;
  final String preset;

  /// The helper's own colour (see [helperColor]); the kind's colour if null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final k = kindStyle(kind);
    final soft = color == null ? k.soft : color!.withValues(alpha: 0.15);
    // A picture only: TalkBack reads the helper's name next to it instead.
    return ExcludeSemantics(
        child: Container(
      width: size,
      height: size,
      // Tinted squircle with a light top edge and the helper's colour as a
      // soft rim (premium look; still tells helpers apart).
      decoration: BoxDecoration(
          gradient:
              LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            Color.alphaBlend(Colors.white.withValues(alpha: AppColors.dark ? 0.04 : 0.35), soft),
            soft
          ]),
          borderRadius: BorderRadius.circular(size * 0.33),
          border:
              color == null ? null : Border.all(color: color!.withValues(alpha: 0.55), width: 1.5)),
      alignment: Alignment.center,
      child: Text(workPicture(preset, kind), style: TextStyle(fontSize: size * 0.55, height: 1.1)),
    ));
  }
}

/// No salary or price yet: nothing can be counted for this helper.
bool vendorNeedsRate(Vendor v) => switch (v.kind) {
      VendorKind.staff => v.salary <= 0,
      _ => v.rate <= 0,
    };

/// "Finish setting up": one short row per helper that still needs a rate.
class _SetupGroup extends StatelessWidget {
  const _SetupGroup({required this.vendors});
  final List<Vendor> vendors;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Text(l('finishSetup').replaceAll('{n}', '${vendors.length}'),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: s.lang == 'en' ? 0.8 : 0,
                  color: AppColors.muted)),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: [
            for (var i = 0; i < vendors.length; i++) ...[
              if (i > 0) Divider(height: 1, color: AppColors.divider),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: vendors[i], toPrice: true))),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Text(workPicture(vendors[i].presetKey, vendors[i].kind),
                          style: const TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(vendors[i].fullName(s.lang),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          Text(
                              l(vendors[i].kind == VendorKind.staff
                                  ? 'setupSalarySub'
                                  : 'setupPriceSub'),
                              style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                        ]),
                      ),
                      Text(l(vendors[i].kind == VendorKind.staff ? 'setSalaryCta' : 'setPriceCta'),
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary)),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ],
    );
  }
}

class _VendorCard extends StatelessWidget {
  const _VendorCard({required this.vendor});
  final Vendor vendor;

  bool get _needsRate => vendorNeedsRate(vendor);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final bill = s.currentBill(vendor);
    final owed = s.outstandingFor(vendor); // includes earlier unpaid bills

    String subtitle;
    switch (vendor.kind) {
      case VendorKind.delivery:
        subtitle = vendor.isVisit
            ? '${qtyText(bill.units)} ${l('visitsWord')} · ${rupees(bill.gross)} ${l('thisMonth')}'
            : '${l('asUsual')}: ${qtyLabel(vendor.defaultQty)} ${vendor.unitText(s.lang)} · ${rupees(bill.gross)} ${l('thisMonth')}';
        break;
      case VendorKind.staff:
        subtitle =
            '${l('leavesOf').replaceAll('{n}', qtyText(bill.absences)).replaceAll('{m}', qtyText(bill.paidLeaves))} · ${owed < 0 ? l('aheadBy').replaceAll('{x}', rupees(-owed)) : rupees(owed)}';
        break;
      case VendorKind.fixed:
        subtitle = '${l('fixedAuto')} · ${rupees(vendor.rate)}';
        break;
      case VendorKind.dhobi:
        subtitle =
            '${qtyText(s.dhobiPendingFor(vendor))} ${l('pending')} · ${rupees(bill.gross)} ${l('thisMonth')}';
        break;
    }

    // Not started yet: nothing to mark or pay until their first day.
    final waiting = !s.hasStarted(vendor);
    if (waiting) {
      subtitle = l('startsOn').replaceAll('{d}', shortDate(s.lang, DateTime.parse(vendor.startDate)));
    }

    final compact = vendor.kind == VendorKind.delivery || vendor.kind == VendorKind.fixed;

    final header = Row(
      children: [
        KindIcon(vendor.kind, preset: vendor.presetKey, color: helperColor(vendor.id)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(vendor.displayName(s.lang),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                  // Straight to the edit page (no need to open the helper
                  // page first). Big enough to tap, quiet to look at.
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: l('editHelperTip'),
                      padding: EdgeInsets.zero,
                      iconSize: 20,
                      icon: Icon(Icons.edit_outlined, color: AppColors.muted),
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: vendor))),
                    ),
                  ),
                ],
              ),
              if (vendor.person.isNotEmpty)
                Text(vendor.personIn(s.lang),
                    style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.ink)),
              if (s.entryFor(vendor, today) == null && !waiting && !vendor.isOffDay(today) &&
                  !(vendor.isVisit && vendor.workDays == 0 && vendor.weeklyOff == 0) &&
                  (vendor.kind == VendorKind.staff || vendor.kind == VendorKind.delivery))
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.warnSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(l('assumedDay'),
                        style: TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.warnText)),
                  ),
                ),
              Text(subtitle, style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ),
        ),
        // Today's price, shown first (point 8).
        if (!waiting &&
            !_needsRate &&
            (vendor.kind == VendorKind.delivery || vendor.kind == VendorKind.staff))
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(rupees(s.todayAmount(vendor)),
                    style: const TextStyle(
                        fontFamily: amountFont, fontSize: 20, fontWeight: FontWeight.w700)),
                Text(l('todayPay'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
        if (vendor.paysDaily)
          // Paid on delivery: nothing to settle at month end.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.successSoft,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(l('paysDailyBadge'),
                style:
                    TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.success)),
          )
      ],
    );

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: vendor.id!))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (_needsRate) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: vendor, toPrice: true))),
                  icon: const Icon(Icons.currency_rupee),
                  label: Text(vendor.kind == VendorKind.staff
                      ? l('salary')
                      : vendor.kind == VendorKind.fixed
                          ? l('monthlyAmount')
                          : vendor.kind == VendorKind.dhobi
                              ? l('ratePerPiece')
                              : l('ratePerUnit')),
                ),
                const SizedBox(height: 6),
                NotNeededButton(vendor: vendor),
              ] else if (vendor.kind != VendorKind.fixed && !waiting) ...[
                SizedBox(height: compact ? 10 : 12),
                _actions(context, s, today),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, AppState s, DateTime today) {
    String l(String k) => tr(s.lang, k);
    final entry = s.entryFor(vendor, today);

    Future<void> record(DayStatus status, {double? qty}) async {
      final before = entry;
      final totalBefore = s.totalDueNow();
      await s.setDay(vendor, today, status, qty: qty);
      final diff = s.totalDueNow() - totalBefore;
      final change = diff.abs() < 0.5
          ? ''
          : l(diff > 0 ? 'totalUp' : 'totalDown').replaceAll('{x}', rupees(diff.abs()));
      s.sayDay(vendor, status);
      if (!context.mounted) return;
      final what = l(switch (status) {
        DayStatus.came => 'came',
        DayStatus.skipped => 'absent',
        DayStatus.halfDay => 'halfDay',
        DayStatus.paidLeave => 'paidLeave',
        DayStatus.unpaidLeave => 'unpaidLeave',
        DayStatus.holiday => 'holiday',
        _ => 'saved',
      });
      final head = '✓ ${vendor.displayName(s.lang)} · $what';
      showSaved(context, s.lang, text: change.isEmpty ? head : '$head · $change', onUndo: () {
        if (before == null) {
          s.clearDay(vendor, today);
        } else {
          s.setDay(vendor, today, before.status, qty: before.qty, note: before.note);
        }
      });
    }

    switch (vendor.kind) {
      case VendorKind.delivery:
        // Not one of their days (e.g. water comes Mon/Thu only): nothing today.
        final offToday = entry == null && vendor.isOffDay(today);
        final qty = entry == null
            ? (offToday ? 0.0 : vendor.defaultQty)
            : (entry.status == DayStatus.came ? entry.qty : 0.0);
        final step = vendor.qtyStep;
        // Per visit (gardener, car wash): came or not, no amounts.
        if (vendor.isVisit) {
          final came = qty > 0;
          Widget btn(bool on, String text, Color color, Color soft, VoidCallback tap) => Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: on ? soft : AppColors.card,
                    foregroundColor: on ? color : AppColors.ink,
                    side: BorderSide(color: on ? color : AppColors.line, width: on ? 2 : 1),
                  ),
                  onPressed: on ? null : tap,
                  child: Text(on ? '$text ✓' : text,
                      style: TextStyle(color: on ? color : AppColors.ink)),
                ),
              );
          return Row(children: [
            btn(entry != null && came, l('came'), AppColors.success, AppColors.successSoft,
                () => record(DayStatus.came, qty: 1)),
            const SizedBox(width: 8),
            btn(entry != null && !came, offToday ? l('notTheirDay') : l('notToday'), AppColors.warn,
                AppColors.softRed, () => record(DayStatus.skipped, qty: 0)),
          ]);
        }
        return Row(
          children: [
            _RoundButton(
              icon: Icons.remove,
              label: '-',
              onPressed: qty <= 0
                  ? null
                  : () {
                      final next = roundRupees(qty - step);
                      record(next <= 0 ? DayStatus.skipped : DayStatus.came,
                          qty: next <= 0 ? 0 : next);
                    },
            ),
            Expanded(
              child: Text(
                offToday
                    ? l('notTheirDay')
                    : qty <= 0
                        ? l('skip')
                        : '${qtyLabel(qty)} ${vendor.unitText(s.lang)}',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: offToday ? 16 : 20,
                    fontWeight: FontWeight.w700,
                    color: offToday
                        ? AppColors.muted
                        : qty <= 0
                            ? AppColors.warn
                            : AppColors.ink),
              ),
            ),
            _RoundButton(
              icon: Icons.add,
              label: '+',
              onPressed: () => record(DayStatus.came, qty: roundRupees(qty + step)),
            ),
            const SizedBox(width: 10),
            if (qty > 0)
              Flexible(
                child: OutlinedButton(
                  onPressed: () => record(DayStatus.skipped, qty: 0),
                  child: Text(l('skip')),
                ),
              )
            else
              Flexible(
                child: FilledButton(
                  onPressed: () => record(DayStatus.came, qty: vendor.defaultQty),
                  child: Text(l('came')),
                ),
              ),
          ],
        );

      case VendorKind.staff:
        final isOff = vendor.isOffDay(today) && entry == null;
        final status = entry?.status ?? (isOff ? DayStatus.holiday : DayStatus.came);
        Widget choice(DayStatus st, String label, Color color, Color soft) {
          final on = entry != null && status == st;
          return Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                backgroundColor: on ? soft : AppColors.card,
                foregroundColor: on ? color : AppColors.ink,
                side: BorderSide(color: on ? color : AppColors.line, width: on ? 2 : 1),
              ),
              onPressed: on ? null : () => record(st),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(on ? '$label ✓' : label,
                    style: TextStyle(color: on ? color : AppColors.ink)),
              ),
            ),
          );
        }

        // Weekly off: absent / half day make no sense. Only "came on the off
        // day" (or back to off).
        final offDay = vendor.isOffDay(today);
        if (offDay) {
          final came = status == DayStatus.came;
          return Row(
            children: [
              Expanded(
                child: Text(l('notTheirDay'),
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.muted)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: came ? AppColors.successSoft : AppColors.card,
                  foregroundColor: came ? AppColors.success : AppColors.ink,
                  side: BorderSide(
                      color: came ? AppColors.success : AppColors.line, width: came ? 2 : 1),
                ),
                onPressed: () async {
                  if (came) {
                    await s.clearDay(vendor, today);
                  } else {
                    await record(DayStatus.came);
                  }
                },
                child: Text(came ? '${l('workedOnOff')} ✓' : l('workedOnOff')),
              ),
            ],
          );
        }

        final extra = status == DayStatus.paidLeave ||
            status == DayStatus.holiday ||
            status == DayStatus.unpaidLeave;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                choice(DayStatus.came, l('came'), AppColors.success, AppColors.successSoft),
                const SizedBox(width: 8),
                choice(DayStatus.skipped, l('absent'), AppColors.warn, AppColors.softRed),
                const SizedBox(width: 8),
                choice(DayStatus.halfDay, l('halfDay'), AppColors.primary, AppColors.primarySoft),
                PopupMenuButton<DayStatus>(
                  tooltip: l('markDay'),
                  onSelected: (st) => record(st),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: DayStatus.unpaidLeave, child: Text(l('unpaidLeave'))),
                    PopupMenuItem(value: DayStatus.paidLeave, child: Text(l('paidLeave'))),
                    PopupMenuItem(value: DayStatus.holiday, child: Text(l('holiday'))),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                        enabled: false,
                        child: SizedBox(
                            width: 220,
                            child: Text(l('unpaidLeaveHelp'),
                                style: TextStyle(fontSize: 12.5, color: AppColors.muted)))),
                  ],
                  child: const SizedBox(width: 48, height: 50, child: Icon(Icons.more_vert)),
                ),
              ],
            ),
            if (extra) ...[
              const SizedBox(height: 6),
              Text(
                  '${l(switch (status) {
                    DayStatus.paidLeave => 'paidLeave',
                    DayStatus.unpaidLeave => 'unpaidLeave',
                    _ => 'holiday'
                  })}${isOff ? ' · ${l('weeklyOffLabel')}' : ''}',
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ],
          ],
        );

      case VendorKind.fixed:
        return const SizedBox.shrink();

      case VendorKind.dhobi:
        return DhobiButtons(vendor: vendor);
    }
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
        tooltip: label,
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          backgroundColor: AppColors.ground,
          side: BorderSide(color: AppColors.line),
        ),
        onPressed: onPressed,
        icon: Icon(icon),
      );
}

/// "Not needed": for a helper that was added but never set up. Removes it
/// from Today (deleted if nothing was ever paid, otherwise stopped, so the
/// history stays). The setup list can be added again from "Add helper".
class NotNeededButton extends StatelessWidget {
  const NotNeededButton({super.key, required this.vendor, this.big = false});
  final Vendor vendor;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    String l(String k) => tr(s.lang, k);
    return TextButton.icon(
      style: TextButton.styleFrom(
          foregroundColor: AppColors.muted, minimumSize: Size.fromHeight(big ? 52 : 44)),
      icon: const Icon(Icons.visibility_off_outlined),
      label: Text(l('notNeeded'), style: TextStyle(fontSize: big ? 17 : 15)),
      onPressed: () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            content: Text(l('notNeededQ').replaceAll('{name}', vendor.fullName(s.lang)),
                style: const TextStyle(fontSize: 18, height: 1.5)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true), child: Text(l('notNeededYes'))),
            ],
          ),
        );
        if (ok != true) return;
        if (await s.paymentCount(vendor) == 0) {
          if (!context.mounted) return;
          final messenger = ScaffoldMessenger.of(context);
          final undo = await s.deleteVendorUndoable(vendor);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(tr(s.lang, 'helperDeleted')),
              duration: const Duration(seconds: 8),
              persist: false,
              action: SnackBarAction(label: tr(s.lang, 'undo'), onPressed: undo),
            ));
        } else {
          final t = s.now();
          await s.stopVendor(vendor, DateTime(t.year, t.month, t.day - 1));
        }
      },
    );
  }
}

/// Quick switch between the Simple and Full versions, on Today.
class ModeToggle extends StatelessWidget {
  const ModeToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    // A small pill naming the OTHER version: tap to switch.
    return Tooltip(
      message: l('appType'),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: AppColors.card,
          side: BorderSide(color: AppColors.border),
          shape: const StadiumBorder(),
        ),
        onPressed: () => s.setSimpleMode(!s.simpleMode),
        icon: const Icon(Icons.swap_horiz, size: 20),
        label: Text(l(s.simpleMode ? 'fullTitle' : 'simpleTitle'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Once, on Today: "Tell us your name" so the greeting can use it.
class NameNudge extends StatelessWidget {
  const NameNudge({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (!s.askNameOnToday) return const SizedBox.shrink();
    String l(String k) => tr(s.lang, k);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card(
        child: ListTile(
          leading: const Text('👋', style: TextStyle(fontSize: 28)),
          title: Text(l('yourNameHint'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          onTap: () => askUserName(context, s),
          trailing: IconButton(
            tooltip: l('cancel'),
            icon: const Icon(Icons.close),
            onPressed: s.hideNameNudge,
          ),
        ),
      ),
    );
  }
}

/// "Safe to spend" on the total card: this month's spending against the
/// budget set in Settings. Nothing when no budget is set.
class BudgetBar extends StatelessWidget {
  const BudgetBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final budget = s.monthlyBudget;
    if (budget <= 0) return const SizedBox.shrink();
    String l(String k) => tr(s.lang, k);
    final t = s.now();
    final spent = s.totalSpend(DateTime(t.year, t.month));
    final left = budget - spent;
    final frac = (spent / budget).clamp(0.0, 1.0);
    const light = Color(0xFFFFF8EF);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A marigold bar on the saffron card.
          Container(
            height: 7,
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6)),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: frac,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: LinearGradient(
                      colors: left < 0
                          ? const [Color(0xFFFFB4A8), Color(0xFFFFD2CA)]
                          : const [Color(0xFFF3C77A), Color(0xFFFFE8B8)]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
              left >= 0
                  ? l('budgetLeft')
                      .replaceAll('{x}', rupees(left))
                      .replaceAll('{b}', rupees(budget))
                  : l('budgetOver').replaceAll('{x}', rupees(-left)),
              style: const TextStyle(color: light, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// What Read aloud says: the same "still to pay" total the screen shows
/// (helpers, groceries, household bills and cards).
String voiceTotalText(AppState s) =>
    tr(s.lang, 'voiceTotal').replaceAll('{x}', rupees(s.allDueNow()));
