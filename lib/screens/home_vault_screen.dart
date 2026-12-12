// My home: appliances (warranty, service, repairs), documents, contacts.
// Everything is kept on this phone; photos stay inside the app.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart' show ymd;
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import '../vault.dart';
import 'bin_screen.dart';
import 'contacts_screen.dart';
import 'todos_screen.dart';
import 'settings_screen.dart' show turnOnAppLock;
import 'grocery_screen.dart' show GroceryHomeScreen;
import 'dhobi_photos.dart' show askPhotoSource;
import 'widgets.dart';

String _f(String s, Map<String, String> v) {
  var out = s;
  v.forEach((k, x) => out = out.replaceAll('{$k}', x));
  return out;
}

/// Takes or picks a photo and keeps a copy inside the app. Returns its path.
Future<String?> takeHomePhoto(BuildContext context, String lang) async {
  final src = await askPhotoSource(context, lang);
  if (src == null || !context.mounted) return null;
  final shot = await pickHouseholdPhoto(context, src);
  if (shot == null) return null;
  try {
  final dir = Directory('${(await getApplicationSupportDirectory()).path}/home');
  if (!await dir.exists()) await dir.create(recursive: true);
  final path = '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.jpg';
  await File(shot.path).copy(path);
  return path;
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(lang, 'photoFailed'))));
    return null;
  }
}

Widget _photo(String path, {double? h, BoxFit fit = BoxFit.cover}) {
  final f = path.isEmpty ? null : File(path);
  if (f == null || !f.existsSync()) {
    return Container(
      height: h,
      color: AppColors.primarySoft,
      alignment: Alignment.center,
      child: f == null ? const Text('🧾', style: TextStyle(fontSize: 28)) : Builder(builder: (context) => Tooltip(message: tr(context.read<AppState>().lang, 'missingPhoto'), child: const Icon(Icons.broken_image_outlined))),
    );
  }
  return Image.file(f, height: h, width: double.infinity, fit: fit);
}

Future<DateTime?> _pickDate(BuildContext context, DateTime initial, {DateTime? last}) =>
    safeDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(1990),
        lastDate: last ?? DateTime(2100));

String _when(String lang, DateTime d, DateTime today) {
  final n = d.difference(DateTime(today.year, today.month, today.day)).inDays;
  if (n < 0) return tr(lang, 'expLate').replaceAll('{n}', '${-n}');
  if (n == 0) return tr(lang, 'expDueToday');
  if (n == 1) return tr(lang, 'expDueTomorrow');
  // Far off: just the date (calm), not "in 181 days".
  if (n > 30) return dateYear(lang, d, today);
  return '${tr(lang, 'expDueIn').replaceAll('{n}', '$n')} · ${shortDate(lang, d)}';
}

// ───────────────────────────── My home ─────────────────────────────

class MyHomeScreen extends StatelessWidget {
  const MyHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final inWarranty = s.appliances.where((a) => (a.warrantyDaysLeft(today) ?? -1) >= 0).length;
    final next = s.servicesDue(days: 3650);

