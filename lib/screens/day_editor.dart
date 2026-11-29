import 'package:flutter/material.dart';

import '../app_state.dart';
import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'today_screen.dart' show KindIcon;
import 'widgets.dart';

DateTime _parse(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Opens the "what happened on this day?" sheet for [vendor] on [date].
/// Used by the helper page calendar and the all-helpers Calendar tab, so any
/// past day can be checked and changed in place.
///
/// A day before the helper's start date asks first whether to start counting
/// from that day (the start date is otherwise the day the helper was added,
/// so earlier days could never be filled in).
Future<void> editDay(
    BuildContext context, AppState s, Vendor vendor, DateTime date) async {
  String l(String k) => tr(s.lang, k);
  final today = s.now();
  final day = DateTime(date.year, date.month, date.day);
  if (day.isAfter(DateTime(today.year, today.month, today.day))) return;
  if (!vendor.worksOn(day)) return; // after their last day
  if (vendor.kind != VendorKind.delivery && vendor.kind != VendorKind.staff) {
    return;
  }

  if (day.isBefore(_parse(vendor.startDate))) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l('startFromTitle').replaceAll('{d}', shortDate(s.lang, day))),
        content: Text(l('startFromBody')
            .replaceAll('{name}', vendor.displayName(s.lang))
            .replaceAll('{d}', shortDate(s.lang, day))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(l('startFromYes'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    vendor = vendor.copyWith(startDate: ymd(day));
    await s.updateVendor(vendor);
    await s.ensureMonth(day);
    if (!context.mounted) return;
  }

  // Today's view of that day: the recorded entry or the "as usual" default.
  final pm = periodMonthOf(vendor, day);
  final views = s.daysFor(vendor, pm).where((d) => d.date == day);
  if (views.isEmpty) return;
  final v = views.first;

  // A weekly off can only be "came on the off day" or off: never absent.
  final offDay = (vendor.kind == VendorKind.staff || vendor.kind == VendorKind.delivery) &&
      vendor.isOffDay(day);
  final options = offDay
      ? [DayStatus.came, DayStatus.holiday]
      : vendor.kind == VendorKind.staff
          ? [
              DayStatus.came,
              DayStatus.skipped,
              DayStatus.halfDay,
              DayStatus.unpaidLeave,
              DayStatus.paidLeave,
              DayStatus.holiday,
            ]
          : [DayStatus.came, DayStatus.skipped];
  String label(DayStatus st) => l(switch (st) {
        DayStatus.skipped => vendor.kind == VendorKind.staff ? 'absent' : 'skip',
        DayStatus.halfDay => 'halfDay',
        DayStatus.paidLeave => 'paidLeave',
        DayStatus.unpaidLeave => 'unpaidLeave',
        DayStatus.holiday => offDay ? 'weeklyOff' : 'holiday',
        _ => offDay ? 'workedOnOff' : 'came',
      });

  // Colour and icon for each choice, so they read at a glance.
  ({Color c, IconData i}) look(DayStatus st) => switch (st) {
        DayStatus.came => (c: AppColors.success, i: Icons.check_circle),
        DayStatus.skipped => (c: AppColors.warn, i: Icons.cancel),
        DayStatus.halfDay => (c: const Color(0xFFD9822B), i: Icons.timelapse),
        DayStatus.paidLeave => (c: const Color(0xFF2F6DB5), i: Icons.beach_access),
        DayStatus.unpaidLeave => (c: const Color(0xFF8E2A1C), i: Icons.money_off),
        _ => (c: AppColors.muted, i: Icons.event_busy),
      };

  var qty = v.status == DayStatus.came && v.qty > 0 ? v.qty : vendor.defaultQty;
  final step = vendor.qtyStep;

  final choice = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Who and which day.
              Row(
                children: [
                  KindIcon(vendor.kind,
                      size: 52, preset: vendor.presetKey, color: helperColor(vendor.id)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(vendor.fullName(s.lang),
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        Text(
                            '${weekdayNames[s.lang]![day.weekday - 1]}, ${shortDate(s.lang, day)}',
                            style: TextStyle(fontSize: 15, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // What happened: big coloured buttons, two per row.
              LayoutBuilder(
                builder: (ctx, box) => Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final st in options)
                      SizedBox(
                        width: (box.maxWidth - 10) / 2,
                        height: 60,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: v.status == st ? look(st).c : AppColors.card,
                            foregroundColor: v.status == st ? AppColors.onStrong : look(st).c,
                            side: BorderSide(color: look(st).c, width: 2),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18)),
                          ),
                          onPressed: () => Navigator.pop(ctx, st),
                          icon: Icon(look(st).i),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(label(st),
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (vendor.kind == VendorKind.staff && !offDay)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(l('unpaidLeaveHelp'),
                      style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.45)),
                ),
              // Milk / water: how much that day.
              if (vendor.kind == VendorKind.delivery) ...[
                const SizedBox(height: 18),
                Text(l('quantity'),
                    style: TextStyle(fontSize: 15, color: AppColors.muted)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    IconButton.outlined(
                      iconSize: 28,
                      style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                      tooltip: l('less'),
                      onPressed: qty - step <= 0 ? null : () => setSheet(() => qty -= step),
                      icon: const Icon(Icons.remove),
                    ),
                    Expanded(
                      child: Text('${qtyLabel(qty)} ${vendor.unitText(s.lang)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    ),
                    IconButton.outlined(
                      iconSize: 28,
                      style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                      tooltip: l('more'),
                      onPressed: () => setSheet(() => qty += step),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                if (v.status != DayStatus.came || qty != v.qty) ...[
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success, foregroundColor: AppColors.onStrong,
                        minimumSize: const Size.fromHeight(56)),
                    onPressed: () => Navigator.pop(ctx, 'qty:$qty'),
                    child: Text('${l('came')} · ${qtyLabel(qty)} ${vendor.unitText(s.lang)}',
                        style: const TextStyle(fontSize: 18)),
                  ),
                ],
              ],
              // Paid-on-delivery helpers: was this day actually paid?
              if (vendor.paysDaily &&
                  (v.status == DayStatus.came || v.status == DayStatus.halfDay))
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.currency_rupee),
                  title: Text(l('notPaidYet')),
                  value: v.unpaid,
                  onChanged: (on) => Navigator.pop(ctx, on ? 'unpaid' : 'paid'),
                ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (vendor.kind == VendorKind.delivery)
                    TextButton.icon(
                      onPressed: () => Navigator.pop(ctx, 'qty'),
                      icon: const Icon(Icons.edit_note),
                      label: Text(l('addNote')),
                    ),
                  if (v.recorded)
                    TextButton.icon(
                      onPressed: () => Navigator.pop(ctx, 'reset'),
                      icon: const Icon(Icons.undo),
                      label: Text(l('resetDay')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  final before = s.entryFor(vendor, day);
  if (choice == 'unpaid' || choice == 'paid') {
    await s.setDayUnpaid(vendor, day, choice == 'unpaid');
  } else if (choice == 'reset') {
    await s.clearDay(vendor, day);
  } else if (choice is String && choice.startsWith('qty:')) {
    await s.setDay(vendor, day, DayStatus.came,
        qty: double.parse(choice.substring(4)), note: before?.note ?? '');
  } else if (choice == 'qty') {
    final res = await askNumber(context,
        lang: s.lang,
        title: l('quantity'),
        label: vendor.unit.isEmpty ? l('quantity') : vendor.unitText(s.lang),
        initial: v.qty > 0 ? v.qty : vendor.defaultQty,
        withNote: true);
    if (res == null) return;
    await s.setDay(vendor, day,
        res.value <= 0 ? DayStatus.skipped : DayStatus.came,
        qty: res.value, note: res.note);
  } else if (choice is DayStatus) {
    await s.setDay(vendor, day, choice);
  }
  if (!context.mounted) return;
  showSaved(context, s.lang, onUndo: () {
    if (before == null) {
      s.clearDay(vendor, day);
    } else {
      s.setDay(vendor, day, before.status, qty: before.qty, note: before.note);
    }
  });
}
