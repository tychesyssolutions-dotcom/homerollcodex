import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../voice.dart';
import '../voice_parse.dart';
import 'today_screen.dart' show KindIcon;
import 'voice_screen.dart' show ensureMicConsent;
import 'widgets.dart';

/// Helpers to ask about today: daily helpers with a price, working today,
/// not already marked.
List<Vendor> checkInList(AppState s) {
  final t = s.now();
  return [
    for (final v in s.activeVendors)
      if ((v.kind == VendorKind.delivery || v.kind == VendorKind.staff) &&
          !v.isOffDay(t) &&
          priceOn(v, t) > 0 &&
          !DateTime.parse(v.startDate).isAfter(t) &&
          s.entryFor(v, t) == null)
        v
  ];
}

/// The daily check-in: the phone asks about each helper aloud ("సురేష్
/// ఈరోజు వచ్చారా?") and listens for yes / no. Big buttons do the same.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  late final List<Vendor> _list;
  int _i = 0;
  int _prompt = 0;
  bool _advancing = false;
  bool _listening = false;
  bool _retried = false; // one "say again" per question
  bool _useMic = true;
  String _hint = '';
  final _answers = <({Vendor v, bool came})>[];

  @override
  void initState() {
    super.initState();
    _list = checkInList(context.read<AppState>());
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    Voice.stopListening();
    Voice.stopSpeaking();
    super.dispose();
  }

  String _who(AppState s, Vendor v) => v.whoIn(s.lang);

  /// "సురేష్ ఈరోజు వచ్చారా?" with a person's name; otherwise a natural
  /// question for the work ("ఈరోజు పాలు వచ్చాయా?").
  String _question(AppState s, Vendor v) {
    final own = 'ciQ_${v.presetKey}';
    if (v.person.isEmpty && v.presetKey.isNotEmpty && tr(s.lang, own) != own) {
      return tr(s.lang, own);
    }
    return tr(s.lang, 'ciQuestion').replaceAll('{name}', _who(s, v));
  }

  Future<void> _start() async {
    if (_list.isEmpty) return _ask();
    final s = context.read<AppState>();
    final useMic = s.voiceIn && await ensureMicConsent(context, s);
    if (!mounted) return;
    if (useMic != _useMic) setState(() => _useMic = useMic);
    await _ask();
  }

  Future<void> _ask() async {
    if (!mounted) return;
    final s = context.read<AppState>();
    if (_advancing) return;
    if (_i >= _list.length) return _finish();
    final prompt = ++_prompt;
    bool current() => mounted && !_advancing && prompt == _prompt;
    final v = _list[_i];
    await Voice.sayAndWait(_question(s, v), s.lang);
    if (!current() || !_useMic) return;
    setState(() {
      _listening = true;
      _hint = '';
    });
    // Short listen: a yes / no takes a second or two.
    var r = await Voice.listen(s.lang, maxListen: const Duration(seconds: 6));
    if (!current()) return;
    // Nothing heard: ask once more, then fall back to the buttons.
    if (r.error == ListenError.noSpeech && !_retried) {
      _retried = true;
      setState(() => _hint = tr(s.lang, 'ciOnceMore'));
      await Voice.sayAndWait(tr(s.lang, 'ciOnceMore'), s.lang);
      if (!current()) return;
      r = await Voice.listen(s.lang, maxListen: const Duration(seconds: 6));
      if (!current()) return;
    }
    setState(() => _listening = false);
    if (r.error != ListenError.none) {
      setState(() => _hint = tr(s.lang, 'ciTapInstead'));
      return;
    }
    final yes = parseYesNo(r.text);
    if (yes == null) {
      setState(() => _hint = '“${r.text}” · ${tr(s.lang, 'ciTapInstead')}');
      return;
    }
    await _answer(yes);
  }

  Future<void> _answer(bool came) async {
    final s = context.read<AppState>();
    if (_advancing || _i >= _list.length) return;
    _advancing = true;
    _prompt++;
    final v = _list[_i];
    try {
      await Voice.stopListening();
      await Voice.stopSpeaking();
      await s.setDay(v, s.now(), came ? DayStatus.came : DayStatus.skipped,
          qty: came && v.kind == VendorKind.delivery ? v.defaultQty : null);
    } finally {
      _advancing = false;
    }
    if (!mounted) return;
    _answers.add((v: v, came: came));
    setState(() {
      _i++;
      _listening = false;
      _hint = '';
      _retried = false;
    });
    await _ask();
  }

  Future<void> _skip() async {
    if (_advancing || _i >= _list.length) return;
    _advancing = true;
    _prompt++;
    try {
      await Voice.stopListening();
      await Voice.stopSpeaking();
    } finally {
      _advancing = false;
    }
    if (!mounted) return;
    setState(() {
      _i++;
      _listening = false;
      _hint = '';
      _retried = false;
    });
    await _ask();
  }

  Future<void> _finish() async {
    final s = context.read<AppState>();
    setState(() {});
    final came = _answers.where((a) => a.came).length;
    final not = _answers.length - came;
    await Voice.say(
        tr(s.lang, 'ciDone').replaceAll('{a}', '$came').replaceAll('{b}', '$not'), s.lang);
  }

  Future<void> _undoAll() async {
    final s = context.read<AppState>();
    for (final a in _answers) {
      await s.clearDay(a.v, s.now());
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);

    Widget body;
    if (_list.isEmpty) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l('ciNothing'),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, height: 1.5)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(l('done'))),
          ],
        ),
      );
    } else if (_i >= _list.length) {
      final came = _answers.where((a) => a.came).length;
      body = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.check_circle, size: 88, color: AppColors.success),
          const SizedBox(height: 12),
          Text(
              l('ciDone').replaceAll('{a}', '$came').replaceAll('{b}', '${_answers.length - came}'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.5)),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
            onPressed: () => Navigator.pop(context),
            child: Text(l('done'), style: const TextStyle(fontSize: 20)),
          ),
          TextButton(onPressed: _undoAll, child: Text(l('mistakeRemove'))),
        ],
      );
    } else {
      final v = _list[_i];
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Progress: one bar per helper.
          Row(
            children: [
              for (var k = 0; k < _list.length; k++) ...[
                Expanded(
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: k <= _i ? AppColors.primary : AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                if (k < _list.length - 1) const SizedBox(width: 6),
              ],
            ],
          ),
          const Spacer(),
          Center(child: KindIcon(v.kind, size: 96, preset: v.presetKey, color: helperColor(v.id))),
          const SizedBox(height: 18),
          Text(_question(s, v),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.4)),
          const SizedBox(height: 12),
          Text(
              _listening
                  ? l('listening')
                  : _hint.isNotEmpty
                      ? _hint
                      : (_useMic ? l('ciSayYesNo') : ''),
              textAlign: TextAlign.center,
              style:
                  TextStyle(fontSize: 17, color: _listening ? AppColors.success : AppColors.muted)),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: AppColors.onStrong,
                      minimumSize: const Size.fromHeight(72)),
                  onPressed: () => _answer(true),
                  child: Text('${l('came')} ✓', style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.warn,
                      foregroundColor: AppColors.onStrong,
                      minimumSize: const Size.fromHeight(72)),
                  onPressed: () => _answer(false),
                  child: Text(l(v.kind == VendorKind.staff ? 'absent' : 'skip'),
                      style: const TextStyle(fontSize: 22)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Wraps to two lines when large text doesn't fit both side by side.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(onPressed: _skip, child: Text(l('ciSkipQ'))),
              if (_useMic)
                TextButton.icon(
                  onPressed: _listening ? null : _ask,
                  icon: const Icon(Icons.mic),
                  label: Text(l('ciAskAgain')),
                ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l('ciTitle'))),
      // Scrolls when large text on a small phone doesn't fit.
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - 24),
            child: IntrinsicHeight(child: body),
          ),
        ),
      ),
    );
  }
}

/// The button on Today that starts the check-in (only when there is
/// someone to ask about).
class CheckInButton extends StatefulWidget {
  const CheckInButton({super.key});

  @override
  State<CheckInButton> createState() => _CheckInButtonState();
}

class _CheckInButtonState extends State<CheckInButton> {
  /// Was on screen: once everyone is marked it stays as a short "done" note,
  /// so the page does not jump up under the finger.
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final n = checkInList(s).length;
    String l(String k) => tr(s.lang, k);
    if (n == 0) {
      if (!_shown) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
              color: AppColors.successSoft, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Icon(Icons.check_circle, color: AppColors.success),
            const SizedBox(width: 10),
            Expanded(
                child: Text(l('ciDoneToday'),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.success))),
          ]),
        ),
      );
    }
    _shown = true;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: BigChoice(
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckInScreen())),
        background: AppColors.successSoft,
        border: AppColors.success,
        child: Row(
          children: [
            Icon(Icons.record_voice_over, size: 34, color: AppColors.success),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l('ciTitle'),
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  Text(l(n == 1 ? 'ciSubOne' : 'ciSub').replaceAll('{n}', '$n'),
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 30),
          ],
        ),
      ),
    );
  }
}
