import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'widgets.dart';
import '../translit.dart';
import '../upi.dart';
import 'rate_change_screen.dart';
import 'voice_add_helper_screen.dart';
import 'voice_screen.dart' show MicInField;
import '../numbers.dart';

class VendorFormScreen extends StatefulWidget {
  const VendorFormScreen({super.key, this.vendor, this.copyFrom, this.toPrice = false});

  /// Opened from "Set salary" / "Add rate": scroll to the amount and focus it.
  final bool toPrice;

  /// The helper being edited, or null to add a new one.
  final Vendor? vendor;

  /// Add a new helper pre-filled from this one (e.g. a second milkman):
  /// same type, today's price, quantity, unit and pay settings; a new name,
  /// no phone or UPI, starting today.
  final Vendor? copyFrom;

  @override
  State<VendorFormScreen> createState() => _VendorFormScreenState();
}

class _VendorFormScreenState extends State<VendorFormScreen> {
  final _form = GlobalKey<FormState>();
  late VendorKind _kind;

  /// The "Next field" button never takes focus itself.
  final _nextBtnFocus = FocusNode(canRequestFocus: false, skipTraversal: true);

  /// Which weekdays they come (Mon = index 0). All true = every day.
  late List<bool> _days;
  late int _billStartDay;
  late bool _paysDaily;

  /// Staff: a day's pay is salary ÷ 30 (else ÷ the days in the month).
  late bool _by30;

  /// The work: a setup-list key ('milk', 'maid'...), '' for "other" (then
  /// [_name] is what they call it), or null while nothing is picked.
  String? _work;
  bool _showKind = false;

  /// "Per visit" pay type: a daily delivery whose unit is one visit.
  bool get _isVisit => _kind == VendorKind.delivery && _unit.text.trim().toLowerCase() == 'visit';

  /// Editing: the work grid stays folded (one line) unless "Change" is
  /// tapped, so the fields people actually edit come first.
  bool _changeWork = false;

  /// "Since when do they come?" New helpers default to the 1st of this
  /// month, so earlier days of the month are counted straight away.
  late DateTime _start;

  /// The person's name as shown in each language (corrections kept).
  final _alt = {for (final l in supportedLangs) l: TextEditingController()};

  /// Dhobi: price per type of clothing.
  final _itemRate = {
    for (final t in dhobiItemTypes)
      if (t != 'other') t: TextEditingController()
  };
  late final TextEditingController _person,
      _name,
      _rate,
      _qty,
      _unit,
      _salary,
      _leaves,
      _phone,
      _upi;

  @override
  void initState() {
    super.initState();
    final v = widget.vendor ?? widget.copyFrom;
    final copying = widget.vendor == null && v != null;
    _kind = v?.kind ?? VendorKind.delivery;
    _days = [
      for (var d = 1; d <= 7; d++)
        v == null ? true : !v.isOffDay(DateTime(2024, 1, d)) // 1 Jan 2024 = Monday
    ];
    _billStartDay = v?.billStartDay ?? 1;
    _paysDaily = v?.paysDaily ?? false;
    _by30 = v?.dayBase == 30;
    final s = context.read<AppState>();
    final today = s.now();
    _start = widget.vendor != null
        ? DateTime.parse(widget.vendor!.startDate)
        // New (or copied) helper: from today, so nothing is owed for days
        // before they were added. "Change" picks an earlier day.
        : DateTime(today.year, today.month, today.day);
    String num(double? x) => x == null || x == 0 ? '' : qtyText(x);
    // Today's price (after any price changes), not the starting price.
    final price = v == null ? null : priceOn(v, s.now());
    _work = v?.presetKey;
    _name = TextEditingController(text: v == null || v.presetKey.isNotEmpty ? '' : v.name);
    _person = TextEditingController(text: copying ? '' : v?.person ?? '');
    if (v != null) {
      for (final e in _itemRate.entries) {
        final r = v.itemRates[e.key];
        if (r != null) e.value.text = qtyText(r);
      }
      for (final e in v.itemRates.entries) {
        if (!_itemRate.containsKey(e.key) && e.value > 0) {
          _itemRate[e.key] = TextEditingController(text: qtyText(e.value));
        }
      }
    }
    if (!copying && v != null) {
      for (final l in supportedLangs) {
        _alt[l]!.text = v.personIn(l);
      }
    }
    _rate =
        TextEditingController(text: num(v == null || v.kind == VendorKind.staff ? v?.rate : price));
    _qty = TextEditingController(text: v == null ? '1' : qtyText(v.defaultQty));
    _unit = TextEditingController(text: v?.unit ?? '');
    _salary = TextEditingController(
        text: num(v == null || v.kind != VendorKind.staff ? v?.salary : price));
    _leaves = TextEditingController(text: (v?.paidLeaves ?? 2).toString());
    _phone = TextEditingController(text: copying ? '' : v?.phone ?? '');
    _upi = TextEditingController(text: copying ? '' : v?.upiId ?? '');
  }

