import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../bill_scan.dart';
import '../grocery.dart';
import '../models.dart' show ymd;
import '../strings.dart';
import '../theme.dart';
import '../voice.dart';
import 'brand_card.dart';
import 'bill_screen.dart' show whatsappNumber;
import 'voice_screen.dart' show MicInField;
import 'widgets.dart';
import '../numbers.dart';

/// The cart button on Today: always in the same corner, never scrolled
/// away. Opens straight onto the items (today's unfinished list, or a new one).
class GroceryFab extends StatelessWidget {
  const GroceryFab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final unpaid = groceryUnpaid(s.groceries);
    return FloatingActionButton.extended(
      heroTag: 'groceries',
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      onPressed: () => openGroceries(context, s),
      icon: const Text('🛒', style: TextStyle(fontSize: 26)),
      label: Text(unpaid > 0 ? '${l('groceries')} · ${rupees(unpaid)}' : l('groceries'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    );
  }
}

/// Opens the saved lists page (or, the very first time, straight onto the
/// items).
Future<void> openGroceries(BuildContext context, AppState s) async {
  await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => s.groceries.isEmpty
              ? GroceryPickScreen(list: GroceryList(date: ymd(s.now()), lines: []))
              : const GroceryHomeScreen()));
}

/// "Groceries" or "Vegetables" for a list.
String listTitle(String lang, GroceryList g) => tr(lang, g.isVeg ? 'vegList' : 'groceries');

/// Start a list, repeat the last one, or open an earlier list.
class GroceryHomeScreen extends StatelessWidget {
  const GroceryHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final lists = s.groceries;
    void open(GroceryList g) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => GroceryListScreen(list: g)));

    return Scaffold(
      appBar: AppBar(title: Text(l('groceries'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final kind in ['grocery', 'veg']) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64),
                  backgroundColor: kind == 'veg' ? AppColors.success : AppColors.primary),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => GroceryPickScreen(
                          fromHome: true,
                          list: GroceryList(kind: kind, date: ymd(s.now()), lines: [])))),
              icon: Text(kind == 'veg' ? '🥕' : '🛒', style: const TextStyle(fontSize: 26)),
              label: Text(l(kind == 'veg' ? 'grNewVeg' : 'grNew'),
                  style: const TextStyle(fontSize: 19)),
            ),
            const SizedBox(height: 12),
          ],
          if (lists.isNotEmpty) ...[
            for (final prev in [
              lists.where((x) => !x.isVeg).firstOrNull,
              lists.where((x) => x.isVeg).firstOrNull,
            ].nonNulls) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                // Opens a copy to check; saved only when something is kept.
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => GroceryPickScreen(list: prev.copyFor(s.now()), fromHome: true))),
                icon: const Icon(Icons.replay),
                label: Text('${l('grSame')} (${listTitle(s.lang, prev)})',
                    style: const TextStyle(fontSize: 17)),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 16),
            SectionLabel(l('grOld')),
            for (final g in lists)
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: Text(g.isVeg ? '🥕' : '🛒', style: const TextStyle(fontSize: 28)),
                  title: Text(shortDate(s.lang, DateTime.parse(g.date)),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  subtitle: Text('${listTitle(s.lang, g)} · '
                      '${l(g.lines.length == 1 ? 'grItemsOne' : 'grItems').replaceAll('{n}', '${g.lines.length}')}'),
                  trailing: g.amount > 0
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(rupees(g.amount),
                                  style: const TextStyle(
                                      fontFamily: amountFont,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700)),
                              if (!g.paid)
                                Text(l('grUnpaid'),
                                    style: TextStyle(fontSize: 12, color: AppColors.warn)),
                            ],
                          ),
                        )
                      : Text(l('grAddBill'),
                          style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                  onTap: () => open(g),
                ),
              ),
          ] else ...[
            const SizedBox(height: 24),
            Text(l('grEmpty'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: AppColors.muted)),
          ],
        ],
      ),
    );
  }
}