    Widget tile(String emoji, String title, String sub, VoidCallback onTap) => Material(
          color: AppColors.card,
          elevation: AppColors.dark ? 0 : 3,
          shadowColor: const Color(0x55502D0A),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: AppColors.dark ? BorderSide(color: AppColors.border) : BorderSide.none),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 30)),
                  const SizedBox(height: 6),
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  Text(sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                ],
              ),
            ),
          ),
        );

    // Coming up: services, warranties ending, renewals (next 30 days).
    final soon = <(DateTime, String, String, String, VoidCallback?)>[
      for (final (a, d) in s.servicesDue(days: 30))
        (
          d,
          '${a.emoji} ${a.name} · ${l('serviceWord')}',
          _when(s.lang, d, today),
          'logServiceAction',
          () => logServiceFlow(context, a, isService: true)
        ),
      for (final a in s.warrantiesEnding())
        (
          DateTime.parse(a.warrantyUntil),
          '${a.emoji} ${a.name} · ${l('warrantyEnds')}',
          _when(s.lang, DateTime.parse(a.warrantyUntil), today),
          'open',
          () => go(ApplianceScreen(id: a.id!))
        ),
      for (final d in s.renewalsDue())
        (
          DateTime.parse(d.renewDate),
          '${d.emoji} ${d.title} · ${l('renewWord')}',
          _when(s.lang, DateTime.parse(d.renewDate), today),
          'renewAction',
          () => go(DocForm(edit: d))
        ),
      for (final t in s.todosDue)
        if (t.day != null)
          (t.day!, t.title, todoLine(s.lang, t, today), 'doneBtn', () => completeTodoFlow(context, t)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    return Scaffold(
      appBar: AppBar(title: Text(l('homeTab'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Text(l('myHomeSub'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
          const SizedBox(height: 14),
          // Fixed, compact height: all five fit on one screen.
          GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              // Padding and picture stay the same; the two lines of text grow.
              mainAxisExtent: 50 + 104 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
            ),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              tile('🛒', l('groceries'),
                  s.groceries.isEmpty
                      ? l('groceriesTileNone')
                      : _f(l(s.groceries.length == 1 ? 'groceriesTileOne' : 'groceriesTileN'),
                          {'n': '${s.groceries.length}'}),
                  () => go(const GroceryHomeScreen())),
              tile(
                  '🧊',
                  l('appliances'),
                  next.isEmpty ? _f(l('appliancesSub'), {'n': '${s.appliances.length}', 'w': '$inWarranty'}) : '${next.first.$1.name} · ${_when(s.lang, next.first.$2, today)}',
                  () => go(const AppliancesScreen())),
              tile('📄', l('documents'),
                  '${_f(l(s.documents.length == 1 ? 'docsCountOne' : 'docsCountN'), {'n': '${s.documents.length}'})} · ${l(s.lockEnabled ? 'docsLockShortOn' : 'docsLockShortOff')}',
                  () => go(const DocumentsScreen())),
              tile('📞', l('contactsTitle'), l('contactsTile'), () => go(const ContactsScreen())),
              tile(
                  '✓',
                  l('todos'),
                  s.todosDue.isEmpty
                      ? _f(l('todosTile'), {'n': '${s.todos.where((x) => !x.done).length}'})
                      : _f(l('todosToday'), {'n': '${s.todosDue.length}'}),
                  () => go(const TodosScreen())),
            ],
          ),
          // Deleted items: needed rarely, so a quiet link, not a big tile.
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => go(const BinScreen()),
              icon: const Text('🗑️', style: TextStyle(fontSize: 18)),
              label: Text(l('binTitle')),
            ),
          ),
          if (soon.isNotEmpty) ...[
            const SizedBox(height: 18),
            SectionLabel(l('comingUp')),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                children: [
                  for (var i = 0; i < soon.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.divider),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(soon[i].$2,
                                    style:
                                        const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                Text(soon[i].$3,
                                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
                              ],
                          ),
                          if (soon[i].$5 != null)
                            OutlinedButton(onPressed: soon[i].$5, child: Text(l(soon[i].$4))),
                        ],
                      ),
                    ),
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

// ───────────────────────────── Appliances ─────────────────────────────

class AppliancesScreen extends StatelessWidget {
  const AppliancesScreen({super.key, this.scheduledOnly = false});

  /// "Upkeep": only things with a service schedule, by next service.
  final bool scheduledOnly;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    final list = scheduledOnly ? [for (final (a, _) in s.servicesDue(days: 3650)) a] : s.appliances;
    return Scaffold(
      appBar: AppBar(
        title: Text(l(scheduledOnly ? 'upkeep' : 'appliances')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  elevation: 0),
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const ApplianceForm())),
              icon: const Icon(Icons.add),
              label: Text(l('add')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text('🧊\n\n${l(scheduledOnly ? 'upkeepEmpty' : 'appliancesEmpty')}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.divider),
                    InkWell(
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => ApplianceScreen(id: list[i].id!))),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Text(list[i].emoji, style: const TextStyle(fontSize: 28)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(list[i].name,
                                      style: const TextStyle(
                                          fontSize: 16, fontWeight: FontWeight.w700)),
                                  Text(_applianceLine(s.lang, list[i], today),
                                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right, color: AppColors.muted),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _applianceLine(String lang, Appliance a, DateTime today) {
  final parts = <String>[];
  final next = a.nextService();
  if (next != null) {
    final w = tr(lang, 'serviceWord');
    parts.add('${w[0].toUpperCase()}${w.substring(1)}: ${_when(lang, next, today)}');
  }
  final w = a.warrantyDaysLeft(today);
  if (w != null) {
    parts.add(w >= 0
        ? _f(tr(lang, 'warrantyTill'), {'d': dateYear(lang, DateTime.parse(a.warrantyUntil), today)})
        : tr(lang, 'warrantyOver'));
  }
  if (parts.isEmpty && a.brand.isNotEmpty) parts.add(a.brand);
  return parts.join(' · ');
}

class ApplianceScreen extends StatelessWidget {
  const ApplianceScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final a = s.appliances.where((x) => x.id == id).firstOrNull;
    if (a == null) return Scaffold(appBar: AppBar());
    final today = s.now();
    final logs = s.logsFor(a);
    final w = a.warrantyDaysLeft(today);
    final next = a.nextService();

    return Scaffold(
      appBar: AppBar(
        title: Text('${a.emoji} ${a.name}'),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => ApplianceForm(edit: a))),
            child: Text(l('edit')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: AppDecor.card(radius: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: a.photo.isEmpty
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => PhotoView(path: a.photo, title: a.name))),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(width: 92, height: 92, child: _photo(a.photo)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (a.brand.isNotEmpty)
                        Text(a.brand,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      if (a.bought.isNotEmpty || a.price > 0)
                        Text(
                            [
                              if (a.bought.isNotEmpty)
                                _f(l('boughtOn'),
                                    {'d': shortDate(s.lang, DateTime.parse(a.bought))}),
                              if (a.price > 0) rupees(a.price),
                            ].join(' · '),
                            style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      if (a.shop.isNotEmpty)
                        Text(a.shop, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      if (a.brand.isEmpty && a.bought.isEmpty && a.price <= 0 && w == null)
                        TextButton.icon(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => ApplianceForm(edit: a))),
                          icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                          label: Text(l('applianceDetailsHint'),
                              style: const TextStyle(fontSize: 14.5, height: 1.4)),
                        ),
                      if (w != null) ...[
                        const SizedBox(height: 8),
                        Text(
                            _f(l('warrantyTill'),
                                {'d': dateYear(s.lang, DateTime.parse(a.warrantyUntil), s.now())}),
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: a.warrantyUsed(today),
                            minHeight: 8,
                            color: w >= 0 ? AppColors.success : AppColors.muted,
                            backgroundColor: AppColors.divider,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(w >= 0 ? _f(l('warrantyLeft'), {'n': '$w'}) : l('warrantyOver'),
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: w >= 0 ? AppColors.success : AppColors.muted)),
                      ],
                      if (a.partWarranties.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        for (final pw in a.partWarranties)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Builder(builder: (_) {
                              final d = DateTime.tryParse(pw.until);
                              final left = pw.daysLeft(today);
                              return Text(
                                '${pw.part}: ${d == null ? l('notSet') : dateYear(s.lang, d, today)}'
                                '${left != null && left >= 0 ? ' (${left}d)' : ''}',
                                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                              );
                            }),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (next != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              // Orange only when it's close; a calm card otherwise.
              decoration: next.difference(today).inDays <= 7
                  ? BoxDecoration(
                      color: AppColors.warnSoft, borderRadius: BorderRadius.circular(18))
                  : AppDecor.card(radius: 18),
              child: Row(
                children: [
                  const Text('🛠️', style: TextStyle(fontSize: 24)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_f(l('serviceEvery'), {'n': '${a.serviceMonths}'}),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        Text('${l('nextWord')}: ${_when(s.lang, next, today)}',
                            style: TextStyle(fontSize: 13, color: AppColors.warnText)),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                    onPressed: () => logServiceFlow(context, a, isService: true),
                    child: Text(l('doneBtn')),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: AppDecor.card(radius: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(l('serviceRepairs'),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => logServiceFlow(context, a, isService: false),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(l('add')),
                    ),
                  ],
                ),
                if (logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(l('logsEmpty'), style: TextStyle(color: AppColors.muted)),
                  ),
                for (final g in logs)
                  InkWell(
                    onLongPress: () => _confirmDeleteLog(context, s, g),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.what.isEmpty ? l('serviceWord') : g.what,
                                    style:
                                        const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                Text(
                                    [
                                      shortDate(s.lang, DateTime.parse(g.date)),
                                      if (g.by.isNotEmpty) g.by
                                    ].join(' · '),
                                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
                              ],
                            ),
                          ),
                          Text(rupees(g.cost),
                              style: const TextStyle(
                                  fontFamily: amountFont, fontWeight: FontWeight.w700)),
                          IconButton(
                            tooltip: l('delete'),
                            icon: Icon(Icons.delete_outline, size: 20, color: AppColors.muted),
                            onPressed: () => _confirmDeleteLog(context, s, g),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (logs.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                        color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        Expanded(
                            child: Text(l('spentOnIt'),
                                style: const TextStyle(fontWeight: FontWeight.w800))),
                        Text(rupees(s.upkeepCost(a)),
                            style: const TextStyle(
                                fontFamily: amountFont, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(l('logsToExpenses'), style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ],
      ),
    );
  }
}

Future<void> _confirmDeleteLog(BuildContext context, AppState s, ApplianceLog g) async {
  String l(String k) => tr(s.lang, k);
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l('logDeleteQ')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
        FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.warn),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l('delete'))),
      ],
    ),
  );
  if (yes == true) await s.deleteLog(g);
}

/// "Done" (a service) or "Add" (service or repair): date, what, cost, who.
Future<void> logServiceFlow(BuildContext context, Appliance a, {required bool isService}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LogSheet(appliance: a, isService: isService),
    );

class _LogSheet extends StatefulWidget {
  const _LogSheet({required this.appliance, required this.isService});
  final Appliance appliance;
  final bool isService;

  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  final _cost = TextEditingController();
  final _what = TextEditingController();
  final _by = TextEditingController();
  late bool _service = widget.isService;
  late DateTime _date = context.read<AppState>().now();

  @override
  void dispose() {
    _cost.dispose();
    _what.dispose();
    _by.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final a = widget.appliance;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${a.emoji} ${a.name}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Row(children: [
              for (final (v, k) in [(true, 'serviceWordCap'), (false, 'repairWord')]) ...[
                Expanded(
                  child: ChoiceChip(
                    label: SizedBox(
                        width: double.infinity, child: Text(l(k), textAlign: TextAlign.center)),
                    selected: _service == v,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _service = v),
                  ),
                ),
                if (v) const SizedBox(width: 10),
              ],
            ]),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await _pickDate(context, _date, last: s.now());
                if (d != null) setState(() => _date = d);
              },
              icon: const Icon(Icons.event),
              label: Text(shortDate(s.lang, _date)),
            ),
            const SizedBox(height: 12),
            AmountBox(question: l('logCost'), controller: _cost, hint: l('logCostHint')),
            const SizedBox(height: 8),
            TextField(
              controller: _what,
              maxLength: 40,
              decoration: InputDecoration(labelText: l('logWhat'), hintText: l('logWhatHint')),
            ),
            TextField(
              controller: _by,
              maxLength: 40,
              decoration: InputDecoration(labelText: l('logBy')),
            ),
            const SizedBox(height: 8),
            ListenableBuilder(
              listenable: _cost,
              builder: (context, _) {
                final cost = _cost.text.trim().isEmpty ? 0.0 : parseAmount(_cost.text);
                return FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: cost == null
                      ? null
                      : () async {
                          final c =
                              _cost.text.trim().isEmpty ? 0.0 : (parseAmount(_cost.text) ?? 0);
                          await s.logService(
                              a,
                              ApplianceLog(
                                  applianceId: a.id!,
                                  date: ymd(_date),
                                  what: _what.text.trim().isEmpty
                                      ? l(_service ? 'serviceWordCap' : 'repairWord')
                                      : _what.text.trim(),
                                  cost: c,
                                  by: _by.text.trim()),
                              isService: _service);
                          if (context.mounted) Navigator.pop(context);
                        },
                  child: Text(l('save'), style: const TextStyle(fontSize: 18)),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class ApplianceForm extends StatefulWidget {
  const ApplianceForm({super.key, this.edit});
  final Appliance? edit;

  @override
  State<ApplianceForm> createState() => _ApplianceFormState();
}

class _ApplianceFormState extends State<ApplianceForm> {
  late final Appliance _a;
  late final TextEditingController _name, _brand, _price, _shop;
  /// A new appliance starts with nothing chosen (it is saved as Other if left).
  late bool _kindPicked = widget.edit != null;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final e = widget.edit;
    _a = e == null
        ? Appliance(name: '', since: ymd(s.now()), partWarranties: [])
        : Appliance.fromMap(e.toMap());
    _a.partWarranties = List.of(_a.partWarranties);
    _name = TextEditingController(text: _a.name);
    _brand = TextEditingController(text: _a.brand);
    _price = TextEditingController(text: _a.price > 0 ? qtyText(_a.price) : '');
    _shop = TextEditingController(text: _a.shop);
  }

  @override
  void dispose() {
    for (final c in [_name, _brand, _price, _shop]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(s.lang, 'nameNeeded'))));
      return;
    }
    if (amountError(s.lang, _price.text) != null) return;
    _a
      ..name = _name.text.trim()
      ..brand = _brand.text.trim()
      ..price = parseAmount(_price.text) ?? 0
      ..shop = _shop.text.trim();
    await s.saveAppliance(_a);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    String dateText(String d) => d.isEmpty ? l('notSet') : dateYear(s.lang, DateTime.parse(d), s.now());
    final boughtOrToday = DateTime.tryParse(_a.bought) ?? s.now();

    Widget dateRow(String label, String value, Future<void> Function() pick,
            {VoidCallback? clear}) =>
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          subtitle: Text(value,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (clear != null) IconButton(onPressed: clear, icon: const Icon(Icons.close)),
            TextButton(onPressed: pick, child: Text(l('change'))),
          ]),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(l(widget.edit == null ? 'applianceAdd' : 'applianceEdit')),
        actions: [
          if (widget.edit != null)
            IconButton(
              tooltip: l('delete'),
              icon: Icon(Icons.delete_outline, color: AppColors.warn),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final nav = Navigator.of(context);
                final binId = await s.deleteAppliance(widget.edit!);
                // Close the form and the (now deleted) appliance's page.
                nav.pop();
                if (nav.canPop()) nav.pop();
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text(l('movedToBin')),
          duration: const Duration(seconds: 8), // time to notice and undo
                    persist: false,
                    action:
                        SnackBarAction(label: l('undo'), onPressed: () => s.restoreFromBin(binId)),
                  ));
              },
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
            onPressed: () => _save(s),
            child: Text(l('save'), style: const TextStyle(fontSize: 18)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          SectionLabel(l('applianceWhat')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in applianceKinds.entries)
                ChoiceChip(
                  label: Text('${e.value} ${l('ak_${e.key}')}'),
                  selected: _kindPicked && _a.kind == e.key,
                  showCheckmark: false,
                  onSelected: (_) => setState(() {
                    _kindPicked = true;
                    _a.kind = e.key;
                    if (_name.text.trim().isEmpty) _name.text = l('ak_${e.key}');
                    // The usual service for the kind, when not set yet.
                    if (_a.serviceMonths == 0) {
                      _a.serviceMonths = const {
                            'ac': 6,
                            'purifier': 3,
                            'geyser': 12,
                            'car': 6,
                            'bike': 3
                          }[e.key] ??
                          0;
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            maxLength: 40,
            decoration:
                InputDecoration(labelText: l('applianceName'), hintText: l('applianceNameHint')),
          ),
          TextField(
            controller: _brand,
            maxLength: 40,
            decoration: InputDecoration(labelText: l('applianceBrand')),
          ),
          dateRow(l('boughtWhen'), dateText(_a.bought), () async {
            final d = await _pickDate(context, boughtOrToday, last: s.now());
            if (d != null) setState(() => _a.bought = ymd(d));
          }, clear: _a.bought.isEmpty ? null : () => setState(() => _a.bought = '')),
          AmountBox(question: l('appliancePrice'), controller: _price, hint: l('ifYouWant')),
          const SizedBox(height: 8),
          TextField(
            controller: _shop,
            maxLength: 40,
            decoration: InputDecoration(labelText: l('applianceShop')),
          ),
          const SizedBox(height: 4),
          SectionLabel(l('warrantySec')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            // Picked one stays marked; no purchase date means bought today
            // (shown above, so the end date is never a guess).
            for (final mo in [6, 12, 24, 36, 60, 120])
              ChoiceChip(
                label: Text(mo == 6
                    ? l('months6')
                    : mo == 12
                        ? l('yearsOne')
                        : _f(l('yearsN'), {'n': '${mo ~/ 12}'})),
                showCheckmark: false,
                selectedColor: AppColors.primarySoft,
                selected: _a.warrantyUntil.isNotEmpty &&
                    _a.warrantyUntil ==
                        ymd(DateTime(boughtOrToday.year, boughtOrToday.month + mo, boughtOrToday.day - 1)),
                onSelected: (_) => setState(() {
                  if (_a.bought.isEmpty) _a.bought = ymd(s.now());
                  final b = boughtOrToday;
                  _a.warrantyUntil = ymd(DateTime(b.year, b.month + mo, b.day - 1));
                }),
              ),
          ]),
          dateRow(l('warrantyUntilLabel'), dateText(_a.warrantyUntil), () async {
            final d = await _pickDate(context, DateTime.tryParse(_a.warrantyUntil) ?? s.now());
            if (d != null) setState(() => _a.warrantyUntil = ymd(d));
          }, clear: _a.warrantyUntil.isEmpty ? null : () => setState(() => _a.warrantyUntil = '')),
          if (_a.partWarranties.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (var i = 0; i < _a.partWarranties.length; i++)
                  InputChip(
                    label: Builder(builder: (_) {
                      final pw = _a.partWarranties[i];
                      final d = DateTime.tryParse(pw.until);
                      return Text(
                          '${pw.part} · ${d == null ? l('notSet') : dateYear(s.lang, d, s.now())}');
                    }),
                    onDeleted: () => setState(() => _a.partWarranties.removeAt(i)),
                  ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                final added = await showDialog<PartWarranty>(
                  context: context,
                  builder: (_) => _PartWarrantyDialog(
                    boughtOrToday: boughtOrToday,
                    lang: s.lang,
                    cancelLabel: l('cancel'),
                    addLabel: l('add'),
                  ),
                );
                if (added != null && mounted) setState(() => _a.partWarranties.add(added));
              },
              icon: const Icon(Icons.add, size: 18),
              label: Text(l('addPartWarranty')),
            ),
          ),
          SectionLabel(l('serviceSec')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in [0, 3, 6, 12])
              ChoiceChip(
                label: Text(m == 0 ? l('serviceNone') : _f(l('serviceEvery'), {'n': '$m'})),
                selected: _a.serviceMonths == m,
                showCheckmark: false,
                onSelected: (_) => setState(() => _a.serviceMonths = m),
              ),
          ]),
          if (_a.serviceMonths > 0)
            dateRow(l('lastServiceLabel'), dateText(_a.lastService), () async {
              final d = await _pickDate(context, DateTime.tryParse(_a.lastService) ?? s.now(),
                  last: s.now());
              if (d != null) setState(() => _a.lastService = ymd(d));
            }, clear: _a.lastService.isEmpty ? null : () => setState(() => _a.lastService = '')),
          const SizedBox(height: 8),
          SectionLabel(l('billPhoto')),
          Row(children: [
            if (_a.photo.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(width: 72, height: 72, child: _photo(_a.photo)),
              ),
            if (_a.photo.isNotEmpty) const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final p = await takeHomePhoto(context, s.lang);
                if (p != null) setState(() => _a.photo = p);
              },
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(l(_a.photo.isEmpty ? 'addPhoto' : 'changePhoto')),
            ),
          ]),
        ],
      ),
    );
  }
}

