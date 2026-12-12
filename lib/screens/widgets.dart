import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../expenses.dart' show RecurringBill;
import '../strings.dart';
import '../theme.dart';
import '../numbers.dart';

/// The message to show under an amount field, or null when it's fine/empty.
String? amountError(String lang, String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  final n = parseNum(t);
  if (n == null || n < 0) return tr(lang, 'invalidNumber');
  if (n > maxAmount) return tr(lang, 'tooBig');
  return null;
}

/// Asks for a number (quantity, pieces, amount). Returns null if cancelled.
Future<({double value, String note})?> askNumber(
  BuildContext context, {
  required String lang,
  required String title,
  required String label,
  double? initial,
  bool withNote = false,
  String? noteHint,
}) {
  final ctrl = TextEditingController(text: initial == null ? '' : qtyText(initial));
  final noteCtrl = TextEditingController();
  final formKey = GlobalKey<FormState>();
  return showDialog<({double value, String note})>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: label),
              validator: (v) {
                final n = parseNum((v ?? '').trim());
                if (n == null || n < 0) return tr(lang, 'invalidNumber');
                if (n > maxAmount) return tr(lang, 'tooBig');
                return null;
              },
            ),
            if (withNote) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: noteCtrl,
                decoration: InputDecoration(labelText: tr(lang, 'note'), hintText: noteHint),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(lang, 'cancel'))),
        FilledButton(
          onPressed: () {
            if (!formKey.currentState!.validate()) return;
            Navigator.pop(ctx, (
              value: parseNum(ctrl.text.trim())!,
              note: noteCtrl.text.trim(),
            ));
          },
          child: Text(tr(lang, 'save')),
        ),
      ],
    ),
  );
}

/// Small grey section label.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text.toUpperCase(),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
      );
}

/// One label/value row inside a summary card.
class SummaryRow extends StatelessWidget {
  const SummaryRow(this.label, this.value, {super.key, this.highlight = false, this.last = false});
  final String label;
  final String value;
  final bool highlight;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: highlight ? AppColors.primarySoft : null,
          border: last ? null : Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 15, fontWeight: highlight ? FontWeight.w700 : FontWeight.normal)),
            ),
            const SizedBox(width: 8),
            // Right-aligned, and wraps rather than overflowing when long.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: highlight ? 19 : 15, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}

void showSaved(BuildContext context, String lang,
    {VoidCallback? onUndo, String? text, Duration? duration}) {
  // With Undo: long enough to notice a mistake and reach the button.
  duration ??= Duration(seconds: onUndo == null ? 3 : 6);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text ?? tr(lang, 'saved')),
      duration: duration,
      // With an action Flutter keeps the bar until tapped; let it go away.
      persist: false,
      action: onUndo == null ? null : SnackBarAction(label: tr(lang, 'undo'), onPressed: onUndo),
    ));
}

/// A big, card-like choice button (elder-friendly). A real button, so
/// TalkBack announces it and reads its whole text as one label.
class BigChoice extends StatelessWidget {
  const BigChoice({
    super.key,
    required this.onTap,
    required this.child,
    this.background,
    this.border,
    this.borderWidth = 2,
  });
  final VoidCallback? onTap;
  final Widget child;

  /// Null: the card colour / the usual line colour (light or dark).
  final Color? background;
  final Color? border;
  final double borderWidth;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: background ?? AppColors.card,
          foregroundColor: AppColors.ink,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          minimumSize: const Size.fromHeight(64),
          side: BorderSide(color: border ?? AppColors.line, width: borderWidth),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: onTap,
        child: child,
      );
}

/// A money field that clearly asks for an amount: a question on top and a
/// big ₹ box, so it never looks like an ordinary text line.
class AmountBox extends StatelessWidget {
  const AmountBox({
    super.key,
    required this.question,
    required this.controller,
    this.hint,
    this.validator,
    this.autofocus = false,
  });
  final String question;
  final TextEditingController controller;
  final String? hint;
  final FormFieldValidator<String>? validator;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(question, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            // "₹15,000" under the box once it is in thousands, so a missing
            // or extra zero is easy to see.
            TextFormField(
              controller: controller,
              autofocus: autofocus,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontFamily: amountFont, fontSize: 30, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                prefixText: '₹ ',
                hintText: '0',
                filled: true,
                fillColor: AppColors.card,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.primary, width: 2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.primary, width: 3),
                ),
              ),
              validator: validator,
            ),
            // Says right away when what's typed isn't an amount (letters,
            // a minus, an extra zero or two), instead of a dead button.
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, v, _) {
                final t = v.text.trim();
                final n = parseNum(t);
                final err = t.isEmpty
                    ? null
                    : n == null || n < 0
                        ? 'invalidNumber'
                        : n > maxAmount
                            ? 'tooBig'
                            : null;
                if (err == null && n != null && n >= 1000 && n <= maxAmount) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(rupees(n),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  );
                }
                if (err == null || validator != null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(tr(Localizations.localeOf(context).languageCode, err),
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.warn)),
                );
              },
            ),
            if (hint != null) ...[
              const SizedBox(height: 6),
              Text(hint!, style: TextStyle(fontSize: 14, color: AppColors.muted)),
            ],
          ],
        ),
      );
}