/// Asks how much of an item: quick buttons for its unit, or typed text.
/// Returns the quantity text, '' to remove, or null if closed.
Future<String?> askGroceryQty(
    BuildContext context, String lang, String title, GUnit unit, String current) {
  String l(String k) => tr(lang, k);
  final typed = TextEditingController(text: current);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('$title · ${l('grHowMuch')}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final q in quickQtys(unit, lang))
                    SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: q == current ? AppColors.primary : AppColors.card,
                          foregroundColor: q == current ? Colors.white : AppColors.ink,
                          side: BorderSide(color: AppColors.border, width: 2),
                        ),
                        onPressed: () => Navigator.pop(ctx, q),
                        child: Text(q,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: typed,
                style: const TextStyle(fontSize: 18),
                decoration: InputDecoration(
                  hintText: l('grOwn'),
                  prefixIcon: MicInField(onText: (t) {
                    if (t.isNotEmpty) Navigator.pop(ctx, t);
                  }),
                  suffixIcon: IconButton(
                    icon: Icon(Icons.check_circle, color: AppColors.success, size: 32),
                    onPressed: () {
                      final t = typed.text.trim();
                      if (t.isNotEmpty) Navigator.pop(ctx, t);
                    },
                  ),
                ),
                onSubmitted: (t) {
                  if (t.trim().isNotEmpty) Navigator.pop(ctx, t.trim());
                },
              ),
              if (current.isNotEmpty) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, ''),
                  icon: Icon(Icons.delete_outline, color: AppColors.warn),
                  label: Text(l('grRemove'), style: TextStyle(color: AppColors.warn)),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Every item on one page, grouped by category (tap a category to jump).
/// Tap an item for its quantity, search in any language or in English
/// letters, or say it: "కందిపప్పు ఒక కేజీ, నూనె రెండు ప్యాకెట్లు".
class GroceryPickScreen extends StatefulWidget {
  const GroceryPickScreen(
      {super.key, required this.list, this.fromList = false, this.fromHome = false});
  final GroceryList list;

  /// Opened from the list screen ("add more"): just go back to it.
  final bool fromList;

  /// Opened from the groceries home: "Earlier lists" goes back to it
  /// instead of opening a second one.
  final bool fromHome;

  @override
  State<GroceryPickScreen> createState() => _GroceryPickScreenState();
}

class _GroceryPickScreenState extends State<GroceryPickScreen> {
  final _search = TextEditingController();
  final _catKeys = {for (final c in groceryCats) c.key: GlobalKey()};
  final _scroll = ScrollController();
  final _listKey = GlobalKey();
  final _chipScroll = ScrollController();
  String? _active;
  bool _jumping = false;
  String get _activeCat => _active ?? _cats.first.key;

