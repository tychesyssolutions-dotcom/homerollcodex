import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../attention.dart' show CalEvent;
import '../expenses.dart' show RecurringBill;
import '../vault.dart' show Appliance, HomeDoc, Todo;
import 'expenses_screen.dart' show payBillFlow;
import 'home_vault_screen.dart' show ApplianceScreen, DocForm, logServiceFlow;
import 'pay_screen.dart';
import 'todos_screen.dart' show completeTodoFlow, editTodo;
import '../app_state.dart';
import '../billing.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'day_editor.dart';
import 'days_flow_screen.dart';
import 'today_screen.dart' show KindIcon, vendorNeedsRate;
import 'vendor_detail_screen.dart';

/// One calendar for all helpers: each day shows what it cost and a dot for
/// anything unusual. Tap a day to see the details.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  late int _selected;

  /// "Select days" mode: first tap = start, second tap = end.
  final bool _selecting = false;
  DateTime? _selA, _selB;

  DateTimeRange? get _range {
    if (_selA == null || _selB == null) return null;
    return _selA!.isAfter(_selB!)
        ? DateTimeRange(start: _selB!, end: _selA!)
        : DateTimeRange(start: _selA!, end: _selB!);
  }

  bool _inRange(DateTime d) {
    final r = _range;
    if (r == null) return d == _selA;
    return !d.isBefore(r.start) && !d.isAfter(r.end);
  }

  @override
  void initState() {
    super.initState();
    final now = context.read<AppState>().now();
    _month = DateTime(now.year, now.month);
    _selected = now.day;
  }

  Future<void> _change(AppState s, int delta) async {
    final m = DateTime(_month.year, _month.month + delta);
    final now = s.now();
    // Up to a year ahead: bills, services, renewals and to-dos are planned.
    if (m.isAfter(DateTime(now.year + 1, now.month))) return;
    await s.ensureMonth(m);
    if (!mounted) return;
    final isCurrent = m.year == now.year && m.month == now.month;
    final ahead = m.isAfter(DateTime(now.year, now.month));
    setState(() {
      _month = m;
      _selected = isCurrent
          ? now.day
          : ahead
              ? 1
              : daysInMonth(m.year, m.month);
    });
  }

  /// "Several days": the step-by-step flow (first day, last day, who, what).
  Widget _selectBar(BuildContext context, AppState s) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
            backgroundColor: AppColors.card, minimumSize: const Size.fromHeight(56)),
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const DaysFlowScreen())),
        icon: const Icon(Icons.date_range_outlined),
        label: Text(tr(s.lang, 'severalDaysBtn')),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final now = s.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final last = daysInMonth(_month.year, _month.month);

    // vendor -> day -> item, for every helper (old ones too, for past months).
    final perVendor = <Vendor, Map<int, DayItem>>{
      for (final v in s.vendors) v: s.dayItemsFor(v, _month),
    };
    final dayTotal = <int, double>{};
    final dayDots = <int, List<Color>>{};
    perVendor.forEach((v, items) {
      for (final it in items.values) {
        dayTotal[it.day] = (dayTotal[it.day] ?? 0) + it.amount;
        if (it.unusual) {
          final c = kindStyle(v.kind).color;
          final dots = dayDots.putIfAbsent(it.day, () => []);
          if (!dots.contains(c) && dots.length < 3) dots.add(c);
        }
      }
    });
    final monthTotal = dayTotal.values.fold(0.0, (a, b) => a + b);
    // Bills, pay days, services, renewals, to-dos: shown always.
    final events = s.eventsIn(_month);

    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday; // 1=Mon
    final cells = <Widget>[
      for (var i = 1; i < firstWeekday; i++) const SizedBox.shrink(),
      for (var d = 1; d <= last; d++)
        _DayCell(
          day: d,
          amount: dayTotal[d],
          dots: dayDots[d] ?? [],
          marks: switch (events[d]) {
            null => '',
            final e when e.length == 1 => e.first.emoji,
            final e => '${e.first.emoji}+${e.length - 1}',
          },
          selected: !_selecting && d == _selected,
          inRange: _selecting && _inRange(DateTime(_month.year, _month.month, d)),
          today: isCurrent && d == now.day,
          future: DateTime(_month.year, _month.month, d)
              .isAfter(DateTime(now.year, now.month, now.day)),
          onTap: () => setState(() {
            final date = DateTime(_month.year, _month.month, d);
            if (!_selecting) {
              _selected = d;
            } else if (_selA == null || _selB != null) {
              _selA = date;
              _selB = null;
            } else {
              _selB = date;
            }
          }),
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l('calendar'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            Row(
              children: [
                IconButton(
                    tooltip: l('previous'),
                    iconSize: 28,
                    onPressed: () => _change(s, -1),
                    icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Column(
                    children: [
                      Text('${monthNames[s.lang]![_month.month - 1]} ${_month.year}',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      Text('${l('helperCharges')} · ${rupees(s.money(monthTotal))}${isCurrent ? ' ${l('soFar')}' : ''}',
                          style: TextStyle(fontSize: 14, color: AppColors.muted)),
                    ],
                  ),
                ),
                IconButton(
                    tooltip: l('next'),
                    iconSize: 28,
                    // Up to a year ahead, as _change allows.
                    onPressed: DateTime(_month.year, _month.month + 1)
                            .isAfter(DateTime(s.now().year + 1, s.now().month))
                        ? null
                        : () => _change(s, 1),
                    icon: const Icon(Icons.chevron_right)),
              ],
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        for (final w in weekdayNames[s.lang]!)
                          Expanded(
                            child: Text(w,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: TextStyle(fontSize: 12, color: AppColors.muted)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    GridView.count(
                      crossAxisCount: 7,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 3,
                      crossAxisSpacing: 3,
                      childAspectRatio: 0.82,
                      children: cells,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        Text(l('calKey'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        for (final k in {for (final v in s.vendors) v.kind})
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _Dot(kindStyle(k).color, 8),
                              const SizedBox(width: 4),
                              Text(_kindName(s.lang, k),
                                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            _selectBar(context, s),
            const SizedBox(height: 10),
            if (!_selecting)
              _DayPanel(
                date: DateTime(_month.year, _month.month, _selected),
                future: DateTime(_month.year, _month.month, _selected)
                    .isAfter(DateTime(now.year, now.month, now.day)),
                perVendor: perVendor,
                total: dayTotal[_selected] ?? 0,
                events: events[_selected] ?? const [],
              ),
          ],
        ),
      ),
    );
  }
}

String _kindName(String lang, VendorKind k) => tr(
    lang,
    switch (k) {
      VendorKind.delivery => 'kindDelivery',
      VendorKind.staff => 'kindStaff',
      VendorKind.fixed => 'kindFixed',
      VendorKind.dhobi => 'kindDhobi',
    });

String _compact(double v) {
  if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1)}k';
  return '₹${v.round()}';
}

class _Dot extends StatelessWidget {
  const _Dot(this.color, this.size);
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
      width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.amount,
    required this.dots,
    this.marks = '',
    required this.selected,
    this.inRange = false,
    required this.today,
    required this.future,
    required this.onTap,
  });
  final int day;
  final double? amount;
  final List<Color> dots;

  /// The day's events, as their first picture ("⚡", "⚡+2").
  final String marks;
  final bool selected, today, future;

  /// Part of the range being selected.
  final bool inRange;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      // Future days stay readable when something is planned on them.
      opacity: future && marks.isEmpty ? 0.4 : 1,
      child: Material(
        color: inRange
            ? AppColors.primary
            : selected
                ? AppColors.primarySoft
                : today
                    ? AppColors.cream
                    : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? AppColors.primary
                : today
                    ? const Color(0xFFE3B77D)
                    : Colors.transparent,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          // Day, dots, amount and event marks: shrink together with large
          // text instead of spilling out of the cell.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$day',
                    style: TextStyle(
                        fontFamily: amountFont,
                        fontSize: 14,
                        height: 1.2,
                        color: inRange ? Colors.white : AppColors.ink,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final c in dots)
                        Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1), child: _Dot(c, 6)),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(amount == null || future ? '' : _compact(amount!),
                      style: TextStyle(
                          fontFamily: amountFont,
                          fontSize: 10,
                          height: 1.2,
                          color: inRange ? Colors.white : AppColors.muted)),
                ),
                if (marks.isNotEmpty)
                  Text(marks, style: const TextStyle(fontSize: 10, height: 1.2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DayPanel extends StatelessWidget {
  const _DayPanel({
    required this.date,
    required this.future,
    required this.perVendor,
    required this.total,
    this.events = const [],
  });
  final DateTime date;
  final bool future;
  final Map<Vendor, Map<int, DayItem>> perVendor;
  final double total;
  final List<CalEvent> events;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final rows = <Widget>[];
    if (!future) {
      // Biggest amount first, so what the day cost most for is on top.
      final counted = [
        for (final e in perVendor.entries)
          if (e.value[date.day] != null) (v: e.key, it: e.value[date.day]!)
      ]..sort((a, b) => b.it.amount.compareTo(a.it.amount));
      for (final x in counted) {
        rows.add(_row(context, s.lang, x.v, x.it));
      }
      // Then helpers not counted yet on this day (before their start).
      perVendor.forEach((v, items) {
        if (items[date.day] == null &&
            v.active &&
            (v.kind == VendorKind.delivery || v.kind == VendorKind.staff) &&
            date.isBefore(DateTime.parse(v.startDate))) {
          rows.add(_notTracked(context, s, v));
        }
      });
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                      '${date.day} ${monthNames[s.lang]![date.month - 1]}, ${weekdayNames[s.lang]![date.weekday - 1]}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                if (!future)
                  Text(rupees(s.money(total)),
                      style: TextStyle(
                          fontFamily: amountFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary)),
              ],
            ),
            const SizedBox(height: 6),
            // Bills, pay days, services, renewals, to-dos on this day.
            for (final e in events) _event(context, s, e),
            if (events.isNotEmpty) Divider(height: 14, color: AppColors.divider),
            if (future)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l('futureDay'), style: TextStyle(color: AppColors.muted)),
              )
            else if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(l('nothingThisDay'), style: TextStyle(color: AppColors.muted)),
              )
            else ...[
              ...rows,
              const SizedBox(height: 4),
              Text(l('tapToEdit'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => editTodo(context, null, date: date),
                icon: const Icon(Icons.add, size: 18),
                label: Text(l('addTodoThisDay')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One event, with what can be done about it there and then.
  Widget _event(BuildContext context, AppState s, CalEvent e) {
    String l(String k) => tr(s.lang, k);
    final (String? label, VoidCallback? tap) = switch (e.ref) {
      final RecurringBill b when e.kind == 'bill' => (
          l(b.partTotal > 0 && s.billLeft(b) < b.partTotal ? 'partPayRest' : 'expPaid'),
          () => payBillFlow(context, b)
        ),
      final Vendor v when e.kind == 'pay' => (
          l('attnPayBtn'),
          () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => PayScreen(vendorId: v.id!)))
        ),
      final Appliance a when e.kind == 'service' => (
          l('doneBtn'),
          () => logServiceFlow(context, a, isService: true)
        ),
      final Appliance a => (
          l('open'),
          () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => ApplianceScreen(id: a.id!)))
        ),
      final HomeDoc d => (
          l('open'),
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => DocForm(edit: d)))
        ),
      final Todo t => (l('doneBtn'), () => completeTodoFlow(context, t)),
      _ => (null, null),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: AppColors.primarySoft, borderRadius: BorderRadius.circular(10)),
            child: Text(e.emoji, style: const TextStyle(fontSize: 18)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                if (e.sub.isNotEmpty)
                  Text(e.sub, style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
            ),
          ),
          if (label != null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
              onPressed: tap,
              child: Text(label),
            ),
        ],
      ),
    );
  }

  /// A helper added after this day: tap to start counting from here.
  Widget _notTracked(BuildContext context, AppState s, Vendor v) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => editDay(context, s, v, date),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Opacity(
                  opacity: 0.5,
                  child: KindIcon(v.kind, size: 36, preset: v.presetKey, color: helperColor(v.id))),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.displayName(s.lang),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    Text(tr(s.lang, 'notTrackedYet'),
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  ],
                ),
              ),
              Icon(Icons.add_circle_outline, color: AppColors.primary),
            ],
          ),
        ),
      );

  Widget _row(BuildContext context, String lang, Vendor v, DayItem it) {
    String l(String k) => tr(lang, k);
    String what;
    switch (v.kind) {
      case VendorKind.delivery:
        what = it.status == DayStatus.came ? '${qtyText(it.qty)} ${v.unitText(lang)}' : l('skip');
        break;
      case VendorKind.staff:
        what = l(switch (it.status) {
          DayStatus.skipped => 'absent',
          DayStatus.halfDay => 'halfDay',
          DayStatus.paidLeave => 'paidLeave',
          DayStatus.unpaidLeave => 'unpaidLeave',
          DayStatus.holiday => 'holiday',
          _ => 'came',
        });
        break;
      case VendorKind.fixed:
        what = l('monthlyCharge');
        break;
      case VendorKind.dhobi:
        what = [
          if (it.qty > 0) '${qtyText(it.qty)} ${l('givenPcs')}',
          if (it.returned > 0) '${qtyText(it.returned)} ${l('returnedPcs')}',
        ].join(' · ');
        break;
    }
    final editable = v.kind == VendorKind.delivery || v.kind == VendorKind.staff;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      // Edit this day right here; other kinds open the helper page.
      onTap: editable
          ? () => editDay(context, context.read<AppState>(), v, date)
          : () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            KindIcon(v.kind, size: 36, preset: v.presetKey, color: helperColor(v.id)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.displayName(lang),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  Text(what,
                      style: TextStyle(
                          fontSize: 13, color: it.unusual ? AppColors.warnText : AppColors.muted)),
                ],
              ),
            ),
            if (vendorNeedsRate(v))
              Text(l(v.kind == VendorKind.staff ? 'salaryNotSet' : 'noRateYet'), style: TextStyle(fontSize: 13, color: AppColors.warnText))
            else
              Text(rupees(context.read<AppState>().money(it.amount)),
                  style: const TextStyle(
                      fontFamily: amountFont, fontSize: 15, fontWeight: FontWeight.w600)),
            Icon(editable ? Icons.edit_outlined : Icons.chevron_right,
                color: AppColors.muted, size: 20),
          ],
        ),
      ),
    );
  }
}
