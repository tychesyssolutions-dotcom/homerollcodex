import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'calendar_screen.dart';
import 'checkin_screen.dart' show CheckInButton;
import 'dhobi_photos.dart' show DhobiButtons;
import 'attention_cards.dart' show NeedsAttentionCard;
import 'cards_screen.dart' show SimpleCardsDue;
import 'expenses_screen.dart' show BigExpenseButton;

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widget_sync.dart' show todayStatus;
import '../voice.dart';
import 'today_screen.dart'
    show showDues, BackupNudge, BudgetBar, KindIcon, ModeToggle, NameNudge, NotNeededButton, voiceTotalText;
import 'voice_screen.dart';
import 'vendor_detail_screen.dart';
import 'vendor_form_screen.dart';
import 'quick_setup_screen.dart';
import 'settings_screen.dart' show SettingsScreen;
import 'widgets.dart';

/// Today, Simple version: one total, and one big card per helper with ONE
/// big button (came ✓ / didn't come). Everything else is on the helper page.
class SimpleTodayScreen extends StatelessWidget {
  const SimpleTodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final vendors = s.activeVendors;
    // The same "Still to pay" as Full mode (helpers, groceries, bills, cards).
    final total = s.allDueNow();

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            Row(
              children: [
                Expanded(
                  child: GreetingText(
                      greeting: s.greetingOnly(),
                      name: s.userName,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                ),
                const ModeToggle(),
                IconButton(
                  tooltip: l('calendar'),
                  icon: const Icon(Icons.calendar_month_outlined),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const CalendarScreen())),
                ),
                IconButton(
                  tooltip: l('settings'),
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                ),
              ],
            ),
            Text(
                '${weekdayNames[s.lang]![today.weekday - 1]}, ${today.day} ${monthNames[s.lang]![today.month - 1]}',
                style: TextStyle(fontSize: 17, color: AppColors.muted)),
            Row(
              children: [
                Expanded(
                  child: Text(l('today'),
                      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                ),
                if (s.voiceOut)
                  // Labelled, so it is clear what the round button does.
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                    onPressed: () => Voice.toggle(_summary(s), s.lang),
                    icon: ValueListenableBuilder<bool>(
                        valueListenable: Voice.speaking,
                        builder: (_, on, __) =>
                            Icon(on ? Icons.stop_circle_outlined : Icons.volume_up_outlined, size: 26)),
                    label: Text(l('readAloud'), style: const TextStyle(fontSize: 16)),
                  ),
              ],
            ),
            const NameNudge(),
            const CheckInButton(),
            const SizedBox(height: 10),
            HeroCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(onPressed: () => showDues(context, s), child: Text(l('allDueTitle'),
                            style: TextStyle(fontSize: 18, color: AppColors.gold))),
                      ),
                      // Big amounts with large text on a small phone: shrink,
                      // never overflow.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(rupees(total),
                              style: const TextStyle(
                                  fontFamily: amountFont,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                        ),
                      ),
                    ],
                  ),
                  const BudgetBar(),
                ],
              ),
            ),
            if (s.backupNudge) ...[
              const SizedBox(height: 12),
              const BackupNudge(),
            ],
            const SizedBox(height: 14),
            const BigExpenseButton(),
            const SimpleCardsDue(),
            const NeedsAttentionCard(big: true),
            const SizedBox(height: 14),
            if (vendors.isEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const VendorFormScreen())),
                icon: const Icon(Icons.add),
                label: Text(l('addHelper'), style: const TextStyle(fontSize: 19)),
              )
            else ...[
              for (final v in vendors) ...[
                _SimpleCard(vendor: v),
                const SizedBox(height: 12),
              ],
              if (s.voiceIn) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: AppColors.onStrong,
                      minimumSize: const Size.fromHeight(64)),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const VoiceScreen())),
                  icon: const Icon(Icons.mic, size: 30),
                  label: Text(l('speakToTell'), style: const TextStyle(fontSize: 20)),
                ),
                const SizedBox(height: 12),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(l('simpleHint'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: AppColors.muted)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What 🔊 reads on Today: the total, then each helper today.
String _summary(AppState s) {
  String l(String k) => tr(s.lang, k);
  final today = s.now();
  final parts = <String>[
    voiceTotalText(s),
  ];
  for (final v in s.activeVendors) {
    if (v.kind != VendorKind.delivery && v.kind != VendorKind.staff) continue;
    if (!s.hasStarted(v)) continue;
    final st = todayStatus(v, s.entryFor(v, today), today);
    parts.add(
        '${v.displayName(s.lang)} ${l(st == DayStatus.came ? 'came' : (v.kind == VendorKind.staff ? 'absent' : 'skip'))}');
  }
  return parts.join('. ');
}

class _SimpleCard extends StatelessWidget {
  const _SimpleCard({required this.vendor});
  final Vendor vendor;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = vendor;
    final today = s.now();
    final owed = s.outstandingFor(v);
    final noPrice = priceOn(v, today) == 0 && v.rateChanges.isEmpty;

    final waiting = !s.hasStarted(v);
    final sub = waiting
        ? l('startsOn').replaceAll('{d}', shortDate(s.lang, DateTime.parse(v.startDate)))
        : noPrice
        ? l(v.kind == VendorKind.staff ? 'salaryNotSet' : 'noRateYet')
        : owed > 0
            ? l('payLeft').replaceAll('{x}', rupees(owed))
            : owed < 0
                ? l('payExtra').replaceAll('{x}', rupees(-owed))
                : l('payAllDone');

    // The one big button: came ✓ / didn't come (or the weekly off).
    Widget? action;
    if (noPrice) {
      action = FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(120, 60)),
        // Straight to the full helper edit screen (rate, days, leaves, start date).
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => VendorFormScreen(vendor: v, toPrice: true))),
        child: Text(l(v.kind == VendorKind.staff ? 'setSalaryBtn' : 'tellRate'), style: const TextStyle(fontSize: 17)),
      );
    }
    // Two clear buttons: came / didn't come. The chosen one is filled.
    Widget? twoButtons;
    if (!waiting && !noPrice && (v.kind == VendorKind.delivery || v.kind == VendorKind.staff)) {
      final entry = s.entryFor(v, today);
      final st = todayStatus(v, entry, today);
      final off = st == DayStatus.holiday && entry == null;
      final came = st == DayStatus.came;

      Future<void> mark(DayStatus to) async {
        final before = entry;
        final totalBefore = s.totalDueNow();
        if (to == DayStatus.came && (entry == null || off)) {
          // Back to "as usual" (on a weekly off, record that they came).
          if (off) {
            await s.setDay(v, today, DayStatus.came);
          } else {
            await s.clearDay(v, today);
          }
        } else if (to == DayStatus.came) {
          await s.clearDay(v, today);
        } else {
          await s.setDay(v, today, DayStatus.skipped);
        }
        // Show (and say) how the total moved: "మొత్తం ₹80 తగ్గింది".
        final diff = s.totalDueNow() - totalBefore;
        final change = diff.abs() < 0.5
            ? (to == DayStatus.came ? '' : l('noCutLeave'))
            : l(diff > 0 ? 'totalUp' : 'totalDown').replaceAll('{x}', rupees(diff.abs()));
        final who = v.whoIn(s.lang);
        final what =
            l(to == DayStatus.came ? 'came' : (v.kind == VendorKind.staff ? 'absent' : 'skip'));
        s.say('$who $what. $change');
        if (!context.mounted) return;
        showSaved(context, s.lang, text: change.isEmpty ? null : '✓ $change', onUndo: () {
          if (before == null) {
            s.clearDay(v, today);
          } else {
            s.setDay(v, today, before.status, qty: before.qty, note: before.note);
          }
        });
      }

      Widget btn(String text, bool on, Color c, Color soft, VoidCallback tap) => Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                backgroundColor: on ? c : AppColors.card,
                foregroundColor: on ? AppColors.onStrong : c,
                side: BorderSide(color: c, width: 2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              onPressed: tap,
              child: Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            ),
          );

      twoButtons = Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (off)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child:
                    Text(l('notTheirDay'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
              ),
            Row(
              children: [
                btn(came ? '${l('came')} ✓' : l('came'), came, AppColors.success,
                    AppColors.successSoft, () => mark(DayStatus.came)),
                const SizedBox(width: 10),
                btn(
                    !came && !off
                        ? '${l(v.kind == VendorKind.staff ? 'absent' : 'skip')} ✓'
                        : l(v.kind == VendorKind.staff ? 'absent' : 'skip'),
                    !came && !off,
                    AppColors.warn,
                    AppColors.softRed,
                    // Not their day anyway: say so instead of doing nothing.
                    () => off
                        ? (ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                              key: const Key('offDayNote'), content: Text(l('notTheirDay')))))
                        : mark(DayStatus.skipped)),
              ],
            ),
            // Milk / water that came: how much today, with big − and +.
            if (came && v.kind == VendorKind.delivery && !v.isVisit) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  _round(Icons.remove, l('less'), () async {
                    final q = (entry?.qty ?? v.defaultQty);
                    final step = v.qtyStep;
                    if (q - step <= 0) return;
                    await s.setDay(v, today, DayStatus.came, qty: q - step);
                  }),
                  Expanded(
                    child: Text('${qtyLabel(entry?.qty ?? v.defaultQty)} ${v.unitText(s.lang)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  ),
                  _round(Icons.add, l('more'), () async {
                    final q = (entry?.qty ?? v.defaultQty);
                    final step = v.qtyStep;
                    await s.setDay(v, today, DayStatus.came, qty: q + step);
                  }),
                ],
              ),
            ],
          ],
        ),
      );
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  KindIcon(v.kind, size: 56, preset: v.presetKey, color: helperColor(v.id)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.displayName(s.lang),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                        if (v.person.isNotEmpty)
                          Text(v.personIn(s.lang),
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        Text(sub, style: TextStyle(fontSize: 15, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  // Today's price at the top right, same place as the Full version.
                  if (!noPrice && s.hasStarted(v) && (v.kind == VendorKind.delivery || v.kind == VendorKind.staff))
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(rupees(s.todayAmount(v)),
                            style: const TextStyle(
                                fontFamily: amountFont, fontSize: 22, fontWeight: FontWeight.w700)),
                        Text(l('today'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  if (action != null) ...[const SizedBox(width: 10), action],
                ],
              ),
              if (twoButtons != null) twoButtons,
              if (!noPrice && !waiting && v.kind == VendorKind.dhobi)
                Padding(padding: const EdgeInsets.only(top: 12), child: DhobiButtons(vendor: v)),
              if (noPrice) NotNeededButton(vendor: v, big: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _round(IconData icon, String label, VoidCallback onTap) => SizedBox(
        width: 56,
        height: 56,
        child: IconButton.outlined(
          tooltip: label,
          iconSize: 28,
          style: IconButton.styleFrom(
              backgroundColor: AppColors.card, side: BorderSide(color: AppColors.border, width: 2)),
          onPressed: onTap,
          icon: Icon(icon),
        ),
      );
}
