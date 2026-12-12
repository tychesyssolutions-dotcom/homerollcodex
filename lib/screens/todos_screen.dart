// To-dos: things to remember for the home, with a date, a reminder time and
// a repeat. Today's show in Needs attention.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart' show ymd;
import '../strings.dart';
import '../theme.dart';
import '../vault.dart';
import 'voice_screen.dart' show MicInField;
import 'widgets.dart';

String timeText(String lang, int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final mm = m == 0 ? '' : ':${'$m'.padLeft(2, '0')}';
  return '$h12$mm ${h < 12 ? 'AM' : 'PM'}';
}

/// "Today · 9 AM · 🔁 every week".
String todoLine(String lang, Todo t, DateTime today) {
  String l(String k) => tr(lang, k);
  final parts = <String>[];
  final d = t.day;
  if (d != null) {
    final n = d.difference(DateTime(today.year, today.month, today.day)).inDays;
    parts.add(n == 0
        ? l('today')
        : n == 1
            ? l('tomorrowWord')
            : n < 0
                ? l('expLate').replaceAll('{n}', '${-n}')
                : '${weekdayNames[lang]![d.weekday - 1]} ${shortDate(lang, d)}');
  }
  if (t.minutes >= 0) parts.add('🔔 ${timeText(lang, t.minutes)}');
  if (t.repeat != 'none') parts.add('🔁 ${l('rep_${t.repeat}')}');
  return parts.join(' · ');
}

/// Done, with Undo.
Future<void> completeTodoFlow(BuildContext context, Todo t) async {
  final s = context.read<AppState>();
  final before = await s.completeTodo(t);
  if (!context.mounted) return;
  showSaved(context, s.lang,
      text: tr(s.lang, before.repeat == 'none' ? 'todoDone' : 'todoNext'),
      onUndo: () => s.restoreTodo(before));
}

class TodosScreen extends StatelessWidget {
  const TodosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final t0 = ymd(today);
    final weekEnd = ymd(DateTime(today.year, today.month, today.day + 7));
    final open = s.todos.where((x) => !x.done).toList();
    final groups = <(String, List<Todo>)>[
      (
        l('today'),
        [
          for (final x in open)
            if (x.date.isNotEmpty && x.date.compareTo(t0) <= 0) x
        ]
      ),
      (
        l('thisWeek'),
        [
          for (final x in open)
            if (x.date.compareTo(t0) > 0 && x.date.compareTo(weekEnd) <= 0) x
        ]
      ),
      (
        l('later'),
        [
          for (final x in open)
            if (x.date.isEmpty || x.date.compareTo(weekEnd) > 0) x
        ]
      ),
      (
        l('doneWord'),
        [
          for (final x in s.todos)
            if (x.done &&
                DateTime.parse(x.doneAt).isAfter(today.subtract(const Duration(days: 30))))
              x
        ]
      ),
    ];