/// A photo, full screen, with pinch to zoom.
class PhotoView extends StatelessWidget {
  const PhotoView({super.key, required this.path, required this.title});
  final String path;
  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
            title: Text(title), backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: InteractiveViewer(
          maxScale: 5,
          child: Center(child: _photo(path, fit: BoxFit.contain)),
        ),
      );
}

// ───────────────────────────── Documents ─────────────────────────────

class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();
    return Scaffold(
      appBar: AppBar(
        title: Text(l('documents')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  elevation: 0),
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const DocForm())),
              icon: const Icon(Icons.add),
              label: Text(l('add')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: AppColors.successSoft, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('🔒 ${l(s.lockEnabled ? 'docsLocked' : 'docsLockOff')}',
                  style: TextStyle(fontSize: 13.5, color: AppColors.success)),
              if (!s.lockEnabled)
                TextButton(
                    onPressed: () => turnOnAppLock(context, s), child: Text(l('docsTurnOnLock'))),
            ]),
          ),
          const SizedBox(height: 12),
          if (s.documents.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Text('📄\n\n${l('docsEmpty')}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: AppColors.muted)),
            )
          else
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.9 /
                  MediaQuery.textScalerOf(context)
                      .scale(1)
                      .clamp(1.0, 2.0), // taller with large text
              children: [
                for (final d in s.documents)
                  Material(
                    color: AppColors.card,
                    clipBehavior: Clip.antiAlias,
                    elevation: AppColors.dark ? 0 : 3,
                    shadowColor: const Color(0x55502D0A),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: InkWell(
                      onTap: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => DocForm(edit: d))),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: d.photo.isEmpty
                                ? Container(
                                    color: AppColors.primarySoft,
                                    alignment: Alignment.center,
                                    child: Text(d.emoji, style: const TextStyle(fontSize: 34)))
                                : _photo(d.photo),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${d.emoji} ${d.title}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                                if (d.renewDate.isNotEmpty)
                                  Text(
                                      _f(l('renewsOn'),
                                          {'d': _when(s.lang, DateTime.parse(d.renewDate), today)}),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: (d.renewDaysLeft(today) ?? 99) <= 14
                                              ? AppColors.warn
                                              : AppColors.muted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class DocForm extends StatefulWidget {
  const DocForm({super.key, this.edit});
  final HomeDoc? edit;

  @override
  State<DocForm> createState() => _DocFormState();
}

class _DocFormState extends State<DocForm> {
  late final HomeDoc _d =
      widget.edit == null ? HomeDoc(title: '') : HomeDoc.fromMap(widget.edit!.toMap());
  late final _title = TextEditingController(text: _d.title);
  late final _note = TextEditingController(text: _d.note);

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(
        title: Text(l(widget.edit == null ? 'docAdd' : 'docEdit')),
        actions: [
          if (widget.edit != null)
            IconButton(
              tooltip: l('delete'),
              icon: Icon(Icons.delete_outline, color: AppColors.warn),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final nav = Navigator.of(context);
                final binId = await s.deleteDocument(widget.edit!);
                nav.pop();
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text(l('movedToBin')),
          duration: const Duration(seconds: 8), // time to notice and undo
                    persist: false,
                    action:
                        SnackBarAction(label: l('undo'), onPressed: () => s.restoreFromBin(binId)),
                  ));
              },
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
            onPressed: () async {
              if (_title.text.trim().isEmpty) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(l('nameNeeded'))));
                return;
              }
              _d
                ..title = _title.text.trim()
                ..note = _note.text.trim();
              await s.saveDocument(_d);
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(l('save'), style: const TextStyle(fontSize: 18)),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(l('photoLocal'), style: TextStyle(color: AppColors.muted)),
          if (_d.photo.isNotEmpty && !File(_d.photo).existsSync()) Text(l('missingPhoto')),
          GestureDetector(
            onTap: _d.photo.isEmpty
                ? null
                : () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => PhotoView(path: _d.photo, title: _d.title))),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(height: 200, child: _photo(_d.photo)),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final p = await takeHomePhoto(context, s.lang);
              if (p != null) setState(() => _d.photo = p);
            },
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(l(_d.photo.isEmpty ? 'addPhoto' : 'changePhoto')),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in docKinds.entries)
                ChoiceChip(
                  label: Text('${e.value} ${l('dk_${e.key}')}'),
                  selected: _d.kind == e.key,
                  showCheckmark: false,
                  onSelected: (_) => setState(() {
                    _d.kind = e.key;
                    if (_title.text.trim().isEmpty) _title.text = l('dk_${e.key}');
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            maxLength: 40,
            decoration: InputDecoration(labelText: l('docTitle')),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l('renewLabel')),
            subtitle: Text(
                _d.renewDate.isEmpty
                    ? l('notSet')
                    : dateYear(s.lang, DateTime.parse(_d.renewDate), s.now()),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_d.renewDate.isNotEmpty)
                IconButton(
                    onPressed: () => setState(() => _d.renewDate = ''),
                    icon: const Icon(Icons.close)),
              TextButton(
                onPressed: () async {
                  final d = await _pickDate(context, DateTime.tryParse(_d.renewDate) ?? s.now());
                  if (d != null) setState(() => _d.renewDate = ymd(d));
                },
                child: Text(l('change')),
              ),
            ]),
          ),
          Text(l('renewHint'), style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLength: 120,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(labelText: l('docNote'), hintText: l('docNoteHint')),
          ),
        ],
      ),
    );
  }
}

