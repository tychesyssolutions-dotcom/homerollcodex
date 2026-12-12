import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_lock.dart';
import '../app_state.dart';
import 'bin_screen.dart';
import '../backup.dart';
import '../backup_crypto.dart';
import '../models.dart' show ymd;
import '../reminder.dart';
import '../strings.dart';
import '../theme.dart';
import 'about_screen.dart';
import 'days_flow_screen.dart';
import 'voice_screen.dart' show MicInField;
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(title: Text(l('settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionLabel(l('yourName')),
          Card(
            child: ListTile(
              leading: Icon(Icons.person_outline, color: AppColors.primary),
              title: Text(s.userName.isEmpty ? l('yourNameHint') : s.userName,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              subtitle: Text(s.greetingText()),
              trailing: Text(l('change'),
                  style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
              onTap: () => askUserName(context, s),
            ),
          ),
          const SizedBox(height: 16),
          SectionLabel(l('language')),
          Card(
            child: Column(
              children: [
                for (final code in supportedLangs)
                  ListTile(
                    title: Text(langNames[code]!),
                    trailing: s.lang == code ? Icon(Icons.check, color: AppColors.primary) : null,
                    onTap: () => s.setLang(code),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionLabel(l('appType')),
          Card(
            child: Column(
              children: [
                for (final simple in [true, false])
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(l(simple ? 'simpleTitle' : 'fullTitle'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    subtitle: Text(l(simple ? 'simpleSub' : 'fullSub')),
                    trailing: s.simpleMode == simple
                        ? Icon(Icons.check_circle, color: AppColors.primary)
                        : null,
                    onTap: () => s.setSimpleMode(simple),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(Icons.dark_mode_outlined, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Text(l('appearance'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'system', label: Text(l('themeAuto'))),
                      ButtonSegment(value: 'light', label: Text(l('themeLight'))),
                      ButtonSegment(value: 'dark', label: Text(l('themeDark'))),
                    ],
                    selected: {s.themeMode},
                    onSelectionChanged: (v) => s.setThemeMode(v.first),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: SwitchListTile(
              secondary: Icon(Icons.text_increase, color: AppColors.primary),
              title: Text(l('largeText')),
              subtitle: Text(l('largeTextSub')),
              value: s.largeText,
              onChanged: s.setLargeText,
            ),
          ),

          const SizedBox(height: 16),
          SectionLabel(l('voice')),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(Icons.volume_up_outlined, color: AppColors.primary),
                  title: Text(l('readAloud')),
                  subtitle: Text(l('readAloudSub')),
                  value: s.voiceOut,
                  onChanged: s.setVoiceOut,
                ),
                SwitchListTile(
                  secondary: Icon(Icons.mic_none, color: AppColors.primary),
                  title: Text(l('speakToTell')),
                  subtitle: Text(l('speakToTellSub')),
                  value: s.voiceIn,
                  onChanged: s.setVoiceIn,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionLabel(l('remindersHeader')),
          Card(
            child: Column(
              children: [
                if (s.alertsBlocked)
                  ListTile(leading: const Icon(Icons.notifications_off_outlined),
                    title: Text(l('notifDenied')), onTap: () async {
                      if (Platform.isAndroid) {
                        await const MethodChannel('homeroll/settings').invokeMethod<void>('notifications');
                      } else {
                        await s.syncAlerts(ask: true);
                      }
                    }),
                SwitchListTile(
                  title: Text(l('billAlertsSet')),
                  value: s.billAlerts,
                  onChanged: (on) => s.setBillAlerts(on),
                ),
                SwitchListTile(
                  title: Text(l('payAlertsSet')),
                  value: s.payAlerts,
                  onChanged: (on) => s.setPayAlerts(on),
                ),
                ListTile(
                  title: Text(l('alertTimeSet')),
                  trailing: Text(TimeOfDay(hour: s.alertHour, minute: 0).format(context),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () async {
                    final t = await showTimePicker(
                        context: context, initialTime: TimeOfDay(hour: s.alertHour, minute: 0));
                    if (t != null) await s.setAlertHour(t.hour);
                  },
                ),
                SwitchListTile(
                  title: Text(l('homeAlertsSet')),
                  value: s.homeAlerts,
                  onChanged: (on) => s.setHomeAlerts(on),
                ),
                SwitchListTile(
                  title: Text(l('dailyReminder')),
                  value: s.reminderOn,
                  onChanged: (on) async {
                    final messenger = ScaffoldMessenger.of(context);
                    final granted = await s.setReminderOn(on);
                    if (!granted) {
                      messenger
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(l('notifDenied'))));
                    }
                  },
                ),
                ListTile(
                  enabled: s.reminderOn,
                  title: Text(l('reminderTime')),
                  trailing: Text(
                    TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute).format(context),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute),
                    );
                    if (t != null) await s.setReminderTime(t.hour, t.minute);
                  },
                ),
                if (kDebugMode)
                  ListTile(
                    leading: const Icon(Icons.bug_report_outlined),
                    title: Text(l('testReminder')),
                    onTap: () {
                      Reminder.showNow(s.lang);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(l('testReminderSent'))));
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              // Same name and picture as on the Helpers tab.
              leading: Icon(Icons.date_range_outlined, color: AppColors.primary),
              title: Text(l('severalDays'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(l('severalDaysSub')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const DaysFlowScreen())),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: SwitchListTile(
              secondary: Icon(Icons.lock_outline, color: AppColors.primary),
              title: Text(l('appLock')),
              subtitle: Text(l('appLockSub')),
              value: s.lockEnabled,
              onChanged: (on) async {
                final messenger = ScaffoldMessenger.of(context);
                if (on && !await AppLock.available()) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(l('noPhoneLock'))));
                  return;
                }
                // Unlock once to turn it on (proves it works) or off (so
                // someone else can't just switch it off).
                if (!await AppLock.unlock(l('unlockReason'))) {
                  messenger
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(l(on ? 'lockNotOn' : 'lockStillOn'))));
                  return;
                }
                await s.setLockEnabled(on);
              },
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Icon(Icons.account_balance_wallet_outlined, color: AppColors.primary),
              title: Text(l('budget'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                  '${s.monthlyBudget > 0 ? rupees(s.monthlyBudget) : l('budgetSub')}\n${l('budgetVsCategories')}'),
              onTap: () async {
                final r = await askNumber(context,
                    lang: s.lang,
                    title: l('budget'),
                    label: '₹',
                    initial: s.monthlyBudget > 0 ? s.monthlyBudget : null);
                if (r != null) await s.setMonthlyBudget(r.value);
              },
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Icon(Icons.celebration_outlined, color: AppColors.primary),
              title: Text(l('bonusDay'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                  '${s.bonusDate == null ? l('notSet') : shortDate(s.lang, s.bonusDate!)}\n${l('bonusDaySub')}'),
              isThreeLine: true,
              trailing: s.bonusDate == null
                  ? null
                  : IconButton(
                      key: const Key('clearBonus'),
                      tooltip: l('clearDate'),
                      icon: const Icon(Icons.close),
                      onPressed: () => s.setBonusDate(null)),
              onTap: () async {
                final t = s.now();
                final today = DateTime(t.year, t.month, t.day);
                final nov1 = DateTime(t.year, 11, 1);
                final defaultDate = nov1.isBefore(today) ? DateTime(t.year + 1, 11, 1) : nov1;
                final initial = s.bonusDate ?? defaultDate;
                final d = await safeDatePicker(
                  context: context,
                  initialDate: initial.isBefore(today) ? today : initial,
                  firstDate: today,
                  lastDate: DateTime(t.year + 1, 12, 31),
                  locale: Locale(s.lang),
                  helpText: l('bonusDay'),
                );
                if (d != null) await s.setBonusDate(d);
              },
            ),
          ),
          const SizedBox(height: 16),
          SectionLabel(l('backup')),
          const BackupCard(),
          const SizedBox(height: 16),
          // Rarely needed settings, out of the way.
          Card(
            child: ExpansionTile(
              leading: Icon(Icons.tune, color: AppColors.primary),
              title: Text(l('moreSettings'), style: const TextStyle(fontWeight: FontWeight.w600)),
              children: [
                SwitchListTile(
                  secondary: Icon(Icons.currency_rupee, color: AppColors.primary),
                  title: Text(l('wholeRupees')),
                  subtitle: Text(l('wholeRupeesSub')),
                  value: s.wholeRupees,
                  onChanged: s.setWholeRupees,
                ),
                ListTile(
                  leading: Icon(Icons.delete_outline, color: AppColors.primary),
                  title: Text(l('binTitle')),
                  subtitle: Text(l('binSub')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const BinScreen())),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: ListTile(
              leading: Icon(Icons.info_outline, color: AppColors.primary),
              title: Text(l('aboutTitle'), style: const TextStyle(fontWeight: FontWeight.w600)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
            ),
          ),
          const SizedBox(height: 16),
          Text(l('privacyNote'),
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
      ),
    );
  }
}

/// Asks the user's name (typed or spoken).
Future<void> askUserName(BuildContext context, AppState s) async {
  String l(String k) => tr(s.lang, k);
  final c = TextEditingController(text: s.userName);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l('yourName')),
      content: TextField(
        controller: c,
        autofocus: true,
        style: const TextStyle(fontSize: 20),
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: l('personHint'),
          suffixIcon: MicInField(onText: (t) => c.text = t),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l('save'))),
      ],
    ),
  );
  if (r != null) await s.setUserName(r);
}

/// Creates the backup file and opens the share sheet (Drive, WhatsApp,
/// Files). Used by Settings and by the reminder on the Today screen.
Future<void> runBackup(BuildContext context, AppState s, {String? fromText}) async {
  final messenger = ScaffoldMessenger.of(context);
  final password = await askBackupPassword(context, s);
  if (password == null) return; // cancelled
  try {
    final file = await s.createBackupFile(password: password, fromText: fromText);
    final result = await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/json')],
      subject: 'Homeroll backup ${ymd(s.now())}',
    ));
    // Advance the export timestamp only when the share target is confirmed.
    if (fromText == null && result.status == ShareResultStatus.success) {
      await s.markBackedUp();
    }
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr(s.lang, 'backupFailed'))));
  }
}