    Widget row(Todo x) => InkWell(
          onTap: () => editTodo(context, x),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Checkbox(
                  value: x.done,
                  // Ticked by mistake, after Undo has gone: untick to reopen.
                  onChanged: (_) => x.done
                      ? context.read<AppState>().reopenTodo(x)
                      : completeTodoFlow(context, x),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(x.title,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              decoration: x.done ? TextDecoration.lineThrough : null,
                              color: x.done ? AppColors.muted : AppColors.ink)),
                      if (todoLine(s.lang, x, today).isNotEmpty || x.done)
                        Text(
                            x.done
                                ? l('doneOn')
                                    .replaceAll('{d}', shortDate(s.lang, DateTime.parse(x.doneAt)))
                                : todoLine(s.lang, x, today),
                            style: TextStyle(
                                fontSize: 13,
                                color: !x.done && x.date.isNotEmpty && x.date.compareTo(t0) < 0
                                    ? AppColors.warn
                                    : AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(l('todos')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  elevation: 0),
              onPressed: () => editTodo(context, null),
              icon: const Icon(Icons.add),
              label: Text(l('add')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Text(l('todosSub'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
          const SizedBox(height: 8),
          if (s.todos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  Text('✓\n\n${l('todosEmpty')}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                ],
              ),
            ),
          for (final (title, list) in groups)
            if (list.isNotEmpty) ...[
              const SizedBox(height: 10),
              SectionLabel(title),
              Container(
                padding: const EdgeInsets.fromLTRB(4, 2, 14, 2),
                decoration: AppDecor.card(radius: 18),
                child: Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: AppColors.divider),
                      row(list[i]),
                    ],
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// Add ([t] null, optionally on [date]) or change a to-do.
Future<void> editTodo(BuildContext context, Todo? t, {DateTime? date, Todo? draft}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TodoSheet(todo: t, date: date, draft: draft),
    );

class _TodoSheet extends StatefulWidget {
  const _TodoSheet({this.todo, this.date, this.draft});
  final Todo? todo;
  final DateTime? date;

  /// Filled in by voice ("remind me to…"), not saved yet.
  final Todo? draft;

  @override
  State<_TodoSheet> createState() => _TodoSheetState();
}

class _TodoSheetState extends State<_TodoSheet> {
  late final Todo _t;
  late final TextEditingController _title;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final src = widget.todo ?? widget.draft;
    _t = src != null
        ? Todo.fromMap(src.toMap())
        : _fresh(s);
    _title = TextEditingController(text: _t.title);
  }

  /// A new to-do never starts with a time that has already gone by today:
  /// next full hour, or tomorrow 9 AM late in the evening.
  Todo _fresh(AppState s) {
    final now = s.now();
    var day = widget.date ?? now;
    var minutes = 9 * 60;
    final isToday = day.year == now.year && day.month == now.month && day.day == now.day;
    if (isToday && now.hour * 60 + now.minute >= minutes) {
      if (now.hour >= 21) {
        day = DateTime(now.year, now.month, now.day + 1);
      } else {
        minutes = (now.hour + 1) * 60;
      }
    }
    return Todo(title: '', date: ymd(day), minutes: minutes);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = DateTime(s.now().year, s.now().month, s.now().day);
    final sunday = DateTime(today.year, today.month, today.day + (7 - today.weekday) % 7);

    Widget chip(String label, bool on, VoidCallback tap) => ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 15)),
          selected: on,
          showCheckmark: false,
          onSelected: (_) => tap(),
        );
    final picked = _t.day;
    final isToday = picked == today;
    final isTomorrow = picked == today.add(const Duration(days: 1));
    final isSunday = picked == sunday && !isToday;
    final otherDate = picked != null && !isToday && !isTomorrow && !isSunday;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l(widget.todo == null ? 'todoAdd' : 'todoEdit'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: widget.todo == null && widget.draft == null,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 17),
              decoration: InputDecoration(
                hintText: l('todoHint'),
                suffixIcon:
                    s.voiceIn ? MicInField(onText: (x) => setState(() => _title.text = x)) : null,
              ),
            ),
            SectionLabel(l('whenQ')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              chip(l('today'), isToday, () => setState(() => _t.date = ymd(today))),
              chip(l('tomorrowCap'), isTomorrow,
                  () => setState(() => _t.date = ymd(today.add(const Duration(days: 1))))),
              if (sunday != today)
                chip(l('thisSunday'), isSunday, () => setState(() => _t.date = ymd(sunday))),
              chip(otherDate ? '📅 ${shortDate(s.lang, picked)}' : '📅 ${l('pickDate')}', otherDate,
                  () async {
                final d = await safeDatePicker(
                    context: context,
                    initialDate: picked ?? today,
                    firstDate: today.subtract(const Duration(days: 365)),
                    lastDate: DateTime(today.year + 5));
                if (d != null) setState(() => _t.date = ymd(d));
              }),
              chip(
                  l('noDate'),
                  picked == null,
                  () => setState(() {
                        _t.date = '';
                        _t.minutes = -1;
                        _t.repeat = 'none';
                      })),
            ]),
            if (picked != null) ...[
              const SizedBox(height: 6),
              SectionLabel(l('remindAt')),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in [9 * 60, 13 * 60, 18 * 60])
                  chip(timeText(s.lang, m), _t.minutes == m, () => setState(() => _t.minutes = m)),
                chip(
                    ![-1, 540, 780, 1080].contains(_t.minutes)
                        ? '🕘 ${timeText(s.lang, _t.minutes)}'
                        : '🕘 ${l('otherTime')}',
                    ![-1, 540, 780, 1080].contains(_t.minutes), () async {
                  final x = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                          hour: _t.minutes >= 0 ? _t.minutes ~/ 60 : 9,
                          minute: _t.minutes >= 0 ? _t.minutes % 60 : 0));
                  if (x != null) setState(() => _t.minutes = x.hour * 60 + x.minute);
                }),
                chip(l('noReminder'), _t.minutes < 0, () => setState(() => _t.minutes = -1)),
              ]),
              const SizedBox(height: 6),
              SectionLabel(l('repeatQ')),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in ['none', 'week', 'month', 'quarter'])
                  chip(l('rep_$r'), _t.repeat == r, () => setState(() => _t.repeat = r)),
              ]),
            ],
            const SizedBox(height: 16),
            ListenableBuilder(
              listenable: _title,
              builder: (context, _) => FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: _title.text.trim().isEmpty
                    ? null
                    : () async {
                        _t.title = _title.text.trim();
                        if (_t.date != widget.todo?.date) _t.anchorDay = _t.day?.day ?? 0;
                        await s.saveTodo(_t);
                        if (context.mounted) {
                          Navigator.pop(context);
                          if (widget.draft != null)
                            showSaved(context, s.lang, text: l('todoSaved'));
                        }
                      },
                child: Text(l('save'), style: const TextStyle(fontSize: 18)),
              ),
            ),
            if (widget.todo != null)
              TextButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(context);
                  final binId = await s.deleteTodo(widget.todo!);
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                      content: Text(l('movedToBin')),
          duration: const Duration(seconds: 8), // time to notice and undo
                      persist: false,
                      action: SnackBarAction(
                          label: l('undo'), onPressed: () => s.restoreFromBin(binId)),
                    ));
                },
                icon: Icon(Icons.delete_outline, color: AppColors.warn),
                label: Text(l('delete'), style: TextStyle(color: AppColors.warn)),
              ),
          ],
        ),
      ),
    );
  }
}