  /// While scrolling, the chip of the group at the top lights up.
  void _onScroll() {
    if (_jumping) return;
    final top =
        (_listKey.currentContext?.findRenderObject() as RenderBox?)?.localToGlobal(Offset.zero).dy;
    if (top == null) return;
    String? current;
    for (final c in _cats) {
      final box = _catKeys[c.key]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null) continue;
      if (box.localToGlobal(Offset.zero).dy <= top + 24) current = c.key;
    }
    current ??= _cats.first.key;
    if (current != _active) {
      setState(() => _active = current);
      // Keep the lit chip in view.
      final i = _cats.indexWhere((c) => c.key == current);
      if (_chipScroll.hasClients) {
        _chipScroll.animateTo((i * 150.0).clamp(0, _chipScroll.position.maxScrollExtent),
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    }
  }

  List<GroceryCat> get _cats => widget.list.cats;
  bool _inList(GroceryItem i) => _cats.any((c) => c.key == i.cat);
  String _heard = '';

  GroceryList get g => widget.list;

  GroceryLine? _lineFor({String key = '', String name = ''}) {
    for (final l in g.lines) {
      if (key.isNotEmpty ? l.key == key : (l.key.isEmpty && l.name == name)) return l;
    }
    return null;
  }

  Future<void> _ask(String lang, {GroceryItem? item, String name = ''}) async {
    final line = _lineFor(key: item?.key ?? '', name: name);
    final q = await askGroceryQty(
        context, lang, item?.name(lang) ?? name, item?.unit ?? GUnit.pc, line?.qty ?? '');
    if (q == null) return;
    setState(() {
      if (q.isEmpty) {
        g.lines.remove(line);
      } else if (line != null) {
        line.qty = q;
      } else {
        g.lines.add(GroceryLine(key: item?.key ?? '', name: item == null ? name : '', qty: q));
      }
    });
  }

  /// Spoken items go straight on the list; one without a quantity asks.
  Future<void> _spoken(AppState s, String text) async {
    final found =
        parseGrocerySpeech(text, qtyFirst: s.lang == 'hi').where((f) => _inList(f.item)).toList();
    if (found.isEmpty) {
      setState(() => _search.text = text); // show it as a search instead
      return;
    }
    final names = <String>[];
    for (final f in found) {
      names.add(f.item.name(s.lang));
      if (f.qty.isEmpty) {
        await _ask(s.lang, item: f.item);
      } else {
        setState(() {
          final line = _lineFor(key: f.item.key);
          if (line != null) {
            line.qty = f.qty;
          } else {
            g.lines.add(GroceryLine(key: f.item.key, qty: f.qty));
          }
        });
      }
    }
    setState(() => _heard = names.join(', '));
    s.say('${names.join(', ')} ${tr(s.lang, 'saved')}');
  }

  bool _leaving = false;
  late final String _initialList;

  Future<void> _seeList(AppState s) async {
    _leaving = true;
    await s.saveGroceryList(g);
    if (!mounted) return;
    if (widget.fromList) return Navigator.pop(context);
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => GroceryListScreen(list: g)));
  }

  @override
  void initState() {
    super.initState();
    _initialList = jsonEncode(g.toMap());
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _chipScroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Widget _row(
      {required String emoji,
      required String name,
      String sub = '',
      required GroceryLine? line,
      required VoidCallback onTap}) {
    final has = line != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: has ? AppColors.primarySoft : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: has ? AppColors.primary : AppColors.border, width: has ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 34)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      if (sub.isNotEmpty)
                        Text(sub, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ),
                ),
                if (has) ...[
                  Text(line.qty,
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  IconButton(
                    tooltip: tr(context.read<AppState>().lang, 'grRemove'),
                    icon: Icon(Icons.close, color: AppColors.warn),
                    onPressed: () => setState(() => g.lines.remove(line)),
                  ),
                ] else
                  Icon(Icons.add_circle, color: AppColors.primary, size: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final query = _search.text.trim();
    final mine = rememberedItems(s.groceries)
        .where((n) => query.isEmpty || n.toLowerCase().contains(query.toLowerCase()))
        .toList();

    String memo({String key = '', String name = ''}) {
      final m = priceMemory(s.groceries, key: key, name: name, skipListId: g.id);
      if (m == null) return '';
      final was =
          m.before != null && m.before != m.price ? ' (${l('grWas')} ${rupees(m.before!)})' : '';
      return '${l('grLast')} ${rupees(m.price)} · ${m.qty}$was';
    }

    Widget item(GroceryItem i) => _row(
          emoji: i.emoji,
          name: i.name(s.lang),
          sub: [if (s.lang != 'en') i.names['en']!, memo(key: i.key)]
              .where((x) => x.isNotEmpty)
              .join(' · '),
          line: _lineFor(key: i.key),
          onTap: () => _ask(s.lang, item: i),
        );

    final List<Widget> rows;
    if (query.isNotEmpty) {
      final hits = groceryCatalogue.where((i) => _inList(i) && groceryMatches(i, query)).toList();
      // "maggi" is the "Maggi" already there: no "Add maggi" next to it.
      final q = query.trim().toLowerCase();
      final exact = mine.any((n) => n.trim().toLowerCase() == q) ||
          hits.any((i) => i.names.values.any((n) => n.toLowerCase() == q));
      rows = [
        if (hits.isEmpty && !exact)
          _row(
            emoji: '➕',
            name: l('grAddNew').replaceAll('{x}', query),
            line: null,
            onTap: () => _ask(s.lang, name: query),
          ),
        for (final i in hits) item(i),
        for (final n in mine)
          _row(emoji: '🛒', name: n, line: _lineFor(name: n), onTap: () => _ask(s.lang, name: n)),
        if (hits.isNotEmpty && !exact)
          _row(
            emoji: '➕',
            name: l('grAddNew').replaceAll('{x}', query),
            line: null,
            onTap: () => _ask(s.lang, name: query),
          ),
      ];
    } else {
      rows = [
        for (final c in _cats) ...[
          Padding(
            key: _catKeys[c.key],
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text('${c.emoji}  ${c.name(s.lang)}',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
          for (final i in groceryCatalogue.where((i) => i.cat == c.key)) item(i),
        ],
        if (mine.isNotEmpty) ...[
          SectionLabel(l('grMine')),
          for (final n in mine)
            _row(emoji: '🛒', name: n, line: _lineFor(name: n), onTap: () => _ask(s.lang, name: n)),
        ],
      ];
    }

    // Going back keeps what was picked (saved as this list), never loses it.
    return PopScope(
        onPopInvokedWithResult: (didPop, _) {
          if (didPop && !_leaving && jsonEncode(g.toMap()) != _initialList &&
              (g.id != null || g.lines.isNotEmpty)) s.saveGroceryList(g);
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(listTitle(s.lang, g)),
            actions: [
              if (s.groceries.any((x) => x.id != g.id) && !widget.fromList)
                TextButton.icon(
                  onPressed: () => widget.fromHome
                      ? Navigator.pop(context)
                      : Navigator.pushReplacement(
                          context, MaterialPageRoute(builder: (_) => const GroceryHomeScreen())),
                  icon: const Icon(Icons.history),
                  label: Text(l('grOld')),
                ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: TextField(
                  controller: _search,
                  style: const TextStyle(fontSize: 17),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: l('grSearch'),
                    suffixIcon: query.isEmpty
                        ? MicInField(onText: (t) => _spoken(s, t))
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _search.clear())),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_heard.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text('✓ $_heard',
                      style: TextStyle(
                          fontSize: 15, color: AppColors.success, fontWeight: FontWeight.w600)),
                ),
              if (query.isEmpty)
                SizedBox(
                  height: 52,
                  child: ListView(
                    controller: _chipScroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    children: [
                      for (final c in _cats)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            // The group you picked (or are scrolling through) lights up.
                            selected: _activeCat == c.key,
                            showCheckmark: false,
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(
                                fontSize: 16,
                                fontWeight: _activeCat == c.key ? FontWeight.w700 : FontWeight.w500,
                                color: _activeCat == c.key ? Colors.white : AppColors.ink),
                            label: Text('${c.emoji} ${c.name(s.lang)}'),
                            onSelected: (_) {
                              setState(() => _active = c.key);
                              final ctx = _catKeys[c.key]!.currentContext;
                              if (ctx != null) {
                                _jumping = true;
                                Scrollable.ensureVisible(ctx,
                                        duration: const Duration(milliseconds: 300))
                                    .whenComplete(() => _jumping = false);
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                key: _listKey,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
                ),
              ),
            ],
          ),
          bottomNavigationBar: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
              onPressed: g.lines.isEmpty ? null : () => _seeList(s),
              child: Text(l('grSeeList').replaceAll('{n}', '${g.lines.length}'),
                  style: const TextStyle(fontSize: 19)),
            ),
          ),
        ));
  }
}

/// One list: check it, send it on WhatsApp, and later add the bill amount.
class GroceryListScreen extends StatefulWidget {
  const GroceryListScreen({super.key, required this.list});
  final GroceryList list;

  @override
  State<GroceryListScreen> createState() => _GroceryListScreenState();
}

class _GroceryListScreenState extends State<GroceryListScreen> {
  GroceryList get g => widget.list;

  String _message(AppState s) =>
      groceryMessage(g, s.lang, listTitle(s.lang, g), shortDate(s.lang, DateTime.parse(g.date)));

  final _cardKey = GlobalKey();
  bool _capturing = false;

  /// Sends the list as a picture card (easy to read at the shop) with the
  /// text under it. With a saved shop number, "text to shop" goes straight
  /// to that chat.
  Future<void> _send(AppState s) async {
    final text = _message(s);
    // Hide the ✕ buttons for the picture, then put them back.
    setState(() => _capturing = true);
    await WidgetsBinding.instance.endOfFrame;
    try {
      await sendCard(_cardKey,
          caption: text,
          fileName: 'groceries_${g.date}',
          number: whatsappNumber(s.groceryShopPhone));
    } catch (_) {
      await SharePlus.instance.share(ShareParams(text: text));
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _sendTextToShop(AppState s) async {
    final number = whatsappNumber(s.groceryShopPhone);
    final enc = Uri.encodeComponent(_message(s));
    final uri =
        Uri.parse(number == null ? 'https://wa.me/?text=$enc' : 'https://wa.me/$number?text=$enc');
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) await SharePlus.instance.share(ShareParams(text: _message(s)));
  }

  Future<void> _shopNumber(AppState s) async {
    String l(String k) => tr(s.lang, k);
    final c = TextEditingController(text: s.groceryShopPhone);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l('grShop')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: c,
              keyboardType: TextInputType.phone,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(hintText: '98xxxxxxxx'),
            ),
            const SizedBox(height: 8),
            Text(l('grShopSub'), style: TextStyle(color: AppColors.muted)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l('save'))),
        ],
      ),
    );
    if (r != null) await s.setGroceryShopPhone(r);
  }

  Future<void> _delete(AppState s) async {
    String l(String k) => tr(s.lang, k);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l('grDeleteQ')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final binId = await s.deleteGroceryList(g);
    if (mounted) Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l('movedToBin')),
          duration: const Duration(seconds: 8), // time to notice and undo
        persist: false,
        action: SnackBarAction(
          label: l('undo'),
          onPressed: () {
            if (binId != null) s.restoreFromBin(binId);
          },
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(
        title: Text(l('grListOf').replaceAll('{d}', shortDate(s.lang, DateTime.parse(g.date)))),
        actions: [
          IconButton(
              tooltip: l('delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(s)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // Fixed-width card, scaled to fit small phones.
          FittedBox(
              child: RepaintBoundary(
            key: _cardKey,
            child: _ListCard(
              list: g,
              lang: s.lang,
              onRemove: _capturing
                  ? null
                  : (line) async {
                      setState(() => g.lines.remove(line));
                      await s.saveGroceryList(g);
                    },
              onTap: (line) async {
                final item = groceryItemByKey(line.key);
                final q = await askGroceryQty(
                    context, s.lang, line.label(s.lang), item?.unit ?? GUnit.pc, line.qty);
                if (q == null) return;
                setState(() => q.isEmpty ? g.lines.remove(line) : line.qty = q);
                await s.saveGroceryList(g);
              },
            ),
          )),
          const SizedBox(height: 8),
          Text(l('grTapToChange'),
              textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: AppColors.muted)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () async {
              await Navigator.push(context,
                  MaterialPageRoute(builder: (_) => GroceryPickScreen(list: g, fromList: true)));
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.add),
            label: Text(l('grMore')),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.whatsapp,
                foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(64)),
            onPressed: g.lines.isEmpty ? null : () => _send(s),
            icon: const Icon(Icons.send),
            label: Text(l('grSend'), style: const TextStyle(fontSize: 19)),
          ),
          if (s.groceryShopPhone.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: g.lines.isEmpty ? null : () => _sendTextToShop(s),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(l('grTextToShop')),
            ),
          ],
          const SizedBox(height: 10),
          if (s.voiceOut) ...[
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: () => Voice.toggle(
                  [for (final line in g.lines) '${line.label(s.lang)}, ${line.qty}'].join('. '),
                  s.lang),
              icon: ValueListenableBuilder<bool>(
                  valueListenable: Voice.speaking,
                  builder: (_, on, __) =>
                      Icon(on ? Icons.stop_circle_outlined : Icons.volume_up_outlined)),
              label: Text(l('grReadAloud')),
            ),
            const SizedBox(height: 10),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.storefront_outlined, color: AppColors.primary),
            title: Text(l('grShop')),
            subtitle: Text(s.groceryShopPhone.isEmpty ? l('grShopSub') : s.groceryShopPhone),
            trailing: Text(l('change'),
                style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
            onTap: () => _shopNumber(s),
          ),
          const Divider(height: 32),
          _BillSection(list: g),
        ],
      ),
    );
  }
}