/// Big date grid instead of a dropdown. Returns the picked day.
/// [maxDay] 28 for a helper's bill start (every month has it); 31 for a
/// monthly bill's due day ([title] then says so, and a note explains that
/// shorter months use their last day).
Future<int?> pickBillDay(BuildContext context, String lang, int current,
    {int maxDay = 28, String titleKey = 'billStartDay'}) {
  String l(String k) => tr(lang, k);
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l(titleKey), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                backgroundColor: current == 1 ? AppColors.primary : AppColors.success,
              ),
              onPressed: () => Navigator.pop(ctx, 1),
              child: Text(l('billDayFirst'), style: const TextStyle(fontSize: 18)),
            ),
            const SizedBox(height: 12),
            Text(l('billDayOther'), style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var d = 1; d <= maxDay; d++)
                  Material(
                    color: d == current ? AppColors.primary : AppColors.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: AppColors.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.pop(ctx, d),
                      child: Center(
                        child: Text('$d',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: d == current ? Colors.white : AppColors.ink)),
                      ),
                    ),
                  ),
              ],
            ),
            if (maxDay > 28) ...[
              const SizedBox(height: 10),
              Text(l('dueDayShortMonth'), style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
            ],
          ],
        ),
      ),
    ),
  );
}

/// A coloured action button: soft tinted background, coloured icon, dark
/// text. Each kind of action has its own colour (works in dark mode too).
class ActionTile extends StatelessWidget {
  const ActionTile(
      {super.key,
      required this.icon,
      required this.label,
      required this.tint,
      required this.onTap});
  final IconData icon;
  final String label;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: tint.withValues(alpha: AppColors.dark ? 0.22 : 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tint.withValues(alpha: 0.45), width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, color: tint, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// "Good evening, Lakshmi": the name in saffron (warm orange at night).
class GreetingText extends StatelessWidget {
  const GreetingText({super.key, required this.greeting, required this.name, required this.style});
  final String greeting;
  final String name;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(style: style, children: [
          TextSpan(text: name.isEmpty ? greeting : '$greeting, '),
          if (name.isNotEmpty)
            TextSpan(
                text: name,
                style:
                    TextStyle(color: AppColors.dark ? const Color(0xFFF0A766) : AppColors.primary)),
        ]),
      );
}


Future<DateTime?> safeDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
  Locale? locale,
}) {
  final first = firstDate.isBefore(initialDate) ? firstDate : initialDate;
  final last = lastDate.isAfter(initialDate) ? lastDate : initialDate;
  return showDatePicker(context: context, initialDate: initialDate,
      firstDate: first, lastDate: last.isBefore(first) ? first : last,
      helpText: helpText, locale: locale);
}


Future<XFile?> pickHouseholdPhoto(BuildContext context, ImageSource source,
    {double maxWidth = 2000, int imageQuality = 85}) async {
  try {
    return await ImagePicker().pickImage(source: source, maxWidth: maxWidth,
        imageQuality: imageQuality);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:
          Text(tr(Localizations.localeOf(context).languageCode, 'photoFailed'))));
    }
    return null;
  }
}

/// How money was paid. Stored on expenses as `method`, on helper payments
/// as the note ('UPI', 'Card', 'Bank'; cash leaves the note empty).
const payMethods = ['cash', 'upi', 'card', 'bank'];

String payMethodLabel(String lang, String m, {bool emoji = true}) {
  final (e, t) = switch (m) {
    'upi' => ('📱', 'UPI'),
    'card' => ('💳', tr(lang, 'methodCard')),
    'bank' => ('🏦', tr(lang, 'methodBank')),
    _ => ('💵', tr(lang, 'expCash')),
  };
  return emoji ? '$e $t' : t;
}

/// Cash / UPI / Card / Bank, one tap each.
class PayMethodChips extends StatelessWidget {
  const PayMethodChips(
      {super.key, required this.lang, required this.value, required this.onChanged, this.methods = payMethods});
  final String lang;
  final String value;
  final ValueChanged<String> onChanged;
  final List<String> methods;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in methods)
          ChoiceChip(
            label: Text(payMethodLabel(lang, m), style: const TextStyle(fontSize: 15)),
            selected: value == m,
            showCheckmark: false,
            selectedColor: AppColors.primarySoft,
            onSelected: (_) => onChanged(m),
          ),
      ]);
}

/// "Payment date · 5 Dec · Change ›". Future dates can't be picked: a
/// payment is only written once it has happened.
class PayDateTile extends StatelessWidget {
  const PayDateTile(
      {super.key, required this.lang, required this.date, required this.today, required this.onChanged});
  final String lang;
  final DateTime date;
  final DateTime today;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.calendar_today_outlined),
        title: Text(tr(lang, 'payOn')),
        subtitle: Text(shortDate(lang, date), style: const TextStyle(fontSize: 16)),
        trailing: Text('${tr(lang, 'change')} ›',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.primary)),
        onTap: () async {
          final picked = await safeDatePicker(
              context: context,
              initialDate: date.isAfter(today) ? today : date,
              firstDate: DateTime(1990),
              lastDate: today);
          if (picked != null) onChanged(picked);
        },
      );
}

/// After adding a monthly bill or loan whose day this month has passed:
/// "Already paid this month's ₹12,400 (due 5 Dec)?" Yes writes it, so this
/// month's reports count it.
Future<void> askPaidThisMonth(BuildContext context, AppState s, RecurringBill b) async {
  final due = s.dueEarlierThisMonth(b);
  if (due == null) return;
  String l(String k) => tr(s.lang, k);
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l('paidThisMonthQ')
          .replaceAll('{a}', rupees(b.amount))
          .replaceAll('{d}', shortDate(s.lang, due))),
      content: Text(l('paidThisMonthSub')),
      actions: [
        TextButton(
            key: const Key('paidThisMonthNo'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l('paidThisMonthNo'))),
        FilledButton(
            key: const Key('paidThisMonthYes'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l('paidThisMonthYes'))),
      ],
    ),
  );
  if (yes == true) {
    await s.recordEarlierThisMonth(b);
  } else if (yes == false) {
    await s.keepDueThisMonth(b);
  }
}
