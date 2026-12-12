import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../bulk.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'widgets.dart';

/// "Several days" in clear steps, the same from a helper's page and from the
/// calendar:
///   1. tap the days (one by one, or a first and a last day; tap again to
///      unselect)                                (on one big calendar)
///   3. who (only from the calendar)             4. what happened
///   5. a sentence to confirm                    6. saved, with "mistake"
class DaysFlowScreen extends StatefulWidget {
  const DaysFlowScreen({super.key, this.vendorId});

  /// The helper, or null to choose (or "everyone") in step 3.
  final int? vendorId;

  @override
  State<DaysFlowScreen> createState() => _DaysFlowScreenState();
}

/// What happened on the chosen days.
enum _What { absent, halfDay, unpaidLeave, paidLeave, holiday, came, awayAll, awayDeliveries }

class _DaysFlowScreenState extends State<DaysFlowScreen> {
  String _step = 'pick'; // pick → who → what → confirm → done
  late DateTime _month;

  /// The chosen days.
  final Set<DateTime> _picked = {};

  /// "From – to" mode: the first day tapped, waiting for the last.
  DateTime? _a;
  bool _rangeMode = false;
  int? _vendorId; // null + _everyone = all helpers
  bool _everyone = false;
  _What? _what;
  BulkUndo? _undo;

  /// "Still to pay" before and after saving, to say what changed.
  double _moneyChange = 0;

  /// Days can be planned this far ahead (a holiday next week).
  static const _aheadDays = 60;

  @override
  void initState() {
    super.initState();
    final now = context.read<AppState>().now();
    _month = DateTime(now.year, now.month);
    _vendorId = widget.vendorId;
  }

  List<DateTime> get _sorted => _picked.toList()..sort();

  int get _days => _picked.length;

  /// "3 Nov", "3 Nov to 9 Nov" (days in a row), or "3, 5, 9 Nov".
  String _rangeText(String lang) {
    final d = _sorted;
    if (d.length == 1) return shortDate(lang, d.first);
    final inARow = d.last.difference(d.first).inDays + 1 == d.length;
    if (inARow) {
      return tr(lang, 'fromTo')
          .replaceAll('{a}', shortDate(lang, d.first))
          .replaceAll('{b}', shortDate(lang, d.last));
    }
    final sameMonth = d.every((x) => x.year == d.first.year && x.month == d.first.month);
    if (sameMonth && d.length <= 8) {
      return '${d.take(d.length - 1).map((x) => x.day).join(', ')}, ${shortDate(lang, d.last)}';
    }
    return d.map((x) => shortDate(lang, x)).join(', ');
  }

  void _tap(DateTime date) => setState(() {
        if (_rangeMode) {
          if (_a == null) {
            if (_picked.remove(date)) return; // tap a chosen day: unselect
            _a = date;
          } else {
            var (x, y) = _a!.isAfter(date) ? (date, _a!) : (_a!, date);
            for (var d = x; !d.isAfter(y); d = DateTime(d.year, d.month, d.day + 1)) {
              _picked.add(d);
            }
            _a = null;
          }
        } else if (!_picked.remove(date)) {
          _picked.add(date);
        }
      });

  Vendor? _vendor(AppState s) =>
      _vendorId == null ? null : s.vendors.where((v) => v.id == _vendorId).firstOrNull;

  /// The sentence shown before saving and after.
  String _sentence(AppState s) {
    String l(String k) => tr(s.lang, k);
    final v = _vendor(s);
    final who = v?.displayName(s.lang) ?? '';
    final key = switch (_what!) {
      _What.absent => 'daysAbsent',
      _What.paidLeave => 'daysPaidLeave',
      _What.halfDay => 'daysHalfDay',
      _What.unpaidLeave => 'daysUnpaidLeave',
      _What.holiday => 'daysHoliday',
      _What.came => 'daysCame',
      _What.awayAll => 'daysAwayAll',
      _What.awayDeliveries => 'daysAwayDeliveries',
    };
    final sentence = l(key).replaceAll('{when}', _rangeText(s.lang)).replaceAll('{name}', who);
    if (!_everyone && v != null && _sorted.first.isBefore(DateTime.parse(v.startDate))) {
      return '$sentence\n${l('sinceWhen')} ${shortDate(s.lang, _sorted.first)}';
    }
    return sentence;
  }

