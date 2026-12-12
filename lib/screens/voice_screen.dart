import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart' show periodMonthOf;
import '../models.dart' show ymd;
import '../vault.dart' show Todo;
import 'todos_screen.dart' show editTodo, todoLine;
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../voice.dart';
import '../voice_parse.dart';

/// First time the mic is used: say plainly that speech goes through the
/// phone's speech service (usually Google), and ask. True if agreed.
Future<bool> ensureMicConsent(BuildContext context, AppState s) async {
  if (s.micConsent) return true;
  String l(String k) => tr(s.lang, k);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l('micConsentTitle')),
      content: Text(l('micConsentBody'), style: const TextStyle(height: 1.6)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('micAgree'))),
      ],
    ),
  );
  if (ok == true) await s.setMicConsent();
  return ok == true;
}

/// Shared big mic button: listening shows a pulsing ring.
class MicButton extends StatelessWidget {
  const MicButton({super.key, required this.listening, required this.onTap});
  final bool listening;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: tr(context.read<AppState>().lang, listening ? 'tapWhenDone' : 'tapAndSpeak'),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: EdgeInsets.all(listening ? 10 : 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: listening ? AppColors.successSoft : Colors.transparent,
        ),
        child: SizedBox(
          width: 104,
          height: 104,
          child: FilledButton(
            style: FilledButton.styleFrom(
              shape: const CircleBorder(),
              backgroundColor: AppColors.success,
              padding: EdgeInsets.zero,
            ),
            onPressed: onTap,
            child: Icon(listening ? Icons.stop : Icons.mic, size: 48),
          ),
        ),
      ));
}