/// "Lock the backup with a password?" Returns the password, '' for no
/// password, or null if cancelled.
Future<String?> askBackupPassword(BuildContext context, AppState s) {
  String l(String k) => tr(s.lang, k);
  final c = TextEditingController();
  var show = false;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(l('lockBackupQ')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('lockBackupWhy'), style: const TextStyle(fontSize: 15, height: 1.5)),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              obscureText: !show,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: l('password'),
                suffixIcon: IconButton(
                  tooltip: l('showPassword'),
                  icon: Icon(show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => set(() => show = !show),
                ),
              ),
              onChanged: (_) => set(() {}),
            ),
            const SizedBox(height: 6),
            Text(l('lockBackupWarn'), style: TextStyle(fontSize: 13, color: AppColors.warn)),
          ],
        ),
        // One tidy column: the main choice first, then the others.
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 4,
        actions: [
          FilledButton(
            onPressed: c.text.trim().length < 4 ? null : () => Navigator.pop(ctx, c.text.trim()),
            child: Text(l('lockAndShare')),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(l('noPassword'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l('cancel'))),
        ],
      ),
    ),
  );
}

/// Asks the password of a locked backup. Null if cancelled.
Future<String?> askUnlockPassword(BuildContext context, AppState s, {bool wrong = false}) {
  String l(String k) => tr(s.lang, k);
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l('lockedBackupTitle')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wrong)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(l('wrongPassword'), style: TextStyle(color: AppColors.warn)),
            ),
          TextField(
            controller: c,
            obscureText: true,
            autofocus: true,
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(labelText: l('password')),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(l('open'))),
      ],
    ),
  );
}