  @override
  void dispose() {
    _nextBtnFocus.dispose();
    for (final c in [..._alt.values, ..._itemRate.values]) {
      c.dispose();
    }
    for (final c in [_person, _name, _rate, _qty, _unit, _salary, _leaves, _phone, _upi]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final editing = widget.vendor != null;

    // Prices may be left empty when adding: "we'll add the rate later".
    // The helper's card then asks for it.
    String? numberValidator(String? v) {
      final t = (v ?? '').trim();
      if (t.isEmpty) return null;
      final n = parseNum(t);
      if (n == null || n < 0) return l('invalidNumber');
      if (n > maxAmount) return l('tooBig');
      return null;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l(editing
            ? 'editHelper'
            : widget.copyFrom != null
                ? 'copyHelper'
                : 'addHelper')),
        actions: [
          if (editing)
            IconButton(
              tooltip: l('delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(s),
            ),
        ],
      ),
      // The body (not bottomNavigationBar) holds Save, so the Scaffold lifts
      // it above the keyboard together with the field being typed in.
      body: Column(children: [
      Expanded(child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (s.voiceIn && widget.vendor == null && widget.copyFrom == null) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: AppColors.onStrong,
                    minimumSize: const Size.fromHeight(56)),
                onPressed: () => Navigator.pushReplacement(
                    context, MaterialPageRoute(builder: (_) => const VoiceAddHelperScreen())),
                icon: const Icon(Icons.mic),
                label: Text(l('vaTitle'), style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(height: 16),
            ],
            if (!_changeWork && _work != null)
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                decoration: AppDecor.card(radius: 18),
                child: Row(
                  children: [
                    Text(_work!.isEmpty ? '🧾' : workPicture(_work!, _kind),
                        style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                          _work!.isEmpty
                              ? (_name.text.trim().isEmpty ? l('workOther') : _name.text)
                              : tr(s.lang, _work!),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                    if (!editing)
                      TextButton(
                        onPressed: () => setState(() => _changeWork = true),
                        child: Text(l('changeWork')),
                      ),
                  ],
                ),
              )
            else ...[
              Text(l('workQ'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in [...presetKeys, '']) _workTile(s, k),
                ],
              ),
            ],
            if (_work == '') ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                style: const TextStyle(fontSize: 18),
                decoration: InputDecoration(
                  labelText: l('workName'),
                  suffixIcon: MicInField(onText: (t) => setState(() => _name.text = t)),
                ),
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v ?? '').trim().isEmpty ? l('required') : null,
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              controller: _person,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: l('personName'),
                hintText: l('personHint'),
                suffixIcon: MicInField(
                    onText: (t) => setState(() {
                          _person.text = t;
                          _refreshAlt(force: true);
                        })),
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() => _refreshAlt(force: true)),
            ),
            if (_person.text.trim().isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(l('nameOtherLangs'), style: const TextStyle(fontSize: 15)),
                subtitle: Text(
                    supportedLangs.map((x) => _alt[x]!.text).where((x) => x.isNotEmpty).join(' · '),
                    style: TextStyle(fontSize: 15, color: AppColors.muted)),
                children: [
                  for (final lang in supportedLangs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: _alt[lang],
                        style: const TextStyle(fontSize: 17),
                        decoration: InputDecoration(labelText: langNames[lang], isDense: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  Text(l('nameOtherLangsHint'),
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  const SizedBox(height: 8),
                ],
              ),
            const SizedBox(height: 16),
            // The work sets the pay type (maid = monthly salary). Only
            // "other" work, or a tap on "change", shows the choices.
            if (_work == '' || _showKind || _work == null) ...[
              Text(l('payType'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in VendorKind.values) ...[
                    if (k != VendorKind.dhobi &&
                        (k != VendorKind.delivery ||
                            _work == null ||
                            _work == '' ||
                            const {'milk', 'water', 'flowers'}.contains(_work) ||
                            (_kind == VendorKind.delivery && !_isVisit)))
                      ChoiceChip(
                        label: Text(l('kind_${k.name}')),
                        // Nothing chosen until the work (or a pay type) is picked.
                        selected: _work != null && _kind == k && !_isVisit,
                        onSelected: (_) => setState(() {
                          _kind = k;
                          _work ??= '';
                          if (_isVisit) _unit.text = '';
                        }),
                      ),
                    if (k == VendorKind.dhobi &&
                        (_work == null || _work == '' || _work == 'dhobi' || _kind == VendorKind.dhobi))
                      ChoiceChip(
                        label: Text(l('kind_${k.name}')),
                        selected: _kind == k && !_isVisit,
                        onSelected: (_) => setState(() {
                          _kind = k;
                          if (_isVisit) _unit.text = '';
                        }),
                      ),
                    // Per visit (gardener, car wash): a delivery of one visit.
                    if (k == VendorKind.delivery)
                      ChoiceChip(
                        label: Text(l('kind_visit')),
                        selected: _isVisit,
                        onSelected: (_) => setState(() {
                          _kind = VendorKind.delivery;
                          _unit.text = 'visit';
                          _qty.text = '1';
                        }),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                l(switch (_kind) {
                  VendorKind.staff => 'payTypeStaffHint',
                  VendorKind.delivery => _isVisit ? 'payTypeVisitHint' : 'payTypeDeliveryHint',
                  VendorKind.fixed => 'payTypeFixedHint',
                  VendorKind.dhobi => 'payTypeDhobiHint',
                }),
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ] else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _showKind = true),
                  icon: const Icon(Icons.tune, size: 18),
                  label: Text(
                      '${l('payType')}: ${l(_isVisit ? 'kind_visit' : 'kind_${_kind.name}')} · ${l('change')}'),
                ),
              ),
            if (_kind == VendorKind.staff || (_kind == VendorKind.delivery && !_isVisit)) ...[
              const SizedBox(height: 16),
              Text(l('whichDays'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Material(
                          color: _days[i] ? AppColors.primary : AppColors.card,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: AppColors.border),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => setState(() => _days[i] = !_days[i]),
                            child: SizedBox(
                              height: 52,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                      s.lang == 'en'
                                          ? weekdayNames[s.lang]![i].characters.take(3).toString()
                                          : weekdayNames[s.lang]![i],
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: _days[i] ? Colors.white : AppColors.ink)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                  _days.every((d) => d)
                      ? l('everyDay')
                      : l('onlyDays').replaceAll('{n}', '${_days.where((d) => d).length}'),
                  style: TextStyle(color: AppColors.muted)),
            ],
            const SizedBox(height: 16),
            // Since when do they come: days from here on are counted.
            Card(
              child: ListTile(
                leading: Icon(Icons.event_outlined, color: AppColors.primary),
                title: Text(l('sinceWhen')),
                subtitle: Text(
                    '${_start.day} ${monthNames[s.lang]![_start.month - 1]} ${_start.year}',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.ink)),
                trailing: Text(l('change'),
                    style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                onTap: () => _pickStart(s),
              ),
            ),
            const SizedBox(height: 16),
            if (!_priceEditable(s)) ...[
              _priceRow(s),
              const SizedBox(height: 12),
            ],
            if (_kind == VendorKind.delivery) ...[
              if (_priceEditable(s)) ...[
                // Rebuilt as they type: an unusually big number gets a check hint.
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _rate,
                  builder: (_, val, __) {
                    final n = parseNum(val.text.trim()) ?? 0;
                    return AmountBox(
                      // "Price per litre", not "rate for one": one what?
                      question: _isVisit
                          ? l('askVisitRate')
                          : _unit.text.trim().isEmpty
                              ? l('askRate')
                              : l('askRatePer').replaceAll('{u}', _unit.text.trim()),
                      controller: _rate,
                      autofocus: widget.toPrice,
                      hint: n > 1000
                          ? l('bigAmountWarn').replaceAll('{x}', rupees(n))
                          : l('amountLater'),
                      validator: numberValidator,
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (!_isVisit)
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _qty,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: l('usualQty')),
                        validator: (v) {
                          final n = parseNum((v ?? '').trim());
                          if (n == null || n <= 0) return l('invalidNumber');
                          if (n > maxAmount) return l('tooBig');
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _unit,
                        decoration: InputDecoration(labelText: l('unit')),
                      ),
                    ),
                  ],
                ),
              // Earlier quantities, with a way to take back a wrong change.
              if (widget.vendor != null)
                Builder(builder: (_) {
                  final cur = s.vendors.where((x) => x.id == widget.vendor!.id).firstOrNull;
                  if (cur == null || cur.kind != VendorKind.delivery || cur.qtyHistory().length < 2) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                      padding: const EdgeInsets.only(top: 12), child: QtyHistory(
                          vendor: cur,
                          onRemoved: (q) => setState(() => _qty.text = qtyText(q))));
                }),
            ],
            if (_kind == VendorKind.staff) ...[
              if (_priceEditable(s)) ...[
                // Rebuilt as they type: an unusually big number gets a check hint.
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _salary,
                  builder: (_, val, __) {
                    final n = parseNum(val.text.trim()) ?? 0;
                    return AmountBox(
                      question: l('askSalary'),
                      controller: _salary,
                      autofocus: widget.toPrice,
                      hint: n > 30000
                          ? l('bigAmountWarn').replaceAll('{x}', rupees(n))
                          : l('amountLater'),
                      validator: numberValidator,
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _leaves,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l('paidLeavesLabel'),
                  helperText: l('paidLeavesHint'),
                  helperMaxLines: 2,
                ),
                // Paid leaves a month: 0 to 31 (5000 is a slip, e.g. the
                // salary typed in the wrong box).
                validator: (v) {
                  final n = parseIntAny((v ?? '').trim());
                  return n == null || n < 0 || n > 31 ? l('leavesBad') : null;
                },
              ),
              const SizedBox(height: 12),
              // How a day off is cut: many households agree on salary ÷ 30.
              Text(l('dayPayQ'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                key: const Key('dayBase'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(l('dayPayMonth'))),
                  ButtonSegment(value: true, label: Text(l('dayPay30'))),
                ],
                selected: {_by30},
                onSelectionChanged: (x) => setState(() => _by30 = x.first),
              ),
              const SizedBox(height: 4),
              Text(l(_by30 ? 'dayPay30Hint' : 'dayPayMonthHint'),
                  style: TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 12),
            ],
            if (_kind == VendorKind.fixed && _priceEditable(s))
              AmountBox(
                question: l('askMonthly'),
                controller: _rate,
                hint: l('amountLater'),
                validator: numberValidator,
              ),
            if (_kind == VendorKind.dhobi && _priceEditable(s))
              AmountBox(
                question: l('askPiece'),
                controller: _rate,
                hint: l('amountLater'),
                validator: numberValidator,
              ),
            const SizedBox(height: 12),
            if (_kind == VendorKind.dhobi) ...[
              Text(l('itemPrices'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(l('itemPricesHint'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 8),
              for (final e in _itemRate.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Text(dhobiItemPic(e.key), style: const TextStyle(fontSize: 24)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(
                              dhobiItemTypes.contains(e.key) ? l('item_${e.key}') : e.key,
                              style: const TextStyle(fontSize: 16))),
                      if (!dhobiItemTypes.contains(e.key))
                        IconButton(
                          tooltip: l('delete'),
                          icon: Icon(Icons.close, size: 18, color: AppColors.muted),
                          onPressed: () => setState(() {
                            _itemRate.remove(e.key)?.dispose();
                          }),
                        ),
                      SizedBox(
                        width: 130,
                        child: TextFormField(
                          controller: e.value,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.end,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          decoration: InputDecoration(
                              prefixText: '₹ ', isDense: true, hintText: _rate.text),
                          // Empty = the usual per-piece price; anything else
                          // must be a price, not quietly dropped.
                          validator: (x) {
                            final t = (x ?? '').trim();
                            if (t.isEmpty) return null;
                            final n = parseNum(t);
                            if (n == null || n <= 0) return l('invalidNumber');
                            if (n > maxAmount) return l('tooBig');
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final res = await showDialog<({String name, String rate})>(
                      context: context,
                      builder: (_) => _DhobiItemDialog(lang: s.lang),
                    );
                    if (res != null && mounted) {
                      setState(() {
                        _itemRate[res.name]?.dispose();
                        _itemRate[res.name] = TextEditingController(text: res.rate);
                      });
                    }
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l('dhAddItemBtn')),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              child: ListTile(
                leading: Icon(Icons.calendar_month_outlined, color: AppColors.primary),
                title: Text(l('billStartDay')),
                subtitle: Text(billPeriodHint(s.lang, _billStartDay),
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
                trailing: Text(l('change'),
                    style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
                onTap: () async {
                  final d = await pickBillDay(context, s.lang, _billStartDay);
                  if (d != null) setState(() => _billStartDay = d);
                },
              ),
            ),
            if ((_kind == VendorKind.staff || _kind == VendorKind.fixed) &&
                _start.day != _billStartDay)
              Builder(builder: (_) {
                final end = DateTime(
                  _start.year,
                  _start.day >= _billStartDay ? _start.month + 1 : _start.month,
                  _billStartDay - 1,
                );
                final days = DateTime.utc(end.year, end.month, end.day)
                        .difference(DateTime.utc(_start.year, _start.month, _start.day))
                        .inDays +
                    1;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  child: Text(
                    l('firstPartial')
                        .replaceAll('{a}', shortDate(s.lang, _start))
                        .replaceAll('{b}', shortDate(s.lang, end))
                        .replaceAll('{n}', '$days')
                        .replaceAll('{d}', dayNth(s.lang, _billStartDay)),
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                );
              }),
            // Only for per-unit pay (milk, flowers, dhobi): a salary is never
            // "paid on delivery".
            if (_kind == VendorKind.delivery || _kind == VendorKind.dhobi)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l('paysDailyLabel')),
                subtitle: Text(l('paysDailySub')),
                value: _paysDaily,
                onChanged: (on) => setState(() => _paysDaily = on),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: l('phone')),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _upi,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: l('upiId'), hintText: 'name@okaxis'),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isEmpty || isValidUpiId(t)) return null;
                return l('invalidUpi');
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      )),
      // Save stays visible: at the bottom, or riding on top of the keyboard
      // with "Next field" beside it while typing.
      DecoratedBox(
        decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(top: BorderSide(color: AppColors.border))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(children: [
              if (MediaQuery.viewInsetsOf(context).bottom > 0) ...[
                Expanded(
                  // Counts as part of the text field, so tapping it doesn't
                  // first close the keyboard (which left nothing to move on from).
                  child: TextFieldTapRegion(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                      focusNode: _nextBtnFocus,
                      onPressed: () => FocusScope.of(context).nextFocus(),
                      child: Text(l('nextField'), style: const TextStyle(fontSize: 16)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: AppColors.onStrong,
                      minimumSize: const Size.fromHeight(56)),
                  onPressed: () => _save(s),
                  child: Text(l('save'), style: const TextStyle(fontSize: 19)),
                ),
              ),
            ]),
          ),
        ),
      ),
      ]),
    );
  }

