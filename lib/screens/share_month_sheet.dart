import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../month_export.dart';
import '../strings.dart';

/// The Reports month card's share sheet: what to include, which language,
/// then the WhatsApp message.
Future<void> showShareMonth(BuildContext context, DateTime month) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => ShareMonthSheet(month: month),
  );
}

class ShareMonthSheet extends StatefulWidget {
  const ShareMonthSheet({super.key, required this.month});
  final DateTime month;

  @override
  State<ShareMonthSheet> createState() => _ShareMonthSheetState();
}

class _ShareMonthSheetState extends State<ShareMonthSheet> {
  bool days = true, payments = true, contacts = false;
  String? lang;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final appLang = s.lang;
    final out = lang ?? appLang;
    String l(String k) => tr(appLang, k);
    final export = buildMonthExport(s, widget.month);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('shareMonth'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('incDays'),
              contentPadding: EdgeInsets.zero,
              title: Text(l('incDays')),
              value: days,
              onChanged: (x) => setState(() => days = x),
            ),
            SwitchListTile(
              key: const Key('incPayments'),
              contentPadding: EdgeInsets.zero,
              title: Text(l('incPayments')),
              value: payments,
              onChanged: (x) => setState(() => payments = x),
            ),
            SwitchListTile(
              key: const Key('incContacts'),
              contentPadding: EdgeInsets.zero,
              title: Text(l('incContacts')),
              value: contacts,
              onChanged: (x) => setState(() => contacts = x),
            ),
            const SizedBox(height: 4),
            Text(l('exportLang')),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              key: const Key('exportLang'),
              segments: const [
                ButtonSegment(value: 'en', label: Text('English')),
                ButtonSegment(value: 'te', label: Text('తెలుగు')),
                ButtonSegment(value: 'hi', label: Text('हिन्दी')),
              ],
              selected: {out},
              onSelectionChanged: (x) => setState(() => lang = x.first),
            ),
            const SizedBox(height: 14),
            if (export.helpers.isEmpty)
              Text(l('nothingToShare'))
            else
              FilledButton.icon(
                key: const Key('shareText'),
                icon: const Icon(Icons.chat_outlined),
                label: Text(l('shareAsText')),
                onPressed: () {
                  final text = exportText(export, out,
                      options: ExportOptions(
                          days: days, payments: payments, contacts: contacts));
                  SharePlus.instance.share(ShareParams(text: text));
                },
              ),
            const SizedBox(height: 4),
            Text(l('shareAsTextSub'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