/// Backup now (share sheet) and restore (file picker). No internet, no
/// sign-in: the user chooses where the file goes.
/// Turns the app lock on the safe way: only when the phone has a screen
/// lock, and after one unlock. Says why when it can't.
Future<void> turnOnAppLock(BuildContext context, AppState s) async {
  String l(String k) => tr(s.lang, k);
  final messenger = ScaffoldMessenger.of(context);
  if (!await AppLock.available()) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l('noPhoneLock'))));
    return;
  }
  if (!await AppLock.unlock(l('unlockReason'))) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l('lockNotOn'))));
    return;
  }
  await s.setLockEnabled(true);
}

/// "Restore from backup" on its own page (from the first screen of setup).
class RestoreScreen extends StatelessWidget {
  const RestoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(tr(s.lang, 'restoreBackup'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: const [BackupCard(restoreOnly: true)],
      ),
    );
  }
}

class BackupCard extends StatefulWidget {
  const BackupCard({super.key, this.restoreOnly = false});

  /// Setup on a new phone: only the restore choices.
  final bool restoreOnly;

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  bool _busy = false;

  String _autoDate(String lang, File f) {
    final m = RegExp(r'(\d{4}-\d{2}-\d{2})').firstMatch(f.path);
    final d = m == null ? null : DateTime.tryParse(m.group(1)!);
    if (d == null) return f.path.split('/').last;
    final date = '${d.day} ${monthNames[lang]![d.month - 1]} ${d.year}';
    return f.path.contains('before_restore') ? '$date · ${tr(lang, 'beforeRestore')}' : date;
  }