  Future<void> _save(AppState s) async {
    if (_work == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(s.lang, 'workQ'))));
      return;
    }
    if (!_form.currentState!.validate()) return;
    // Two helpers for the same work need a person's name to tell them apart.
    final clash = s.vendors.any((x) =>
        x.id != widget.vendor?.id &&
        x.worksOn(s.now()) &&
        _work!.isNotEmpty &&
        x.presetKey == _work &&
        x.person.trim().toLowerCase() == _person.text.trim().toLowerCase());
    if (clash) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(tr(s.lang, 'needPersonName'))));
      return;
    }
    final old = widget.vendor == null ? null : s.vendors.where((v) => v.id == widget.vendor!.id).firstOrNull;
    if (old != null && old.billStartDay != _billStartDay) {
      final count = await s.paymentCount(old);
      if (count > 0) {
        if (!mounted) return;
        String l(String k) => tr(s.lang, k);
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l('startDayChangeTitle')),
            content: Text(l('startDayChangeBody')
                .replaceAll('{n}', '$count')
                .replaceAll('{old}', '${old.billStartDay}')
                .replaceAll('{new}', '$_billStartDay')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true), child: Text(l('changeAnyway'))),
            ],
          ),
        );
        if (ok != true) return;
      }
    }
    double d(TextEditingController c) => parseNum(c.text.trim()) ?? 0;
    if (widget.vendor != null && old == null) return;
    final base = old ?? Vendor(name: '', kind: _kind, startDate: ymd(_start));
    final newPrice = _kind == VendorKind.staff ? d(_salary) : d(_rate);
    // The price typed here is the STARTING price (new helper, first price,
    // or a new pay type). Later changes go through "change rate".
    final editable = _priceEditable(s);
    // A slipped key (₹60,002 for ₹6,000) is easy to miss: ask before saving.
    final limit = _kind == VendorKind.staff ? 30000 : (_kind == VendorKind.fixed ? 20000 : 1000);
    if (editable && newPrice > limit) {
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(tr(s.lang, 'bigAmountWarn').replaceAll('{x}', rupees(newPrice))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false), child: Text(tr(s.lang, 'cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: Text(tr(s.lang, 'save'))),
          ],
        ),
      );
      if (ok != true) return;
    }

    final work = _work!;
    final v = base.copyWith(
      name: work.isEmpty ? _name.text.trim() : tr(s.lang, work),
      presetKey: work,
      person: _person.text.trim(),
      personAlt: _altToSave,
      itemRates: _kind == VendorKind.dhobi
          ? {
              for (final e in _itemRate.entries)
                if ((parseNum(e.value.text) ?? 0) > 0) e.key: parseNum(e.value.text)!
            }
          : const {},
      kind: _kind,
      startDate: ymd(_start),
      rate: _kind == VendorKind.staff ? 0 : (editable ? newPrice : old!.rate),
      defaultQty: _kind == VendorKind.delivery ? d(_qty) : 1,
      unit: _kind == VendorKind.dhobi ? 'pc' : _unit.text.trim(),
      salary: _kind == VendorKind.staff ? (editable ? newPrice : old!.salary) : 0,
      paidLeaves: _kind == VendorKind.staff ? parseIntAny(_leaves.text.trim()) ?? 0 : 0,
      dayBase: _kind == VendorKind.staff && _by30 ? 30 : 0,
      // The day chips replace the old single weekly off.
      weeklyOff: 0,
      workDays:
          (_kind == VendorKind.staff || _kind == VendorKind.delivery) && !_days.every((d) => d)
              ? [
                  for (var i = 0; i < 7; i++)
                    if (_days[i]) 1 << i
                ].fold<int>(0, (a, b) => a | b)
              : 0,
      phone: _phone.text.trim(),
      upiId: _upi.text.trim(),
      billStartDay: _billStartDay,
      paysDaily: (_kind == VendorKind.delivery || _kind == VendorKind.dhobi) && _paysDaily,
    );
    // A new usual quantity for a helper already coming: ask from which day,
    // like a price change, so earlier days keep the quantity they had.
    DateTime? qtyFrom;
    if (old != null &&
        old.kind == VendorKind.delivery &&
        v.kind == VendorKind.delivery &&
        old.defaultQty != v.defaultQty &&
        s.qtyChangeFirstDay(old).isBefore(DateTime(s.now().year, s.now().month, s.now().day))) {
      if (!mounted) return;
      qtyFrom = await askQtyFrom(context, s, old, v.defaultQty);
      if (qtyFrom == null) return;
    }
    if (old == null) {
      await s.addVendor(v);
    } else if (qtyFrom != null) {
      await s.updateVendor(v.copyWith(defaultQty: old.defaultQty));
      final now = s.vendors.where((x) => x.id == old.id).firstOrNull;
      if (now != null) await s.setUsualQty(now, v.defaultQty, qtyFrom);
    } else {
      await s.updateVendor(v);
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(
        content: Text(tr(s.lang, old == null ? 'helperAdded' : 'helperSaved')
            .replaceAll('{name}', v.displayName(s.lang)))));
  }

  static const _workKind = {
    'milk': (VendorKind.delivery, 'L'),
    'maid': (VendorKind.staff, ''),
    'cook': (VendorKind.staff, ''),
    'water': (VendorKind.delivery, 'can'),
    'newspaper': (VendorKind.fixed, ''),
    'dhobi': (VendorKind.dhobi, 'pc'),
    'driver': (VendorKind.staff, ''),
    'flowers': (VendorKind.delivery, ''),
    'gardener': (VendorKind.delivery, 'visit'),
    'carwash': (VendorKind.delivery, 'visit'),
  };

  /// Compact chip for one kind of work.
  Widget _workTile(AppState s, String key) {
    final on = _work == key;
    return ChoiceChip(
      avatar: Text(key.isEmpty ? '➕' : workPicture(key, _kind),
          style: const TextStyle(fontSize: 18)),
      label: Text(tr(s.lang, key.isEmpty ? 'workOther' : key),
          style: TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
      selected: on,
      onSelected: (_) => setState(() {
        _work = key;
        _changeWork = false;
        // A new helper takes the usual pay type for that work.
        final d = _workKind[key];
        if (d != null) {
          _kind = d.$1;
          _unit.text = d.$2;
        }
      }),
    );
  }

  /// Fills the other-language spellings from the typed name.
  void _refreshAlt({bool force = false}) {
    final p = _person.text.trim();
    for (final l in supportedLangs) {
      if (force || _alt[l]!.text.isEmpty) _alt[l]!.text = p.isEmpty ? '' : transliterate(p, l);
    }
  }

  /// Only spellings that differ from the automatic one are stored.
  Map<String, String> get _altToSave {
    final p = _person.text.trim();
    return {
      for (final l in supportedLangs)
        if (p.isNotEmpty &&
            _alt[l]!.text.trim().isNotEmpty &&
            _alt[l]!.text.trim() != transliterate(p, l))
          l: _alt[l]!.text.trim()
    };
  }

  /// The price can be typed only when it is the STARTING price: a new
  /// helper, one that never had a price, or a new pay type. Otherwise it is
  /// changed with the step-by-step "change rate" screen.
  bool _priceEditable(AppState s) {
    final old = widget.vendor == null ? null : s.vendors.where((v) => v.id == widget.vendor!.id).firstOrNull;
    if (old == null || old.kind != _kind) return true;
    return priceOn(old, s.now()) == 0 && old.rateChanges.isEmpty;
  }

  /// "Current rate ₹40 · Change" for helpers that already have a price.
  Widget _priceRow(AppState s) {
    String l(String k) => tr(s.lang, k);
    final v = s.vendors.where((v) => v.id == widget.vendor!.id).firstOrNull ?? widget.vendor!;
    final price = priceOn(v, s.now());
    final what = v.kind == VendorKind.staff
        ? l('salary')
        : v.kind == VendorKind.fixed
            ? l('monthlyAmount')
            : v.kind == VendorKind.dhobi
                ? l('ratePerPiece')
                : l('ratePerUnit');
    return Card(
      child: ListTile(
        leading: Icon(Icons.currency_rupee, color: AppColors.primary),
        title: Text(what),
        subtitle: Text(rupees(price),
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink)),
        trailing: Text(l('change'),
            style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => RateChangeScreen(vendorId: v.id!))),
      ),
    );
  }

  Future<void> _pickStart(AppState s) async {
    final today = s.now();
    final picked = await safeDatePicker(
      context: context,
      helpText: tr(s.lang, 'sinceWhen'),
      initialDate: _start.isAfter(today) ? today : _start,
      firstDate: DateTime(today.year - 2, 1, 1),
      lastDate: today,
      locale: Locale(s.lang),
    );
    if (picked != null) setState(() => _start = picked);
  }

  Future<void> _delete(AppState s) async {
    String l(String k) => tr(s.lang, k);
    final owed = s.outstandingFor(widget.vendor!);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(owed > 0.5
            ? '${l('deleteConfirm')}\n\n${l('deleteOwed').replaceAll('{x}', rupees(owed))}'
            : l('deleteConfirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warn),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l('delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final undo = await s.deleteVendorUndoable(widget.vendor!);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(tr(s.lang, 'helperDeleted')),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(label: tr(s.lang, 'undo'), onPressed: undo),
      ));
    if (!mounted) return;
    // Close the form and the detail screen behind it.
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

class _DhobiItemDialog extends StatefulWidget {
  const _DhobiItemDialog({required this.lang});
  final String lang;

  @override
  State<_DhobiItemDialog> createState() => _DhobiItemDialogState();
}

class _DhobiItemDialogState extends State<_DhobiItemDialog> {
  final _item = TextEditingController();
  final _rate = TextEditingController();
  String _service = 'dhIron';
  String? _error, _rateError;

  @override
  void dispose() {
    _item.dispose();
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String l(String k) => tr(widget.lang, k);
    return AlertDialog(
      title: Text(l('dhAddItemTitle')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in ['dhDress', 'dhSaree', 'dhKurta', 'dhBlazer', 'dhBlanket', 'dhJeans'])
                  ActionChip(
                    label: Text(l(p)),
                    onPressed: () => setState(() {
                      _item.text = l(p);
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('dhItemName'),
              controller: _item,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(labelText: l('dhItemName'), errorText: _error),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final svc in ['dhIron', 'dhWashIron', 'dhDryClean'])
                  ChoiceChip(
                    label: Text(l(svc)),
                    selected: _service == svc,
                    onSelected: (_) => setState(() => _service = svc),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('dhItemRate'),
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) {
                if (_rateError != null) setState(() => _rateError = null);
              },
              decoration: InputDecoration(
                  labelText: l('dhPricePiece'), prefixText: '₹ ', errorText: _rateError),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l('cancel'))),
        FilledButton(
          onPressed: () {
            final name = _item.text.trim();
            // Empty price = the usual per-piece price; anything else must be one.
            final t = _rate.text.trim();
            final n = parseNum(t);
            final rateError = t.isEmpty
                ? null
                : n == null || n <= 0
                    ? l('invalidNumber')
                    : n > maxAmount
                        ? l('tooBig')
                        : null;
            if (name.isEmpty || rateError != null) {
              setState(() {
                _error = name.isEmpty ? l('dhEnterName') : null;
                _rateError = rateError;
              });
              return;
            }
            Navigator.pop(context, (name: '$name · ${l(_service)}', rate: t));
          },
          child: Text(l('add')),
        ),
      ],
    );
  }
}

