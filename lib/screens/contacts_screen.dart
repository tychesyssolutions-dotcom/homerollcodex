// Contacts: the people you call for the home, with a call button. Helpers
// with a phone number show too; India's emergency numbers are always there.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../contacts.dart';
import '../strings.dart';
import '../theme.dart';
import 'vendor_detail_screen.dart';
import 'voice_screen.dart' show MicInField;

/// Opens the phone's dialler with [phone] (the user presses call there).
Future<void> dial(BuildContext context, String phone) async {
  final d = dialable(phone);
  if (d == null) return;
  try {
    if (await launchUrl(Uri(scheme: 'tel', path: d))) return;
  } catch (_) {
    // Some tablets have no dialler.
  }
  if (!context.mounted) return;
  final lang = context.read<AppState>().lang;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(phone),
      action: SnackBarAction(label: tr(lang, 'copyNumber'),
        onPressed: () => Clipboard.setData(ClipboardData(text: phone)))));

}

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  String _group = 'all';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final mine = s.contacts.where((c) => _group == 'all' || c.group == _group).toList();
    final helpers = _group == 'all' || _group == 'other'
        ? s.activeVendors.where((v) => dialable(v.phone) != null).toList()
        : const [];

    Widget callButton(String phone) => IconButton.filled(
          tooltip: l('callTip'),
          style: IconButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: AppColors.onStrong,
              minimumSize: const Size(48, 48)),
          onPressed: () => dial(context, phone),
          icon: const Icon(Icons.call),
        );

    Widget row(String emoji, String name, String sub, String phone, {VoidCallback? onTap}) =>
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
                  child: Text(emoji, style: const TextStyle(fontSize: 21)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text([if (sub.isNotEmpty) sub, phone].join(' · '),
                          style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ),
                ),
                callButton(phone),
              ],
            ),
          ),
        );

    final rows = <Widget>[
      for (final c in mine)
        row(contactGroupEmoji[c.group] ?? '📇', c.name, c.role, c.phone,
            onTap: () => editContact(context, c)),
      for (final v in helpers)
        row(workPicture(v.presetKey, v.kind), v.fullName(s.lang), l('fromHelpers'), v.phone,
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!)))),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l('contactsTitle')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () =>
                  editContact(context, null, group: _group == 'all' ? 'repairs' : _group),
              icon: const Icon(Icons.add),
              label: Text(l('add')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Text(l('contactsSub'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
          const SizedBox(height: 12),
          // India's emergency numbers: always one tap away.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.softRed,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                for (final (emoji, key, number) in emergencyNumbers)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => dial(context, number),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            Text(emoji, style: const TextStyle(fontSize: 22)),
                            Text(number,
                                style: TextStyle(
                                    fontFamily: amountFont,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.warn)),
                            Text(l(key),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: AppColors.ink)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in ['all', ...contactGroups])
                ChoiceChip(
                  label: Text(g == 'all' ? l('cgAll') : '${contactGroupEmoji[g]} ${l('cg_$g')}'),
                  selected: _group == g,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _group = g),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Column(
                children: [
                  Text(l('contactsEmpty'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: AppColors.muted)),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: AppDecor.card(radius: 18),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: AppColors.divider),
                    rows[i],
                  ],
                ],
              ),
            ),
          if ((_group == 'all' || _group == 'other') &&
              s.activeVendors.any((v) => dialable(v.phone) == null))
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(l('contactsHelperHint'),
                  style: TextStyle(fontSize: 13.5, color: AppColors.muted)),
            ),
        ],
      ),
    );
  }
}

/// Add ([c] null) or change a contact.
Future<void> editContact(BuildContext context, HomeContact? c, {String group = 'repairs'}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ContactSheet(contact: c, group: group),
  );
}

class _ContactSheet extends StatefulWidget {
  const _ContactSheet({this.contact, required this.group});
  final HomeContact? contact;
  final String group;

  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  late final _name = TextEditingController(text: widget.contact?.name ?? '');
  late final _role = TextEditingController(text: widget.contact?.role ?? '');
  late final _phone = TextEditingController(text: widget.contact?.phone ?? '');
  late String _group = widget.contact?.group ?? widget.group;

  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final c = widget.contact;
    // Eases up with the keyboard instead of jumping.
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: Listenable.merge([_name, _phone]),
          builder: (context, _) {
            final phoneOk = dialable(_phone.text) != null;
            final ok = _name.text.trim().isNotEmpty && phoneOk;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l(c == null ? 'contactAdd' : 'contactEdit'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in contactGroups)
                      ChoiceChip(
                        label: Text('${contactGroupEmoji[g]} ${l('cg_$g')}'),
                        selected: _group == g,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _group = g),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _name,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                      labelText: l('contactName'),
                      suffixIcon: s.voiceIn
                          ? MicInField(onText: (t) => setState(() => _name.text = t))
                          : null),
                ),
                TextField(
                  controller: _role,
                  maxLength: 30,
                  decoration:
                      InputDecoration(labelText: l('contactRole'), hintText: l('contactRoleHint')),
                ),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 20,
                  decoration: InputDecoration(
                    labelText: l('contactPhone'),
                    errorText: _phone.text.trim().isEmpty || phoneOk ? null : l('phoneBad'),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: !ok
                      ? null
                      : () async {
                          final x = c ?? HomeContact(name: '', phone: '');
                          x
                            ..name = _name.text.trim()
                            ..role = _role.text.trim()
                            ..phone = _phone.text.trim()
                            ..group = _group;
                          await s.saveContact(x);
                          if (context.mounted) Navigator.pop(context);
                        },
                  child: Text(l('save'), style: const TextStyle(fontSize: 18)),
                ),
                if (c != null)
                  TextButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      Navigator.pop(context);
                      final binId = await s.deleteContact(c);
                      messenger
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                          content: Text(l('movedToBin')),
          duration: const Duration(seconds: 8), // time to notice and undo
                          persist: false,
                          action: SnackBarAction(
                              label: l('undo'), onPressed: () => s.restoreFromBin(binId)),
                        ));
                    },
                    icon: Icon(Icons.delete_outline, color: AppColors.warn),
                    label: Text(l('delete'), style: TextStyle(color: AppColors.warn)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