class _PartWarrantyDialog extends StatefulWidget {
  const _PartWarrantyDialog({
    required this.boughtOrToday,
    required this.lang,
    required this.cancelLabel,
    required this.addLabel,
  });

  final DateTime boughtOrToday;
  final String lang;
  final String cancelLabel;
  final String addLabel;

  @override
  State<_PartWarrantyDialog> createState() => _PartWarrantyDialogState();
}

class _PartWarrantyDialogState extends State<_PartWarrantyDialog> {
  final _partCtrl = TextEditingController();
  int _months = 12;
  String? _error;

  @override
  void dispose() {
    _partCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String l(String k) => tr(widget.lang, k);
    return AlertDialog(
      title: Text(l('partWarrantyTitle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in ['PCB', 'Compressor', 'Drum / Motor', 'Remote', 'Panel', 'Battery'])
                  ActionChip(
                    label: Text(p),
                    onPressed: () => setState(() {
                      _partCtrl.text = p;
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _partCtrl,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: l('partNameLabel'),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (m, lbl) in [
                  (6, l('months6')),
                  (12, l('yearsOne')),
                  (24, l('yearsN').replaceAll('{n}', '2')),
                  (36, l('yearsN').replaceAll('{n}', '3')),
                  (48, l('yearsN').replaceAll('{n}', '4')),
                  (60, l('yearsN').replaceAll('{n}', '5')),
                  (120, l('yearsN').replaceAll('{n}', '10')),
                ])
                  ChoiceChip(
                    label: Text(lbl),
                    selected: _months == m,
                    onSelected: (_) => setState(() => _months = m),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(widget.cancelLabel)),
        FilledButton(
          onPressed: () {
            final name = _partCtrl.text.trim();
            if (name.isEmpty) {
              setState(() => _error = l('partNameRequired'));
              return;
            }
            final b = widget.boughtOrToday;
            final until = ymd(DateTime(b.year, b.month + _months, b.day - 1));
            Navigator.pop(context, PartWarranty(part: name, until: until));
          },
          child: Text(widget.addLabel),
        ),
      ],
    );
  }
}

/// "4 Dec" this year, "4 Dec 2028" any other year.
String dateYear(String lang, DateTime d, DateTime today) =>
    d.year == today.year ? shortDate(lang, d) : '${shortDate(lang, d)} ${d.year}';