/// "Quantity history": newest first. A change in the bill running now can
/// be removed if it was a mistake (the quantity before it applies again).
class QtyHistory extends StatelessWidget {
  const QtyHistory({super.key, required this.vendor, this.onRemoved});
  final Vendor vendor;

  /// After a change is removed, with the usual quantity now.
  final void Function(double qty)? onRemoved;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final v = vendor;
    final unit = v.unitText(s.lang);
    final rows = v.qtyHistory().reversed.toList();
    return Card(
      key: const Key('qtyHistory'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('qtyHistory'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                          l('fromDate').replaceAll('{d}', shortDate(s.lang, DateTime.parse(r.from))),
                          style: const TextStyle(fontSize: 16)),
                    ),
                    Text('${qtyLabel(r.qty)} $unit'.trim(),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    if (s.canRemoveQtyChange(v, r.from))
                      IconButton(
                        tooltip: l('delete'),
                        icon: Icon(Icons.delete_outline, color: AppColors.warn),
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              content: Text(l('qtyDeleteQ')
                                  .replaceAll('{d}', shortDate(s.lang, DateTime.parse(r.from)))),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: Text(l('cancel'))),
                                FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: Text(l('delete'))),
                              ],
                            ),
                          );
                          if (ok != true) return;
                          await s.removeQtyChange(v, r.from);
                          final now = s.vendors.where((x) => x.id == v.id).firstOrNull;
                          if (now != null) onRemoved?.call(now.defaultQty);
                        },
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

  /// "From which date?" for a new usual quantity: today, or a day of the
  /// bill running now. Null if closed.
Future<DateTime?> askQtyFrom(BuildContext context, AppState s, Vendor old, double qty) {
    String l(String k) => tr(s.lang, k);
    final t = s.now();
    final today = DateTime(t.year, t.month, t.day);
    final first = s.qtyChangeFirstDay(old);
    final unit = old.unitText(s.lang);
    return showDialog<DateTime>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l('qtyFromQ')),
        content: Text(l('qtyFromBody')
            .replaceAll('{old}', '${qtyLabel(old.defaultQty)} $unit')
            .replaceAll('{new}', '${qtyLabel(qty)} $unit')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l('cancel'))),
          TextButton(
            onPressed: () async {
              final d = await safeDatePicker(
                  context: ctx, initialDate: today, firstDate: first, lastDate: today);
              if (d != null && ctx.mounted) Navigator.pop(ctx, d);
            },
            child: Text(l('pickDate')),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx, today), child: Text(l('fromToday'))),
        ],
      ),
    );
  }