/// "How much was the bill?": the total (enough on its own), optional prices
/// per item, and whether the shop was paid.
class _BillSection extends StatefulWidget {
  const _BillSection({required this.list});
  final GroceryList list;

  @override
  State<_BillSection> createState() => _BillSectionState();
}

class _BillSectionState extends State<_BillSection> {
  @override
  void didUpdateWidget(covariant _BillSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final line in _prices.keys.toList()) {
      if (!g.lines.contains(line)) _prices.remove(line)!.dispose();
    }
    for (final line in g.lines) {
      _prices.putIfAbsent(line, () => TextEditingController(
          text: line.price > 0 ? qtyText(line.price) : ''));
    }
  }

  late final TextEditingController _total;
  late final Map<GroceryLine, TextEditingController> _prices;
  bool _each = false;

  GroceryList get g => widget.list;
  bool _scanning = false;

  /// Takes (or picks) a photo of the bill and fills in the total it finds.
  /// The photo is read on the phone and not kept.
  Future<void> _scan(AppState s, ImageSource source) async {
    String l(String k) => tr(s.lang, k);
    final messenger = ScaffoldMessenger.of(context);
    final shot = await pickHouseholdPhoto(context, source);
    if (shot == null) return;
    setState(() => _scanning = true);
    final reader = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final text = await reader.processImage(InputImage.fromFilePath(shot.path));
      final total = scanTotal([
        for (final b in text.blocks)
          for (final line in b.lines) line.text
      ]);
      if (!mounted) return;
      if (total == null) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l('scanNone'))));
      } else {
        setState(() => _total.text = qtyText(total));
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l('scanFound').replaceAll('{x}', rupees(total)))));
        s.say(l('scanFound').replaceAll('{x}', rupees(total)));
      }
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l('scanNone'))));
    } finally {
      await reader.close();
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _total = TextEditingController(text: g.total > 0 ? qtyText(g.total) : '');
    _prices = {
      for (final line in g.lines)
        line: TextEditingController(text: line.price > 0 ? qtyText(line.price) : '')
    };
    _each = g.lines.any((x) => x.price > 0);
  }

  @override
  void dispose() {
    _total.dispose();
    for (final c in _prices.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    final invalid = [_total, ..._prices.values].any((c) =>
        c.text.trim().isNotEmpty && parseAmount(c.text) == null);
    if (invalid) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(s.lang, 'invalidNumber'))));
      return;
    }
    final hadBill = g.amount > 0;
    g.total = parseAmount(_total.text.trim()) ?? 0;
    for (final e in _prices.entries) {
      e.key.price = parseAmount(e.value.text.trim()) ?? 0;
    }
    // The first time a bill is written, it counts in this month.
    if (!hadBill && g.amount > 0) g.billDate = ymd(s.now());
    if (g.amount == 0) g.billDate = '';
    await s.saveGroceryList(g);
    if (!mounted) return;
    showSaved(context, s.lang);
    s.say('${tr(s.lang, 'groceries')} ${rupees(g.amount)} ${tr(s.lang, 'saved')}');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Photo of the shop's bill: the total is read on the phone.
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: _scanning ? null : () => _scan(s, ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l('scanBill')),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: l('scanFromGallery'),
              style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
              onPressed: _scanning ? null : () => _scan(s, ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AmountBox(question: l('grBillQ'), controller: _total, hint: l('grBillHint')),
        const SizedBox(height: 8),
        if (!_each)
          TextButton(
            onPressed: () => setState(() => _each = true),
            child: Text(l('grEachPrice')),
          )
        else
          for (final line in g.lines)
            if (_prices[line] != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                        child: Text('${line.label(s.lang)} · ${line.qty}',
                            style: const TextStyle(fontSize: 16))),
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: _prices[line],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontFamily: amountFont, fontSize: 18),
                        decoration: InputDecoration(
                          prefixText: '₹ ',
                          isDense: true,
                          hintText: () {
                            final m = priceMemory(s.groceries,
                                key: line.key, name: line.name, skipListId: g.id);
                            return m == null ? null : qtyText(m.price);
                          }(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l('grPaid'), style: const TextStyle(fontSize: 17)),
          subtitle: Text(l('grPaidSub')),
          value: g.paid,
          onChanged: (on) async {
            setState(() => g.paid = on);
            if (g.id != null) await context.read<AppState>().saveGroceryList(g);
          },
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: AppColors.onStrong,
              minimumSize: const Size.fromHeight(56)),
          onPressed: () => _save(s),
          child: Text(l('save'), style: const TextStyle(fontSize: 19)),
        ),
      ],
    );
  }
}