  Future<void> _save(AppState s) async {
    final days = _sorted;
    // Planned days ahead are saved too; money only counts them once they come.
    final now = s.now();
    final today = days.last.isAfter(now) ? days.last : now;
    final before = s.allDueNow();
    final plan = <DayEntry>[];
    String? earlierStart;
    if (_everyone) {
      for (final d in days) {
        plan.addAll(planAway(
          vendors: s.vendors,
          from: d,
          to: d,
          today: today,
          includeStaff: _what == _What.awayAll,
          staffStatus: DayStatus.paidLeave,
        ));
      }
    } else {
      var v = _vendor(s)!;
      // Days before the helper's start: count from the first chosen day.
      if (days.first.isBefore(DateTime.parse(v.startDate))) {
        v = v.copyWith(startDate: ymd(days.first));
        earlierStart = v.startDate;
      }
      for (final d in days) {
        plan.addAll(planRange(
          vendor: v,
          from: d,
          to: d,
          status: switch (_what!) {
            _What.absent => DayStatus.skipped,
            _What.paidLeave => DayStatus.paidLeave,
            _What.halfDay => DayStatus.halfDay,
            _What.unpaidLeave => DayStatus.unpaidLeave,
            _What.holiday => DayStatus.holiday,
            _ => DayStatus.came,
          },
          today: today,
        ));
      }
    }
    final undo = await s.markDays(plan, earlierStart: earlierStart);
    _moneyChange = s.allDueNow() - before;
    if (mounted)
      setState(() {
        _undo = undo;
        _step = 'done';
      });
    if (undo.slots.isNotEmpty) s.say(_sentence(s));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = _vendor(s);

    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(t,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.5)),
        );
    Widget bigChoice(String text, VoidCallback onTap, {Color? bg, Color? fg}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: BigChoice(
            onTap: onTap,
            background: bg ?? AppColors.card,
            child:
                Text(text, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: fg)),
          ),
        );

    Widget body;
    switch (_step) {
      case 'pick':
        body = _picker(s);
      case 'who':
        final helpers = s.activeVendors
            .where((x) => x.kind == VendorKind.delivery || x.kind == VendorKind.staff)
            .toList();
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title(l('daysWho').replaceAll('{when}', _rangeText(s.lang))),
            bigChoice(
                l('daysEveryone'),
                () => setState(() {
                      _everyone = true;
                      _vendorId = null;
                      _step = 'what';
                    })),
            for (final h in helpers)
              bigChoice(
                  h.displayName(s.lang),
                  () => setState(() {
                        _everyone = false;
                        _vendorId = h.id;
                        _step = 'what';
                      })),
          ],
        );
      case 'what':
        final opts = <(_What, String, Color?, Color?)>[
          if (_everyone) ...[
            (_What.awayAll, l('daysOptAwayAll'), null, null),
            (_What.awayDeliveries, l('daysOptAwayDeliveries'), null, null),
          ] else if (v?.kind == VendorKind.staff) ...[
            // The same choices, and words, as Today and the Calendar.
            (_What.came, l('came'), AppColors.successSoft, AppColors.success),
            (_What.absent, l('absent'), AppColors.softRed, AppColors.warn),
            (_What.halfDay, l('halfDay'), null, null),
            (_What.unpaidLeave, l('unpaidLeave'), null, null),
            (_What.paidLeave, l('paidLeave'), null, null),
            (_What.holiday, l('holiday'), null, null),
          ] else ...[
            (_What.absent, l('skip'), AppColors.softRed, AppColors.warn),
            (_What.came, l('came'), AppColors.successSoft, AppColors.success),
          ],
        ];
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title(l('daysWhat').replaceAll('{when}', _rangeText(s.lang))),
            for (final (w, text, bg, fg) in opts)
              bigChoice(
                  text,
                  () => setState(() {
                        _what = w;
                        _step = 'confirm';
                      }),
                  bg: bg,
                  fg: fg),
            if (!_everyone && v?.kind == VendorKind.staff)
              Text(l('unpaidLeaveHelp'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
          ],
        );
      case 'confirm':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: AppColors.dark ? Border.all(color: AppColors.border) : null,
                boxShadow: AppDecor.shadow,
              ),
              child: Text('${_sentence(s)}\n${l('okQ')}',
                  style: const TextStyle(fontSize: 22, height: 1.6)),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: AppColors.onStrong,
                  minimumSize: const Size.fromHeight(64)),
              onPressed: () => _save(s),
              child: Text(l('yesSave'), style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () => setState(() {
                _step = 'pick';
                _a = null;
                _picked.clear();
              }),
              child: Text(l('pickAgain')),
            ),
          ],
        );
      default: // done
        final none = _undo == null || _undo!.slots.isEmpty;
        body = Column(
          children: [
            const SizedBox(height: 24),
            Text(none ? l('nothingToMark') : '${l('saved')} ✓',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (!none)
              Text(_sentence(s),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, height: 1.6)),
            // What it did to the money and the free leaves.
            if (!none && _moneyChange.abs() >= 0.5) ...[
              const SizedBox(height: 8),
              Text(
                  l(_moneyChange > 0 ? 'totalUp' : 'totalDown')
                      .replaceAll('{x}', rupees(_moneyChange.abs())),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ],
            if (!none && v != null && v.kind == VendorKind.staff && v.paidLeaves > 0) ...[
              const SizedBox(height: 4),
              Text(
                  '${l('leaves')}: ${l('leavesUsedFree').replaceAll('{n}', qtyText(s.billFor(v, s.currentPeriodMonth(v)).absences)).replaceAll('{m}', qtyText(s.billFor(v, s.currentPeriodMonth(v)).paidLeaves))}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            ],
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(220, 60)),
              onPressed: () => Navigator.pop(context),
              child: Text(l('done')),
            ),
            if (!none) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: () async {
                  await s.undoMarkDays(_undo!);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(l('mistakeRemove'), style: const TextStyle(fontSize: 17)),
              ),
            ],
          ],
        );
    }

    // Back steps back through the questions instead of losing the picked days.
    final previous = switch (_step) {
      'who' => 'pick',
      'what' => widget.vendorId == null ? 'who' : 'pick',
      'confirm' => 'what',
      _ => null,
    };
    return PopScope(
      canPop: previous == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && previous != null) setState(() => _step = previous);
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(v == null || widget.vendorId == null
            ? l('severalDays')
            : '${v.displayName(s.lang)} · ${l('severalDays')}'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [body]),
    ),
    );
  }

  /// Step 1–2: a big month calendar. First tap = first day, second = last.
  Widget _picker(AppState s) {
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final first = DateTime(_month.year, _month.month, 1);
    final last = DateTime(_month.year, _month.month + 1, 0).day;
    final lastDay = DateTime(today.year, today.month, today.day + _aheadDays);
    final isCurrent = _month.year == lastDay.year && _month.month == lastDay.month;
    final hint = _a != null
        ? l('daysStep2')
        : _picked.isEmpty
            ? l(_rangeMode ? 'daysStep1' : 'daysTapEach')
            : '✓ ${(_days == 1 ? l('oneDay') : l('nDays').replaceAll('{n}', '$_days'))}: ${_rangeText(s.lang)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Always the same height: the calendar must not move under the finger
        // when the message changes.
        Container(
          height: 92,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration:
              BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(18)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 68),
              child: Text(hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.warnText)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: AppColors.primary,
            selectedForegroundColor: Colors.white,
            backgroundColor: AppColors.card,
            minimumSize: const Size(0, 52),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          segments: [
            ButtonSegment(value: false, label: Text(l('daysModeTap'))),
            ButtonSegment(value: true, label: Text(l('daysModeRange'))),
          ],
          selected: {_rangeMode},
          onSelectionChanged: (v) => setState(() {
            _rangeMode = v.first;
            _a = null;
          }),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      iconSize: 30,
                      onPressed: () =>
                          setState(() => _month = DateTime(_month.year, _month.month - 1)),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text('${monthNames[s.lang]![_month.month - 1]} ${_month.year}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                    ),
                    IconButton(
                      iconSize: 30,
                      onPressed: isCurrent
                          ? null
                          : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Row(
                  children: [
                    for (final w in weekdayNames[s.lang]!)
                      Expanded(
                        child: Text(w,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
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
                    for (var i = 1; i < first.weekday; i++) const SizedBox.shrink(),
                    for (var d = 1; d <= last; d++)
                      Builder(builder: (_) {
                        final date = DateTime(_month.year, _month.month, d);
                        final future = date.isAfter(lastDay);
                        final on = _picked.contains(date);
                        final anchor = date == _a;
                        return Material(
                          color: on
                              ? AppColors.primary
                              : anchor
                                  ? AppColors.primarySoft
                                  : future
                                      ? Colors.transparent
                                      : AppColors.ground,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: anchor
                                ? BorderSide(color: AppColors.primary, width: 3)
                                : BorderSide.none,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: future ? null : () => _tap(date),
                            child: Center(
                              child: Text('$d',
                                  style: TextStyle(
                                      fontFamily: amountFont,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: on
                                          ? Colors.white
                                          : future
                                              ? AppColors.line
                                              : AppColors.ink)),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_picked.isNotEmpty) ...[
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
            onPressed: () => setState(() => _step = widget.vendorId == null ? 'who' : 'what'),
            child: Text(
                '${l('next')} · ${(_days == 1 ? l('oneDay') : l('nDays').replaceAll('{n}', '$_days'))}',
                style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() {
              _picked.clear();
              _a = null;
            }),
            child: Text(l('daysClear'), style: const TextStyle(fontSize: 17)),
          ),
        ],
      ],
    );
  }
}
