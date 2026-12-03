import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'today_screen.dart' show KindIcon;
import 'voice_screen.dart' show MicInField;
import 'widgets.dart';
import '../numbers.dart';

/// "Add rate" for a helper that isn't set up yet: everything on ONE screen.
/// The person's name, the rate or salary, since when, and (milk/water) how
/// much usually. One Save.
class QuickSetupScreen extends StatefulWidget {
  const QuickSetupScreen({super.key, required this.vendorId});
  final int vendorId;

  @override
  State<QuickSetupScreen> createState() => _QuickSetupScreenState();
}

class _QuickSetupScreenState extends State<QuickSetupScreen> {
  final _person = TextEditingController();
  final _price = TextEditingController();
  late DateTime _start;
  late double _qty;

  Vendor? get _v => context.read<AppState>().vendors.where((x) => x.id == widget.vendorId).firstOrNull;

  @override
  void initState() {
    super.initState();
    final v = _v;
    if (v == null) { _start = DateTime.now(); _qty = 1; return; }
    _person.text = v.person;
    _start = DateTime.parse(v.startDate);
    _qty = v.defaultQty <= 0 ? 1 : v.defaultQty;
  }

  @override
  void dispose() {
    _person.dispose();
    _price.dispose();
    super.dispose();
  }

  double get _value => parseAmount(_price.text.trim()) ?? 0;

  Future<void> _save(AppState s) async {
    final current = _v;
    if (current == null) return;
    final v = current.copyWith(
      person: _person.text.trim(),
      startDate: ymd(_start),
      defaultQty: current.kind == VendorKind.delivery ? _qty : current.defaultQty,
    );
    await s.updateVendor(v);
    final fresh = s.vendors.firstWhere((x) => x.id == v.id);
    await s.setPrice(fresh, _value, _start); // first price: covers every day
    await s.ensureMonth(_start);
    if (!mounted) return;
    s.say('${v.whoIn(s.lang)} · ${rupees(_value)} · ${tr(s.lang, 'saved')}');
    showSaved(context, s.lang);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = s.vendors.where((x) => x.id == widget.vendorId).firstOrNull;
    if (v == null) return Scaffold(appBar: AppBar(), body: Center(child: Text(l('noData'))));
    final question = switch (v.kind) {
      VendorKind.staff => 'askSalary',
      VendorKind.fixed => 'askMonthly',
      VendorKind.dhobi => 'askPiece',
      VendorKind.delivery => 'askRate',
    };
    Widget label(String k) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(l(k), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l('setUpTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Row(
            children: [
              KindIcon(v.kind, size: 56, preset: v.presetKey, color: helperColor(v.id)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(v.displayName(s.lang),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          label('personName'),
          TextField(
            controller: _person,
            style: const TextStyle(fontSize: 20),
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: l('personHint'),
              suffixIcon: MicInField(onText: (t) => setState(() => _person.text = t)),
            ),
          ),
          label(question),
          TextField(
            controller: _price,
            autofocus: true,
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style:
                const TextStyle(fontFamily: amountFont, fontSize: 34, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              errorText: amountError(s.lang, _price.text),
              prefixText: '₹ ',
              hintText: '0',
              filled: true,
              fillColor: AppColors.card,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: AppColors.primary, width: 2),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: AppColors.primary, width: 3),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (v.kind == VendorKind.delivery) ...[
            label('usualQty'),
            Row(
              children: [
                IconButton.outlined(
                  iconSize: 28,
                  style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                  tooltip: l('less'),
                  onPressed: _qty <= 0.5 ? null : () => setState(() => _qty -= _qty <= 1 ? 0.5 : 1),
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Text('${qtyText(_qty)} ${v.unitText(s.lang)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                ),
                IconButton.outlined(
                  iconSize: 28,
                  style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                  tooltip: l('more'),
                  onPressed: () => setState(() => _qty += _qty < 1 ? 0.5 : 1),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ],
          label('sinceWhen'),
          Card(
            child: ListTile(
              leading: Icon(Icons.calendar_month, color: AppColors.primary),
              title: Text(shortDate(s.lang, _start),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              trailing: Text(l('change'),
                  style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
              onTap: () async {
                final t = s.now();
                final picked = await safeDatePicker(
                  context: context,
                  initialDate: _start,
                  firstDate: DateTime(t.year - 2),
                  lastDate: DateTime(t.year, t.month, t.day),
                  locale: Locale(s.lang),
                );
                if (picked != null) setState(() => _start = picked);
              },
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(64)),
            onPressed: _value <= 0 ? null : () => _save(s),
            child: Text(l('save'), style: const TextStyle(fontSize: 20)),
          ),
        ],
      ),
    );
  }
}