/// "మాట్లాడి చెప్పండి": say what happened; the app shows what it understood
/// and saves only after "సరే".
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  String _step = 'idle'; // idle → listening → heard / answer / saved
  String _heard = '';
  String _message = '';
  VoiceIntent? _intent;

  // For "mistake, remove it".
  DayEntry? _before;
  bool _hadEntry = false;
  Payment? _payment;

  Future<void> _listen(AppState s) async {
    if (_step == 'listening') {
      await Voice.stopListening();
      return;
    }
    if (!await ensureMicConsent(context, s)) return;
    if (!mounted) return;
    setState(() {
      _step = 'listening';
      _heard = '';
    });
    final r = await Voice.listen(s.lang, onPartial: (p) {
      if (mounted) setState(() => _heard = p);
    });
    if (!mounted) return;
    String l(String k) => tr(s.lang, k);
    if (r.error != ListenError.none) {
      setState(() {
        _step = 'idle';
        _message = l(r.error == ListenError.unavailable ? 'micUnavailable' : 'micNothing');
      });
      return;
    }
    await _handleText(s, r.text);
  }

  Future<void> _handleText(AppState s, String text) async {
    String l(String k) => tr(s.lang, k);
    final intent = parseVoice(text, s.vendors, today: s.now());
    setState(() {
      _heard = text;
      _intent = intent;
    });

    if (intent.action == VoiceAction.remind) {
      // "Remind me to…": say what was understood, then show it to check and
      // save (nothing is saved without the user's tap).
      final r = intent.reminder!;
      final draft = Todo(title: r.title, date: ymd(r.date), minutes: r.minutes);
      final said = l('remindHeard')
          .replaceAll('{t}', r.title)
          .replaceAll('{d}', todoLine(s.lang, draft, s.now()));
      setState(() {
        _step = 'answer';
        _message = said;
      });
      unawaited(Voice.say(said, s.lang));
      await editTodo(context, null, draft: draft);
      return;
    }
    if (intent.action == VoiceAction.askSpend || intent.action == VoiceAction.askWeek) {
      final text = intent.action == VoiceAction.askSpend ? s.answerSpent() : s.answerWeek();
      setState(() {
        _step = 'answer';
        _message = text;
      });
      await Voice.say(text, s.lang); // the user asked: always answer aloud
      return;
    }
    if (intent.action == VoiceAction.askDue) {
      final v = intent.vendor;
      final text = v == null
          ? s.answerOwed()
          : l('voiceOwes')
              .replaceAll('{name}', v.displayName(s.lang))
              .replaceAll('{x}', rupees(s.outstandingFor(v) < 0 ? 0 : s.outstandingFor(v)));
      setState(() {
        _step = 'answer';
        _message = text;
      });
      await Voice.say(text, s.lang); // the user asked: always answer aloud
      return;
    }
    if (intent.action == VoiceAction.unknown) {
      setState(() {
        _step = 'idle';
        _message = l('voiceNotUnderstood');
      });
      await s.say(l('voiceNotUnderstood'));
      return;
    }
    setState(() => _step = 'heard');
  }

  DateTime _day(AppState s) {
    final t = s.now();
    return DateTime(t.year, t.month, t.day - (_intent?.daysAgo ?? 0));
  }

  /// What the app understood, as a sentence.
  String _sentence(AppState s) {
    String l(String k) => tr(s.lang, k);
    final i = _intent!;
    final v = i.vendor!;
    final name = v.displayName(s.lang);
    final when = i.daysAgo == 1 ? l('yesterday') : l('today');
    switch (i.action) {
      case VoiceAction.paid:
        final paid = l('paySentence')
            .split('\n')
            .first
            .replaceAll('{name}', name)
            .replaceAll('{x}', rupees(i.number!));
        return i.daysAgo == 1 ? '$paid · $when' : paid;
      case VoiceAction.qty:
        return '$name · $when · ${qtyText(i.number!)} ${v.unitText(s.lang)}';
      default:
        final st = l(switch (i.status) {
          DayStatus.skipped => v.kind == VendorKind.staff ? 'absent' : 'skip',
          DayStatus.halfDay => 'halfDay',
          _ => 'came',
        });
        return '$name · $when · $st';
    }
  }

  Future<void> _save(AppState s) async {
    final i = _intent!;
    final v = i.vendor!;
    final day = _day(s);
    String l(String k) => tr(s.lang, k);
    if (i.action == VoiceAction.paid) {
      // "paid maid 500 yesterday": dated yesterday, in that day's bill.
      _payment = await s.recordPaid(v, i.number!,
          paidOn: day, periodMonth: periodMonthOf(v, day));
    } else {
      if (day.isBefore(DateTime.parse(v.startDate)) || !v.worksOn(day)) {
        setState(() {
          _step = 'idle';
          _message = l('voiceNotThatDay');
        });
        return;
      }
      _before = s.entryFor(v, day);
      _hadEntry = _before != null;
      if (i.action == VoiceAction.qty) {
        await s.setDay(v, day, i.number! <= 0 ? DayStatus.skipped : DayStatus.came, qty: i.number);
      } else {
        await s.setDay(v, day, i.status!);
      }
    }
    if (!mounted) return;
    final done = '${_sentence(s)} · ${l('saved')}';
    setState(() {
      _step = 'saved';
      _message = done;
    });
    await s.say(done);
  }

  Future<void> _undo(AppState s) async {
    final i = _intent!;
    if (i.action == VoiceAction.paid) {
      if (_payment != null) await s.deletePayment(_payment!, toBin: false);
    } else {
      final v = i.vendor!;
      final day = _day(s);
      if (_hadEntry) {
        await s.setDay(v, day, _before!.status, qty: _before!.qty, note: _before!.note);
      } else {
        await s.clearDay(v, day);
      }
    }
    if (mounted) {
      setState(() {
        _step = 'idle';
        _heard = '';
        _intent = null;
        _payment = null;
      });
    }
  }

  @override
  void dispose() {
    Voice.stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);

    Widget card(String text, {Color? border}) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border ?? AppColors.border, width: 2),
          ),
          child: Text(text, style: const TextStyle(fontSize: 21, height: 1.5)),
        );

    final List<Widget> top;
    switch (_step) {
      case 'listening':
        top = [
          Text(l('listening'),
              textAlign: TextAlign.center,
              style:
                  TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.success)),
          const SizedBox(height: 12),
          Text(_heard.isEmpty ? '…' : '“$_heard”',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 22)),
        ];
      case 'heard':
        top = [
          Text('${l('youSaid')}: “$_heard”',
              style: TextStyle(fontSize: 16, color: AppColors.muted)),
          const SizedBox(height: 10),
          Text(l('iUnderstood'), style: TextStyle(fontSize: 16, color: AppColors.muted)),
          const SizedBox(height: 6),
          card(_sentence(s), border: AppColors.primary),
          const SizedBox(height: 16),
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
            onPressed: () => _listen(s),
            child: Text(l('sayAgain')),
          ),
        ];
      case 'answer':
        top = [card(_message, border: AppColors.primary)];
      case 'saved':
        top = [
          Icon(Icons.check_circle, size: 72, color: AppColors.success),
          const SizedBox(height: 8),
          card(_message),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => _undo(s),
            child: Text(l('mistakeRemove'), style: const TextStyle(fontSize: 17)),
          ),
        ];
      default: // idle: examples (and any message)
        top = [
          if (_message.isNotEmpty) ...[
            card(_message, border: AppColors.warn),
            const SizedBox(height: 14),
          ],
          Text(l('voiceYouCanSay'), style: TextStyle(fontSize: 18, color: AppColors.muted)),
          const SizedBox(height: 10),
          for (final k in [
            'voiceEx1',
            'voiceEx2',
            'voiceEx3',
            'voiceEx4',
            'voiceEx5',
            'voiceEx6',
            'voiceEx7'
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _handleText(s, l(k)),
                child: card('“${l(k)}”'),
              ),
            ),
        ];
    }

    return Scaffold(
      appBar: AppBar(title: Text(l('speakToTell'))),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              children: top,
            ),
          ),
          if (_step != 'heard')
            Padding(
              padding: const EdgeInsets.only(bottom: 28, top: 8),
              child: Column(
                children: [
                  MicButton(listening: _step == 'listening', onTap: () => _listen(s)),
                  const SizedBox(height: 10),
                  Text(_step == 'listening' ? l('tapWhenDone') : l('tapAndSpeak'),
                      style: TextStyle(fontSize: 17, color: AppColors.muted)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A mic inside a text box: tap, speak (in the app language, so Telugu
/// speech becomes Telugu text), and the words are filled in.
class MicInField extends StatefulWidget {
  const MicInField({super.key, required this.onText, this.onPartial});
  final ValueChanged<String> onText;
  final ValueChanged<String>? onPartial;

  @override
  State<MicInField> createState() => _MicInFieldState();
}

class _MicInFieldState extends State<MicInField> {
  bool _on = false;

  @override
  void dispose() {
    if (_on) Voice.stopListening();
    super.dispose();
  }

  Future<void> _tap() async {
    final s = context.read<AppState>();
    if (_on) {
      await Voice.stopListening();
      return;
    }
    if (!await ensureMicConsent(context, s)) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _on = true);
    final r = await Voice.listen(s.lang, onPartial: widget.onPartial);
    if (!mounted) return;
    setState(() => _on = false);
    if (r.error != ListenError.none) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(
                tr(s.lang, r.error == ListenError.unavailable ? 'micUnavailable' : 'micNothing'))));
      return;
    }
    widget.onText(r.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<AppState>().lang;
    return IconButton(
      tooltip: tr(lang, _on ? 'tapWhenDone' : 'tapAndSpeak'),
      onPressed: _tap,
      iconSize: 30,
      style: IconButton.styleFrom(
          backgroundColor: _on ? AppColors.success : AppColors.successSoft,
          foregroundColor: _on ? AppColors.onStrong : AppColors.success),
      icon: Icon(_on ? Icons.stop : Icons.mic),
    );
  }
}
