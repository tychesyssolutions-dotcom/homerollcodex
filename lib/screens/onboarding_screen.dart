import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../numbers.dart';
import '../strings.dart';
import '../theme.dart';
import 'settings_screen.dart' show RestoreScreen;
import 'splash_screen.dart' show HomerollIcon;
import 'widgets.dart';

class _Preset {
  final String key;
  final VendorKind kind;
  final String unit;
  const _Preset(this.key, this.kind, [this.unit = '']);
}

const _presets = [
  _Preset('milk', VendorKind.delivery, 'L'),
  _Preset('maid', VendorKind.staff),
  _Preset('cook', VendorKind.staff),
  _Preset('water', VendorKind.delivery, 'can'),
  _Preset('newspaper', VendorKind.fixed),
  _Preset('dhobi', VendorKind.dhobi, 'pc'),
  _Preset('driver', VendorKind.staff),
  _Preset('flowers', VendorKind.delivery),
  _Preset('gardener', VendorKind.delivery, 'visit'),
  _Preset('carwash', VendorKind.delivery, 'visit'),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;

  /// Simple (true) or Full (false); default Full so users are not blocked.
  bool? _style0 = false;

  /// Bottom bar on steps 2 and 3: "← Back" and a big "Next".
  Widget _nav(AppState s, {required int back, VoidCallback? next, String? nextLabel}) {
    String l(String k) => tr(s.lang, k);
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () => setState(() => _step = back),
            icon: const Icon(Icons.arrow_back),
            label: Text(l('back')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: next,
            child: Text(nextLabel ?? '${l('next')} →', style: const TextStyle(fontSize: 18)),
          ),
        ),
      ],
    );
  }

  // Nothing ticked: "tap all that apply" means tapping adds, never removes.
  final Set<String> _picked = {};

  /// What each picked helper is paid (step 3); empty = add later.
  final Map<String, TextEditingController> _rates = {};

  @override
  void dispose() {
    for (final c in _rates.values) {
      c.dispose();
    }
    super.dispose();
  }
  bool _saving = false;

  /// Count helpers from the 1st of this month (true) or from today (false).
  /// Default today: a new user should not owe money for days they never saw.
  bool _fromFirst = false;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          // 0 language → 1 who comes (default Full mode; can switch anytime).
          child: _step == 0
              ? _language(s)
              : _step == 1
                  ? _pick(s)
                  : _ratesStep(s),
        ),
      ),
    );
  }

  Widget _language(AppState s) {
    String l(String k) => tr(s.lang, k);
    // Scrolls when large text on a small phone doesn't fit; otherwise the
    // buttons stay at the bottom as before.
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: IntrinsicHeight(child: _languageColumn(s, l)),
        ),
      ),
    );
  }

  Widget _languageColumn(AppState s, String Function(String) l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(alignment: Alignment.centerLeft, child: HomerollIcon(size: 64)),
        const SizedBox(height: 24),
        Text(l('welcomeTitle'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Text(l('welcomeSub'), style: TextStyle(fontSize: 16, color: AppColors.muted)),
        const SizedBox(height: 28),
        Text(l('chooseLanguage').toUpperCase(),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
        const SizedBox(height: 10),
        for (final code in supportedLangs) ...[
          _LangTile(
            label: langNames[code]!,
            selected: s.lang == code,
            onTap: () => s.setLang(code),
          ),
          const SizedBox(height: 10),
        ],
        const Spacer(),
        // A new phone or a reinstall: bring everything back instead of
        // setting up again.
        TextButton.icon(
          onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const RestoreScreen())),
          icon: const Icon(Icons.restore),
          label: Text(l('haveBackup')),
        ),
        Text(l('noLogin'),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: AppColors.muted)),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () => setState(() => _step = 1),
          child: Text(l('continue')),
        ),
      ],
    );
  }

  /// Simple (elder-friendly) or Full. Two big cards; can change later.
  Widget _style(AppState s) {
    String l(String k) => tr(s.lang, k);
    Widget card(bool simple, IconData icon) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: BigChoice(
            borderWidth: _style0 == simple ? 3 : 2,
            border: _style0 == simple ? AppColors.primary : AppColors.line,
            background: _style0 == simple ? AppColors.primarySoft : AppColors.card,
            // Tap = choose (no jumping ahead); "Next" moves on.
            onTap: () => setState(() => _style0 = simple),
            child: Row(
              children: [
                Icon(icon, size: 40, color: AppColors.primary),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l(simple ? 'simpleTitle' : 'fullTitle'),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                      Text(l(simple ? 'simpleSub' : 'fullSub'),
                          style: TextStyle(fontSize: 15, color: AppColors.muted)),
                    ],
                  ),
                ),
                if (_style0 == simple) Icon(Icons.check_circle, color: AppColors.primary, size: 30),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l('stepOf').replaceAll('{n}', '2'),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary)),
        const SizedBox(height: 6),
        Text(l('chooseStyle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(l('chooseStyleSub'), style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 24),
        card(true, Icons.elderly),
        card(false, Icons.dashboard_outlined),
        const Spacer(),
        _nav(s,
            back: 0,
            next: _style0 == null
                ? null
                : () async {
                    await s.setSimpleMode(_style0!);
                    if (mounted) setState(() => _step = 2);
                  }),
      ],
    );
  }

  Widget _pick(AppState s) {
    String l(String k) => tr(s.lang, k);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l('stepOfN').replaceAll('{n}', '2').replaceAll('{m}', _picked.isEmpty ? '2' : '3'),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary)),
        const SizedBox(height: 6),
        Text(l('whoComes'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(l('tapAll'), style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 18),
        Expanded(
          // Fixed height (not a ratio), so tiles stay finger-sized on tablets.
          child: GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent:
                  80 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0), // taller with large text
            ),
            children: [
              for (final p in _presets)
                _PickTile(
                  label: '${workPicture(p.key, p.kind)}  ${l(p.key)}',
                  selected: _picked.contains(p.key),
                  onTap: () => setState(() {
                    _picked.contains(p.key) ? _picked.remove(p.key) : _picked.add(p.key);
                  }),
                ),
            ],
          ),
        ),
        if (s.now().day > 1) ...[
          const SizedBox(height: 12),
          Text(l('countFrom'),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(
              label: Text(l('countFromToday')),
              selected: !_fromFirst,
              onSelected: (_) => setState(() => _fromFirst = false),
            ),
            ChoiceChip(
              label: Text(l('countFromFirst')
                  .replaceAll('{d}', shortDate(s.lang, DateTime(s.now().year, s.now().month, 1)))),
              selected: _fromFirst,
              onSelected: (_) => setState(() => _fromFirst = true),
            ),
          ]),
          const SizedBox(height: 12),
        ],
        // Something picked: ask what they are paid next, so Today is ready
        // to use at once (not a list of "set price" jobs).
        _picked.isEmpty
            ? _nav(s, back: 0, nextLabel: l('startTracking'), next: _saving ? null : () => _finish(s))
            : _nav(s, back: 0, next: () => setState(() => _step = 2)),
      ],
    );
  }

  Widget _ratesStep(AppState s) {
    String l(String k) => tr(s.lang, k);
    final picked = [for (final p in _presets) if (_picked.contains(p.key)) p];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l('stepOfN').replaceAll('{n}', '3').replaceAll('{m}', '3'),
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary)),
        const SizedBox(height: 6),
        Text(l('whatPay'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(l('whatPaySub'), style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 14),
        Expanded(
          child: ListView(
            children: [
              for (final p in picked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _rates.putIfAbsent(p.key, () => TextEditingController()),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      labelText: '${workPicture(p.key, p.kind)}  ${l(p.key)}',
                      helperText: l(switch (p.kind) {
                        VendorKind.staff => 'payMonthly',
                        VendorKind.fixed => 'payMonthlyFixed',
                        VendorKind.dhobi => 'payPerPiece',
                        VendorKind.delivery => p.unit == 'visit'
                            ? 'payPerVisit'
                            : p.unit.isEmpty
                                ? 'payPerDay'
                                : 'payPerUnit_${p.unit}',
                      }),
                      prefixText: '₹ ',
                    ),
                  ),
                ),
            ],
          ),
        ),
        _nav(s, back: 1, nextLabel: l('startTracking'), next: _saving ? null : () => _finish(s)),
      ],
    );
  }

  Future<void> _finish(AppState s) async {
    setState(() => _saving = true);
    // The user chose: from the 1st (earlier days there to check and change)
    // or from today (nothing owed for days before the app was installed).
    final now = s.now();
    final today = ymd(_fromFirst ? DateTime(now.year, now.month, 1) : DateTime(now.year, now.month, now.day));
    double rate(String k) => parseNum(_rates[k]?.text.trim() ?? '') ?? 0;
    final vendors = [
      for (final p in _presets)
        if (_picked.contains(p.key))
          Vendor(
            name: tr(s.lang, p.key),
            presetKey: p.key, // the name follows the app language
            kind: p.kind,
            unit: p.unit,
            rate: p.kind == VendorKind.staff ? 0 : rate(p.key),
            salary: p.kind == VendorKind.staff ? rate(p.key) : 0,
            defaultQty: 1,
            startDate: today,
            // Most maids and cooks get a few days off without a pay cut.
            paidLeaves: p.kind == VendorKind.staff ? 2 : 0,
          ),
    ];
    await s.finishOnboarding(vendors);
  }
}

class _LangTile extends StatelessWidget {
  const _LangTile({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primarySoft : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: selected ? AppColors.primary : AppColors.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.centerLeft,
          child: Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _PickTile extends StatelessWidget {
  const _PickTile({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primarySoft : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: selected ? AppColors.primary : AppColors.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check, size: 18, color: AppColors.primary),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