/// The list as a neat paper card: this is the picture sent on WhatsApp.
class _ListCard extends StatelessWidget {
  const _ListCard({required this.list, required this.lang, required this.onTap, this.onRemove});
  final GroceryList list;
  final String lang;
  final ValueChanged<GroceryLine> onTap;

  /// Null while the picture for WhatsApp is being made (no ✕ on it).
  final ValueChanged<GroceryLine>? onRemove;

  @override
  Widget build(BuildContext context) {
    TextStyle t(double size, {FontWeight w = FontWeight.w400, Color c = LightColors.ink}) =>
        BrandCard.text(lang, size, w: w, c: c);
    return BrandCard(
      lang: lang,
      emoji: list.isVeg ? '🥕' : '🛒',
      title: listTitle(lang, list),
      subtitle: '${shortDate(lang, DateTime.parse(list.date))} · '
          '${tr(lang, list.lines.length == 1 ? 'grItemsOne' : 'grItems').replaceAll('{n}', '${list.lines.length}')}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (list.lines.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(tr(lang, 'grNoItems'), style: t(14, c: LightColors.muted)),
              ),
            for (var n = 0; n < list.lines.length; n++)
              InkWell(
                onTap: () => onTap(list.lines[n]),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: LightColors.divider))),
                  child: Row(
                    children: [
                      SizedBox(
                          width: 26, child: Text('${n + 1}.', style: t(14, c: LightColors.muted))),
                      Text(list.lines[n].emoji, style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(list.lines[n].label(lang), style: t(16, w: FontWeight.w600))),
                      Text(list.lines[n].qty,
                          style: t(16, w: FontWeight.w700, c: LightColors.primary)),
                      if (onRemove != null)
                        IconButton(
                          tooltip: tr(lang, 'grRemove'),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.close, color: LightColors.warn),
                          onPressed: () => onRemove!(list.lines[n]),
                        )
                      else
                        const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