  String _dateText(String lang, DateTime d) =>
      '${d.day} ${monthNames[lang]![d.month - 1]} ${d.year}, '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _backup(AppState s) async {
    setState(() => _busy = true);
    await runBackup(context, s);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _restore(AppState s) async {
    try {
      final picked = await FilePicker.pickFile();
      if (picked == null) return;
      final text = await picked.xFile.readAsString();
      if (mounted) await _restoreText(s, text);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(s.lang, 'invalidBackup'))));
    }
  }

  /// Checks [text], asks, then replaces everything (used by the file picker
  /// and by the weekly automatic backups).
  Future<void> _restoreText(AppState s, String original) async {
    var text = original;
    String l(String k) => tr(s.lang, k);
    final messenger = ScaffoldMessenger.of(context);
    // A locked backup: ask the password (again if it was wrong).
    var wrong = false;
    while (isLockedBackup(text)) {
      if (!mounted) return;
      final pw = await askUnlockPassword(context, s, wrong: wrong);
      if (pw == null || !mounted) return;
      try {
        text = await unlockBackup(text, pw);
      } on WrongPasswordException {
        wrong = true;
      } catch (_) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l('invalidBackup'))));
        return;
      }
    }
    BackupData data;
    try {
      data = parseBackup(text);
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l('invalidBackup'))));
      return;
    }
    if (!mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l('restoreConfirmTitle')),
        content: Text(l('restoreConfirmBody')
            .replaceAll('{d}', _dateText(s.lang, data.exportedAt))
            .replaceAll('{v}', '${data.vendors.length}')
            .replaceAll('{e}', '${data.entries.length}')
            .replaceAll('{p}', '${data.payments.length}')
            .replaceAll('{x}',
                '${(data.expenses?.length ?? 0) + (data.groceries?.length ?? 0)}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warn),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l('replace'))),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _busy = true);
    try {
      await s.restore(data);
      // From setup: the app now opens with the restored data.
      if (widget.restoreOnly && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(tr(s.lang, 'restoreDone'))));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l('restoreFailed'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final last = s.lastBackup;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.restoreOnly) ...[
            // No saved copy yet, but a weekly one on this phone: say so, and
            // that it is lost with the phone.
            FutureBuilder<List<File>>(
              future: s.autoBackups(),
              builder: (context, snap) {
                final files = snap.data ?? const <File>[];
                final autoOnly = last == null && files.isNotEmpty;
                return Row(
                  children: [
                    Icon(last == null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
                        color: last == null ? AppColors.warn : AppColors.success),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        last != null
                            ? l('lastBackup').replaceAll('{d}', _dateText(s.lang, last))
                            : autoOnly
                                ? l('autoOnlyBackup').replaceAll('{d}', _autoDate(s.lang, files.first))
                                : l('neverBackedUp'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            Text(l('backupHint'), style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _busy ? null : () => _backup(s),
              icon: const Icon(Icons.backup_outlined),
              label: Text(l('backupNow')),
            ),
            const SizedBox(height: 10),
            ] else ...[
              Text(l('restoreSetupHint'), style: TextStyle(fontSize: 14, color: AppColors.muted)),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _restore(s),
              icon: const Icon(Icons.restore),
              label: Text(l('restoreBackup')),
            ),
            const SizedBox(height: 6),
            // Weekly automatic backups kept inside the app.
            FutureBuilder<List<File>>(
              future: s.autoBackups(),
              builder: (context, snap) {
                final files = snap.data ?? const <File>[];
                return ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: Icon(Icons.history, color: AppColors.primary),
                  title:
                      Text(l('autoBackups'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(l('autoBackupsSub')),
                  children: [
                    if (files.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(l('autoBackupsNone'), style: TextStyle(color: AppColors.muted)),
                      ),
                    for (final f in files)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_autoDate(s.lang, f)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: l('share'),
                              icon: const Icon(Icons.share_outlined),
                              onPressed: () async {
                                final text = await f.readAsString();
                                if (context.mounted) await runBackup(context, s, fromText: text);
                              },
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () async => _restoreText(s, await f.readAsString()),
                              child: Text(l('restoreThis')),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
