import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../month_export.dart';
import '../month_pdf.dart';
import '../month_xlsx.dart';
import '../strings.dart';
import 'month_card.dart';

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

  /// Making a file: the buttons wait (a Telugu PDF takes a moment).
  bool _busy = false;

  Future<void> _making(AppState s, Future<void> Function() make) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await make();
    } catch (e) {
      debugPrint('Share month failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(tr(s.lang, 'exportFailed'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  late final _home = TextEditingController(text: context.read<AppState>().homeName);

  @override
  void dispose() {
    _home.dispose();
    super.dispose();
  }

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
            // Saved as they type, so the next month's bills have it too.
            TextField(
              key: const Key('homeName'),
              controller: _home,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                  labelText: l('homeNameLabel'), hintText: l('homeNameHint'), counterText: ''),
              onChanged: s.setHomeName,
            ),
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
            else ...[
              FilledButton.icon(
                key: const Key('shareCard'),
                icon: const Icon(Icons.image_outlined),
                label: Text(l('shareAsCard')),
                onPressed: () {
                  final text = exportText(export, out,
                      options: ExportOptions(
                          days: days, payments: payments, contacts: contacts));
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              MonthCardScreen(month: widget.month, lang: out, caption: text)));
                },
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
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
            ],
            if (export.helpers.isNotEmpty) ...[
              const SizedBox(height: 8),
              if (_busy) const LinearProgressIndicator(key: Key('exportBusy')),
              OutlinedButton.icon(
                key: const Key('sharePdf'),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(l('shareAsPdf')),
                onPressed: _busy ? null : () => _making(s, () => _sharePdf(s, export, out)),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('shareXlsx'),
                icon: const Icon(Icons.table_chart_outlined),
                label: Text(l('shareAsXlsx')),
                onPressed: _busy ? null : () => _making(s, () => _shareXlsx(export, out)),
              ),
            ],
            const SizedBox(height: 4),
            Text(l('shareAsTextSub'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Future<void> _sharePdf(AppState s, MonthExport export, String out) async {
    final bytes = await exportPdf(export, await loadPdfFonts(),
        lang: out,
        made: s.now(),
        options: ExportOptions(days: days, payments: payments, contacts: contacts));
    final m = export.month;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/Homeroll-helpers-${m.year}-${m.month.toString().padLeft(2, '0')}.pdf');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
        ShareParams(files: [XFile(f.path, mimeType: 'application/pdf')]));
  }

  Future<void> _shareXlsx(MonthExport export, String out) async {
    final bytes = exportXlsx(export,
        lang: out, options: ExportOptions(days: days, payments: payments, contacts: contacts));
    final m = export.month;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/Homeroll-helpers-${m.year}-${m.month.toString().padLeft(2, '0')}.xlsx');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [
      XFile(f.path,
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
    ]));
  }
}
