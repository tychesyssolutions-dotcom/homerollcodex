import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../voice.dart';
import '../voice_parse.dart';
import 'voice_screen.dart' show MicButton, ensureMicConsent;
import 'widgets.dart';
import '../numbers.dart';

/// Add a helper by voice, one question at a time:
///   1. name   2. what kind   3. rate / salary (or "later")   4. confirm.
/// Every answer can also be typed or tapped; nothing is saved until "సరే".
class VoiceAddHelperScreen extends StatefulWidget {
  const VoiceAddHelperScreen({super.key});

  @override
  State<VoiceAddHelperScreen> createState() => _VoiceAddHelperScreenState();
}

class _VoiceAddHelperScreenState extends State<VoiceAddHelperScreen> {
  int _step = 1; // 1 name, 2 kind, 3 price, 4 confirm
  final _name = TextEditingController();
  final _price = TextEditingController();
  VendorKind? _kind;
  bool _listening = false;
  bool _saving = false;
  String _hint = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  @override
  void dispose() {
    Voice.stopListening();
    Voice.stopSpeaking();
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  String _question(String lang) => tr(
      lang,
      switch (_step) {
        1 => 'vaName',
        2 => 'vaKind',
        3 => _kind == VendorKind.staff ? 'vaSalary' : 'vaRate',
        _ => 'okQ',
      });

  /// The app asks the question aloud (if read-aloud is on).
  Future<void> _ask() async {
    final s = context.read<AppState>();
    await s.say(_question(s.lang));
  }

  void _go(int step) {
    setState(() {
      _step = step;
      _hint = '';
    });
    _ask();
  }

  Future<void> _listen(AppState s) async {
    if (_listening) {
      await Voice.stopListening();
      return;
    }
    if (!await ensureMicConsent(context, s)) return;
    if (!mounted) return;
    setState(() {
      _listening = true;
      _hint = '';
    });
    final r = await Voice.listen(s.lang, onPartial: (p) {
      if (mounted && _step == 1) setState(() => _name.text = p);
    });
    if (!mounted) return;
    setState(() => _listening = false);
    String l(String k) => tr(s.lang, k);
    if (r.error != ListenError.none) {
      setState(
          () => _hint = l(r.error == ListenError.unavailable ? 'micUnavailable' : 'micNothing'));
      return;
    }
    switch (_step) {
      case 1:
        setState(() => _name.text = r.text);
      case 2:
        final k = parseKind(r.text);
        if (k == null) {
          setState(() => _hint = l('voiceNotUnderstood'));
        } else {
          setState(() => _kind = k);
          _go(3);
        }
      case 3:
        final n = parseNumber(r.text);
        if (n == null) {
          setState(() => _hint = l('voiceNotUnderstood'));
        } else {
          setState(() => _price.text = qtyText(n));
        }
    }
  }

  Future<void> _save(AppState s) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final now = s.now();
      final price = parseAmount(_price.text.trim()) ?? 0;
      final kind = _kind!;
      // "పాలు" said as the name is the work, not a person.
      final preset = presetKeyForName(_name.text.trim());
      await s.addVendor(Vendor(
        name: _name.text.trim(),
        presetKey: preset,
        kind: kind,
        rate: kind == VendorKind.staff ? 0 : price,
        salary: kind == VendorKind.staff ? price : 0,
        defaultQty: 1,
        unit: kind == VendorKind.dhobi
            ? 'pc'
            : (preset == 'milk'
                ? 'L'
                : preset == 'water'
                    ? 'can'
                    : ''),
        startDate: ymd(DateTime(now.year, now.month, 1)),
      ));
      String l(String k) => tr(s.lang, k);
      await s.say(l('vaSaved').replaceAll('{name}', _name.text.trim()));
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final micRow = Column(
      children: [
        const SizedBox(height: 18),
        Center(child: MicButton(listening: _listening, onTap: () => _listen(s))),
        const SizedBox(height: 8),
        Center(
          child: Text(_listening ? l('listening') : l('tapAndSpeak'),
              style: TextStyle(fontSize: 17, color: AppColors.muted)),
        ),
        if (_hint.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(_hint,
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: AppColors.warn)),
        ],
        const SizedBox(height: 18),
      ],
    );

    final List<Widget> body;
    switch (_step) {
      case 1:
        body = [
          TextField(
            controller: _name,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            // Grey, light hint so it never looks like an answer already filled in.
            decoration: InputDecoration(
              hintText: l('vaNameHint'),
              hintStyle:
                  TextStyle(fontSize: 20, fontWeight: FontWeight.w400, color: AppColors.muted),
            ),
            onChanged: (_) => setState(() {}),
          ),
          micRow,
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
            onPressed: _name.text.trim().isEmpty ? null : () => _go(2),
            child: Text(l('next'), style: const TextStyle(fontSize: 20)),
          ),
        ];
      case 2:
        body = [
          for (final k in VendorKind.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: BigChoice(
                onTap: () {
                  setState(() => _kind = k);
                  _go(3);
                },
                child: Text(l('kind_${k.name}'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              ),
            ),
          micRow,
        ];
      case 3:
        final err = amountError(s.lang, _price.text);
        body = [
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style:
                const TextStyle(fontFamily: amountFont, fontSize: 34, fontWeight: FontWeight.w700),
            decoration: InputDecoration(prefixText: '₹ ', errorText: err),
            onChanged: (_) => setState(() {}),
          ),
          micRow,
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
            onPressed: err != null ? null : () => _go(4),
            child: Text((parseAmount(_price.text.trim()) ?? 0) > 0 ? l('next') : l('vaLater'),
                style: const TextStyle(fontSize: 20)),
          ),
        ];
      default:
        final price = parseAmount(_price.text.trim()) ?? 0;
        body = [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.primary, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_name.text.trim(),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(l('kind_${_kind!.name}'), style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 4),
                Text(price > 0 ? '${l('word_${_kind!.name}')}: ${rupees(price)}' : l('noRateYet'),
                    style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 4),
                Text(l('vaFromFirst'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(64)),
            onPressed: _saving ? null : () => _save(s),
            child: Text(l('yesSave'), style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () => _go(1),
            child: Text(l('pickAgain')),
          ),
        ];
    }

    return Scaffold(
      appBar: AppBar(title: Text(l('vaTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Row(
            children: [
              for (var i = 1; i <= 4; i++) ...[
                Expanded(
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: i <= _step ? AppColors.primary : AppColors.line,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                if (i < 4) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Text(_question(s.lang),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.5)),
          const SizedBox(height: 14),
          ...body,
        ],
      ),
    );
  }
}
