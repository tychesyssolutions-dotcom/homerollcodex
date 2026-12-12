import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attention.dart';
import 'backup.dart';
import 'billing.dart';
import 'app_lock.dart' show setScreenPrivacy;
import 'backup_crypto.dart';
import 'contacts.dart';
import 'vault.dart';
import 'expenses.dart';
import 'grocery.dart';
import 'share_dir.dart';
import 'nudges.dart';
import 'strings.dart' show monthNames, shortDate, tr;
import 'bulk.dart';
import 'db.dart';
import 'models.dart';
import 'reminder.dart';
import 'theme.dart' show rupees, workPicture;
import 'voice.dart';
import 'widget_sync.dart';
import 'whatif.dart';

class _MonthData {
  List<DayEntry> entries;
  List<Payment> payments;
  _MonthData(this.entries, this.payments);
}

/// App-wide state: settings, helpers and the loaded months.
class AppState extends ChangeNotifier {
  AppState(this._db, this._prefs)
      : lang = _prefs.getString('lang') ?? 'en',
        onboarded = _prefs.getBool('onboarded') ?? false,
        reminderOn = _prefs.getBool('reminderOn') ?? false,
        largeText = _prefs.getBool('largeText') ?? false,
        lastBackup = DateTime.tryParse(_prefs.getString('lastBackup') ?? ''),
        wholeRupees = _prefs.getBool('wholeRupees') ?? true,
        lockEnabled = _prefs.getBool('lockEnabled') ?? false,
        reminderHour = _prefs.getInt('reminderHour') ?? 20,
        reminderMinute = _prefs.getInt('reminderMinute') ?? 30;

  final AppDb _db;
  final SharedPreferences _prefs;

  String lang;
  bool onboarded;
  bool reminderOn;
  bool largeText;
  DateTime? lastBackup;

  /// Round bills to whole rupees (on by default: households pay ₹4,833,
  /// not ₹4,833.33).
  bool wholeRupees;

  /// Simple version (big cards, 3 tabs) or Full version. Chosen at setup;
  /// people who used the app before this choice existed stay on Full.
  bool get simpleMode => _prefs.getBool('simpleMode') ?? false;

  Future<void> setSimpleMode(bool on) async {
    await _prefs.setBool('simpleMode', on);
    notifyListeners();
  }

  // ---- Voice ----

  /// The app reads confirmations aloud (and screens when 🔊 is tapped).
  /// On by default in Simple, off in Full.
  bool get voiceOut => _prefs.getBool('voiceOut') ?? simpleMode;

  /// The 🎤 "speak to tell" button. Same defaults as [voiceOut].
  bool get voiceIn => _prefs.getBool('voiceIn') ?? simpleMode;

  /// The user agreed that speech goes through the phone's speech service.
  bool get micConsent => _prefs.getBool('micConsent') ?? false;

  Future<void> setVoiceOut(bool on) async {
    await _prefs.setBool('voiceOut', on);
    if (!on) await Voice.stopSpeaking();
    notifyListeners();
  }

  Future<void> setVoiceIn(bool on) async {
    await _prefs.setBool('voiceIn', on);
    notifyListeners();
  }

  Future<void> setMicConsent() async {
    await _prefs.setBool('micConsent', true);
  }

  /// Reads [text] aloud if "read aloud" is on.
  Future<void> say(String text) async {
    if (voiceOut) await Voice.say(text, lang);
  }

  /// The user's own name, for the greeting ("శుభోదయం, లక్ష్మి").
  /// The household's name on shared month bills ("Sharma family"), or ''.
  String get homeName => _prefs.getString('homeName') ?? '';
  Future<void> setHomeName(String n) async {
    final t = n.trim();
    await _prefs.setString('homeName', t.length > 60 ? t.substring(0, 60) : t);
    notifyListeners();
  }

  String get userName => _prefs.getString('userName') ?? '';
  Future<void> setUserName(String n) async {
    await _prefs.setString('userName', n.trim());
    notifyListeners();
  }

  bool get askNameOnToday =>
      userName.isEmpty && !(_prefs.getBool('nameNudgeOff') ?? false);
  Future<void> hideNameNudge() async {
    await _prefs.setBool('nameNudgeOff', true);
    notifyListeners();
  }

  /// Greeting for the time of day, with the user's name if known.
  /// "Good morning" alone (the name is shown in colour next to it).
  String greetingOnly() {
    final h = now().hour;
    return tr(lang, h < 12 ? 'gMorning' : h < 17 ? 'gAfternoon' : 'gEvening');
  }

  String greetingText() {
    final h = now().hour;
    final g = tr(lang, h < 12 ? 'gMorning' : h < 17 ? 'gAfternoon' : 'gEvening');
    return userName.isEmpty ? g : '$g, $userName';
  }

  /// Says the greeting once a day (when read-aloud is on).
  Future<void> greetOncePerDay() async {
    final today = ymd(now());
    if (!voiceOut || _prefs.getString('lastGreet') == today) return;
    await _prefs.setString('lastGreet', today);
    await say(greetingText());
  }

  /// Says what was marked, with the person's name when there is one:
  /// "సురేష్ వచ్చారు", "పనిమనిషి రాలేదు".
  Future<void> sayDay(Vendor v, DayStatus st) {
    final who = v.whoIn(lang);
    final what = tr(lang, switch (st) {
      DayStatus.came => 'came',
      DayStatus.halfDay => 'halfDay',
      DayStatus.paidLeave || DayStatus.holiday => 'holiday',
      DayStatus.unpaidLeave => 'unpaidLeave',
      _ => v.kind == VendorKind.staff ? 'absent' : 'skip',
    });
    return say('$who $what');
  }

  /// App lock with the phone's fingerprint / face / screen lock.
  bool lockEnabled;

  Future<void> setLockEnabled(bool on) async {
    lockEnabled = on;
    await _prefs.setBool('lockEnabled', on);
    await setScreenPrivacy(on);
    notifyListeners();
  }

  // ---- Backup reminder ----

  DateTime? get _firstUse => DateTime.tryParse(_prefs.getString('firstUse') ?? '');

  /// Show "time to back up" on Today: 14 days since the last backup (or since
  /// first use), and the app actually has helpers to lose.
  bool get backupNudge =>
      vendors.isNotEmpty &&
      shouldNudgeBackup(
        today: now(),
        lastBackup: lastBackup,
        firstUse: _firstUse,
        snoozedUntil: DateTime.tryParse(_prefs.getString('backupSnooze') ?? ''),
      );

  /// Days since the last backup, or null if there never was one.
  int? get daysSinceBackup =>
      lastBackup == null ? null : now().difference(lastBackup!).inDays;

  /// "Later": hide the reminder for a week.
  Future<void> snoozeBackup() async {
    await _prefs.setString(
        'backupSnooze', now().add(const Duration(days: 7)).toIso8601String());
    notifyListeners();
  }

  /// An amount as shown: whole rupees or paise, per the setting.
  double money(double v) => wholeRupees ? v.roundToDouble() : roundRupees(v);

  Future<void> setWholeRupees(bool on) async {
    wholeRupees = on;
    await _prefs.setBool('wholeRupees', on);
    notifyListeners();
  }
  int reminderHour;
  int reminderMinute;
  List<Vendor> vendors = [];

  final Map<String, _MonthData> _months = {};
  final Map<int, List<DayEntry>> _dhobiAll = {};

  /// Clock, replaceable in tests.
  DateTime Function() now = DateTime.now;

  /// Loads what's saved: the start of [load], without reminders and
  /// backups (tests open old databases with it).
  static Future<AppState> openWith(AppDb db, SharedPreferences prefs,
      {DateTime Function()? now}) async {
    final s = AppState(db, prefs);
    if (now != null) s.now = now;
    await s._reloadVendors();
    await s.ensureMonth(s.now());
    return s;
  }

  static Future<AppState> load() async {
    final db = await AppDb.open();
    final prefs = await SharedPreferences.getInstance();
    final s = await openWith(db, prefs);
    // Re-schedule on every launch so the text follows the current language.
    // Re-schedule on every launch so the text follows the current language
    // and the time follows the current timezone.
    if (s.onboarded) s._syncReminder();
    s.autoBackupIfDue(); // weekly, in the background
    unawaited(s.purgeOldBin());
    if (s.lockEnabled) setScreenPrivacy(true);
    if (s._prefs.getString('firstUse') == null) {
      await s._prefs.setString('firstUse', s.now().toIso8601String());
    }
    s.refreshWidget();
    return s;
  }

  // ---- Today screen requests (reminder tap) ----

  /// Bumped when something asks to show the Today screen; HomeShell listens.
  final openToday = ValueNotifier<int>(0);
  void showToday() => openToday.value++;

  /// The widget's 🎤 button: open the daily check-in.
  final openCheckIn = ValueNotifier<int>(0);
  void showCheckIn() => openCheckIn.value++;

  // ---- Home-screen widget ----

  Timer? _widgetTimer;

  /// Every change in the app ends in notifyListeners, so the widget is
  /// refreshed from here (debounced: one refresh after a burst of changes).
  @override
  void notifyListeners() {
    super.notifyListeners();
    _widgetTimer?.cancel();
    _widgetTimer = Timer(const Duration(milliseconds: 600), refreshWidget);
  }

  Future<void> refreshWidget() async {
    if (!Platform.isAndroid) return;
    try {
      await refreshHomeWidget(_db,
          lang: lang,
          now: now(),
          wholeRupees: wholeRupees,
          hideAmounts: lockEnabled);
    } catch (e) {
      debugPrint('Widget refresh failed: $e');
    }
  }

  /// The widget writes to the database from the background, so cached
  /// months are reloaded whenever the app comes back to the front. The
  /// reminder is re-armed too, in case the timezone changed.
  Future<void> reloadFromDb() async {
    // Reload every month a screen may be showing, not only the current one.
    for (final key in _months.keys.toList()) {
      await _refreshMonth(key);
    }
    await _reloadVendors();
    await ensureMonth(now()); // the date may have moved on
    if (onboarded) await _syncReminder();
    autoBackupIfDue();
    notifyListeners();
  }

  // ---- Daily reminder ----

  Future<void> _syncReminder() async {
    try {
      if (reminderOn) {
        await Reminder.schedule(
            hour: reminderHour, minute: reminderMinute, lang: lang);
      } else {
        await Reminder.cancel();
      }
    } catch (e) {
      debugPrint('Reminder sync failed: $e');
    }
    await syncAlerts();
  }

  // ---- Bill and pay-day reminders ----

  bool get alertsBlocked => _prefs.getBool('alertsBlocked') ?? false;
  bool get billAlerts => _prefs.getBool('billAlerts') ?? true;
  bool get payAlerts => _prefs.getBool('payAlerts') ?? true;
  /// The hour bill, card, pay-day and My home reminders go off (9 AM by default).
  int get alertHour => _prefs.getInt('alertHour') ?? 9;
  Future<void> setAlertHour(int h) async {
    await _prefs.setInt('alertHour', h);
    notifyListeners();
    await syncAlerts();
  }

  bool get homeAlerts => _prefs.getBool('homeAlerts') ?? true;

  Future<void> setHomeAlerts(bool on) async {
    await _prefs.setBool('homeAlerts', on);
    notifyListeners();
    await syncAlerts(ask: on);
  }

  Future<void> setBillAlerts(bool on) async {
    await _prefs.setBool('billAlerts', on);
    notifyListeners();
    await syncAlerts(ask: on);
  }

  Future<void> setPayAlerts(bool on) async {
    await _prefs.setBool('payAlerts', on);
    notifyListeners();
    await syncAlerts(ask: on);
  }

  /// The reminders to schedule now: bills the day before (9 AM) and each
  /// monthly helper's pay day (9 AM).
  List<Alert> alertsNow() {
    final t = now();
    String l(String k) => tr(lang, k);
    final out = <Alert>[];
    if (billAlerts) {
      // Same kind, same day: one notification naming each ("Tomorrow: 3
      // electricity bills · Home ₹1,200 · Shop ₹1,450"), not three alike.
      final groups = <String, List<(RecurringBill, DateTime, DateTime)>>{};
      for (final b in bills) {
        // Nothing to do; cards have their own reminders below.
        if (b.id == null || b.writesItself || b.isCard || b.isCardEmi || loanDone(b)) continue;
        final due = b.nextDue(t);
        final at = billAlertTime(due, t, hour: alertHour);
        if (at == null) continue;
        groups.putIfAbsent('${b.category} ${ymd(due)}', () => []).add((b, due, at));
      }
      for (final g in groups.values) {
        final (b, due, at) = g.first;
        final tomorrow = at.day != due.day;
        final c = expenseCat(b.category);
        if (g.length == 1) {
          out.add(Alert(
            billAlertId(b.id!),
            at,
            l(tomorrow ? 'alertBillTomorrow' : 'alertBillToday')
                .replaceAll('{e}', c.emoji)
                .replaceAll('{name}', b.fullTitle(lang)),
            b.amount > 0
                ? l('alertBillBody').replaceAll('{x}', rupees(b.amount))
                : l('alertBillBodyNoAmount'),
          ));
          continue;
        }
        out.add(Alert(
          billAlertId(b.id!),
          at,
          l(tomorrow ? 'alertBillsTomorrow' : 'alertBillsToday')
              .replaceAll('{e}', c.emoji)
              .replaceAll('{n}', '${g.length}')
              .replaceAll('{c}', c.name(lang)),
          [
            for (final (x, _, _) in g)
              x.amount > 0 ? '${x.title(lang)} ${rupees(x.amount)}' : x.title(lang),
          ].join(' · '),
        ));
      }
    }
    if (billAlerts) {
      // Cards: "Bill is out" on the bill date (until noted), then "Pay by"
      // the day before and on the day, until paid in full.
      for (final b in cards) {
        if (b.id == null) continue;
        final c = cardNow(b);
        if (c.state == CardState.paid) continue;
        if (c.state == CardState.waiting || c.state == CardState.noteAmount) {
          final st = c.state == CardState.waiting ? c.stmt : null;
          final at = st == null
              ? null
              : DateTime(st.year, st.month, st.day, alertHour);
          if (at != null && at.isAfter(t)) {
            out.add(Alert(cardAlertId(b.id!, 0), at,
                l('alertCardOut').replaceAll('{name}', b.cardTitle), l('alertCardOutBody')));
          }
        }
        // 3 days before, the day before and on the day, all at 9: each is
        // set now, so they come even if the app isn't opened in between.
        for (final (k, days, key) in [
          (2, 3, 'alertCardIn3'),
          (1, 1, 'alertCardTomorrow'),
          (3, 0, 'alertCardToday'),
        ]) {
          final at = DateTime(c.due.year, c.due.month, c.due.day - days, alertHour);
          if (!at.isAfter(t)) continue;
          out.add(Alert(
            cardAlertId(b.id!, k),
            at,
            l(key).replaceAll('{name}', b.cardTitle),
            c.state == CardState.due
                ? l('alertCardBody').replaceAll('{x}', rupees(c.left)).replaceAll('{m}', rupees(b.minDue))
                : l('alertCardOutBody'),
          ));
        }
      }
    }
    if (payAlerts) {
      for (final v in vendors) {
        if (v.id == null || !paidMonthly(v, t)) continue;
        if (priceOn(v, t) <= 0) continue;
        out.add(Alert(
          payAlertId(v.id!),
          payAlertTime(v, t, hour: alertHour),
          l('alertPayTitle')
              .replaceAll('{e}', workPicture(v.presetKey, v.kind))
              .replaceAll('{name}', v.fullName(lang)),
          l('alertPayBody'),
        ));
      }
    }
    for (final x in todos) {
      if (x.done || x.minutes < 0 || x.day == null || x.id == null) continue;
      final d = x.day!;
      final at = DateTime(d.year, d.month, d.day, x.minutes ~/ 60, x.minutes % 60);
      if (at.isAfter(t)) {
        out.add(Alert(20000 + x.id! % 5000, at, '✓ ${x.title}', l('todoAlertBody')));
      }
    }
    if (homeAlerts) {
      // 9 AM on [d]; when that has passed but [end] has not, the next 9 AM
      // (added late, inside the warning window: remind now, not never).
      DateTime? at9(DateTime d, {DateTime? end}) {
        final x = DateTime(d.year, d.month, d.day, alertHour);
        if (x.isAfter(t)) return x;
        if (end == null || DateTime(end.year, end.month, end.day).isBefore(DateTime(t.year, t.month, t.day))) {
          return null;
        }
        final today9 = DateTime(t.year, t.month, t.day, alertHour);
        return today9.isAfter(t) ? today9 : today9.add(const Duration(days: 1));
      }
      for (final a in appliances) {
        if (a.id == null) continue;
        final due = a.nextService();
        if (due != null) {
          final at = billAlertTime(due, t, hour: alertHour);
          if (at != null) {
            out.add(Alert(9000 + a.id! % 3000, at,
                l('alertService').replaceAll('{e}', a.emoji).replaceAll('{name}', a.name),
                l('alertServiceBody')));
          }
        }
        final w = DateTime.tryParse(a.warrantyUntil);
        final wAt = w == null ? null : at9(DateTime(w.year, w.month, w.day - 30), end: w);
        if (wAt != null) {
          out.add(Alert(12000 + a.id! % 3000, wAt,
              l('alertWarranty')
                  .replaceAll('{e}', a.emoji)
                  .replaceAll('{name}', a.name)
                  .replaceAll('{d}', shortDate(lang, w!)),
              l('alertWarrantyBody')));
        }
      }
      for (final d in documents) {
        final r = DateTime.tryParse(d.renewDate);
        final at = r == null || d.id == null ? null : at9(DateTime(r.year, r.month, r.day - 14), end: r);
        if (at != null) {
          out.add(Alert(15000 + d.id! % 3000, at,
              l('alertRenew').replaceAll('{e}', d.emoji).replaceAll('{name}', d.title),
              l('alertRenewBody').replaceAll('{d}', shortDate(lang, r!))));
        }
      }
    }
    return out;
  }

  /// Set by the home screen: shows "Want a nudge…?" and returns true if the
  /// user wants reminders. Null (tests, no screen yet) asks directly.
  Future<bool> Function()? explainReminders;

  /// Replaces the scheduled bill and pay-day reminders. The first time
  /// there is something to remind about (or when [ask]), asks for
  /// permission to show notifications.
  Future<void> syncAlerts({bool ask = false}) async {
    if (!onboarded) return;
    try {
      final alerts = alertsNow();
      if (alerts.isNotEmpty && (ask || !(_prefs.getBool('alertPermAsked') ?? false))) {
        // On a phone, wait for the home screen's explainer before asking
        // (it calls this again once it is ready). Tests ask directly.
        if (!ask && explainReminders == null && !Platform.environment.containsKey('FLUTTER_TEST')) {
          return;
        }
        await _prefs.setBool('alertPermAsked', true);
        // Not asked by the user: first explain what reminders are for, and
        // only show the system prompt if they say yes.
        if (!ask && explainReminders != null && !await explainReminders!()) return;
        final granted = await Reminder.requestPermission();
        await _prefs.setBool('alertsBlocked', !granted);
        notifyListeners();
        if (!granted) return;
      } else if (_prefs.getBool('alertPermAsked') == true) {
        final enabled = await Reminder.permissionEnabled();
        if (enabled != null && alertsBlocked == enabled) {
          await _prefs.setBool('alertsBlocked', !enabled);
          notifyListeners();
        }
        if (enabled == false) return;
      }
      final old = [
        for (final x in _prefs.getStringList('alertIds') ?? const <String>[]) int.parse(x)
      ];
      final ids = await Reminder.scheduleAlerts(alerts, old, lang);
      await _prefs.setStringList('alertIds', [for (final i in ids) '$i']);
    } catch (e) {
      debugPrint('Alerts sync failed: $e');
    }
  }

  /// Turns the reminder on or off. Turning it on asks for permission;
  /// returns false if the user denied it.
  Future<bool> setReminderOn(bool on) async {
    var granted = true;
    // Permission is asked only here, when the user switches it on.
    if (on) granted = await Reminder.requestPermission();
    reminderOn = on && granted;
    await _prefs.setBool('reminderOn', reminderOn);
    notifyListeners();
    await _syncReminder();
    return granted;
  }

  Future<void> setReminderTime(int hour, int minute) async {
    reminderHour = hour;
    reminderMinute = minute;
    await _prefs.setInt('reminderHour', hour);
    await _prefs.setInt('reminderMinute', minute);
    notifyListeners();
    await _syncReminder();
  }

  /// False for a helper whose first day is still to come.
  bool hasStarted(Vendor v) => !DateTime.parse(v.startDate).isAfter(now());

  /// Helpers who still come (not stopped, not past their last day).
  List<Vendor> get activeVendors =>
      vendors.where((v) => v.active && v.worksOn(now())).toList();

  // ---- Backup ----

  /// Writes all data to a JSON file in the app's temp folder, ready to share.
  Future<String> _backupText(DateTime t) {
    final prefs = <String, Object>{
      for (final k in backupPrefKeys.keys)
        if (_prefs.get(k) != null) k: _prefs.get(k)!,
    };
    return exportBackup(_db, lang: lang, now: t, prefs: prefs);
  }

  // ---- Weekly automatic backup ----
  // Saved inside the app (Android's own backup carries these to the user's
  // Google account too). The newest 5 are kept.

  Future<Directory> _autoDir() async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/auto_backups');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Automatic backups, newest first.
  Future<List<File>> autoBackups() async {
    final files = (await _autoDir()).listSync().whereType<File>()
        .where((f) => f.path.endsWith('.json')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// Anything worth backing up (not only helpers: some families only keep
  /// expenses, bills or groceries).
  bool get hasAnyData =>
      vendors.isNotEmpty ||
      expenses.isNotEmpty ||
      bills.isNotEmpty ||
      groceries.isNotEmpty ||
      contacts.isNotEmpty ||
      todos.isNotEmpty ||
      appliances.isNotEmpty ||
      documents.isNotEmpty;

  /// Before a restore replaces everything: today's data kept among the
  /// automatic backups, so a wrong file can be undone. Never throws.
  Future<void> _saveBeforeRestore() async {
    try {
      if (!hasAnyData) return;
      final t = now();
      final dir = await _autoDir();
      await File('${dir.path}/ghar_hisab_auto_${ymd(t)}_before_restore.json')
          .writeAsString(await _backupText(t), flush: true);
    } catch (e) {
      debugPrint('copy before restore failed: $e');
    }
  }

  /// Makes this week's backup if one is due. Never throws.
  Future<void> autoBackupIfDue() async {
    try {
      if (!onboarded || !hasAnyData) return;
      final last = DateTime.tryParse(_prefs.getString('lastAutoBackup') ?? '');
      final t = now();
      if (!autoBackupDue(last, t)) return;
      final dir = await _autoDir();
      final f = File('${dir.path}/ghar_hisab_auto_${ymd(t)}.json');
      await f.writeAsString(await _backupText(t), flush: true);
      await _prefs.setString('lastAutoBackup', t.toIso8601String());
      final names = (await autoBackups()).map((f) => f.path).toList();
      for (final old in autoBackupsToDelete(names)) {
        await File(old).delete();
      }
      notifyListeners();
    } catch (e) {
      debugPrint('auto backup failed: $e');
    }
  }

  /// The backup file to share; locked with [password] when one is given.
  /// Kept in a "share" folder that is emptied each time, so old copies
  /// don't pile up.
  Future<File> createBackupFile({String password = '', String? fromText}) async {
    final t = now();
    var text = fromText ?? await _backupText(t);
    if (password.isNotEmpty) text = await lockBackup(text, password);
    final file = File('${(await shareDir()).path}/homeroll_backup_${ymd(t)}'
        '${password.isNotEmpty ? '_locked' : ''}.json');
    await file.writeAsString(text, flush: true);
    return file;
  }

  Future<void> markBackedUp() async {
    lastBackup = now();
    await _prefs.setString('lastBackup', lastBackup!.toIso8601String());
    notifyListeners();
  }

  /// Replaces all data with [data]. The database write is one transaction:
  /// if it throws, nothing changed and the caller shows an error.
  Future<void> restore(BackupData data) async {
    await _saveBeforeRestore();
    await restoreBackup(_db, data);
    for (final e in data.prefs.entries) {
      final v = e.value;
      if (v is String) await _prefs.setString(e.key, v);
      if (v is bool) await _prefs.setBool(e.key, v);
      if (v is int) await _prefs.setInt(e.key, v);
      if (v is double) await _prefs.setDouble(e.key, v);
    }
    largeText = _prefs.getBool('largeText') ?? largeText;
    wholeRupees = _prefs.getBool('wholeRupees') ?? wholeRupees;
    reminderOn = _prefs.getBool('reminderOn') ?? reminderOn;
    reminderHour = _prefs.getInt('reminderHour') ?? reminderHour;
    reminderMinute = _prefs.getInt('reminderMinute') ?? reminderMinute;
    lang = data.lang;
    await _prefs.setString('lang', lang);
    onboarded = true;
    await _prefs.setBool('onboarded', true);
    _months.clear();
    await _reloadVendors();
    await ensureMonth(now());
    notifyListeners();
    await _syncReminder();
  }

  // ---- Settings ----

  /// Monthly household budget for helpers and groceries (0 = none).
  double get monthlyBudget => _prefs.getDouble('monthlyBudget') ?? 0;
  Future<void> setMonthlyBudget(double v) async {
    await _prefs.setDouble('monthlyBudget', v);
    notifyListeners();
  }

  /// 'system' (follow the phone), 'light' or 'dark'.
  String get themeMode => _prefs.getString('themeMode') ?? 'light'; // light unless chosen
  Future<void> setThemeMode(String m) async {
    await _prefs.setString('themeMode', m);
    notifyListeners();
  }

  Future<void> setLargeText(bool on) async {
    largeText = on;
    await _prefs.setBool('largeText', on);
    notifyListeners();
  }

  Future<void> setLang(String code) async {
    lang = code;
    await _prefs.setString('lang', code);
    notifyListeners();
    if (onboarded) await _syncReminder();
  }

  Future<void> finishOnboarding(List<Vendor> presets) async {
    for (final v in presets) {
      await _db.insertVendor(v);
    }
    onboarded = true;
    await _prefs.setBool('onboarded', true);
    await _reloadVendors();
    notifyListeners();
  }

  // ---- Smart nudges ----

  /// The festival-bonus day the user chose (e.g. Diwali), or null.
  DateTime? get bonusDate => DateTime.tryParse(_prefs.getString('bonusDate') ?? '');
  Future<void> setBonusDate(DateTime? d) async {
    if (d == null) {
      await _prefs.remove('bonusDate');
    } else {
      await _prefs.setString('bonusDate', ymd(d));
    }
    notifyListeners();
  }

  /// A day's status as the bills count it; null before they started.
  DayStatus? statusOn(Vendor v, DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    for (final x in daysFor(v, periodMonthOf(v, d))) {
      if (x.date == d) return x.status;
    }
    return null;
  }

  Set<String> get _dismissedNudges =>
      (_prefs.getStringList('dismissedNudges') ?? const []).toSet();

  Future<void> dismissNudge(String id) async {
    final all = [..._dismissedNudges, id];
    // Keep the list short: the newest 100 are plenty.
    await _prefs.setStringList(
        'dismissedNudges', all.length > 100 ? all.sublist(all.length - 100) : all);
    notifyListeners();
  }

  /// Useful things to tell the user today, not yet dismissed.
  List<Nudge> get nudges {
    final t = now();
    final given = <int>{
      for (final m in _months.values)
        for (final p in m.payments)
          if (p.kind == PaymentKind.extra && p.date.startsWith('${t.year}')) p.vendorId,
    };
    final hidden = _dismissedNudges;
    final moved = movedRepeats;
    return [
      if (moved.isNotEmpty) _movedNote(moved),
      ..._nameBillsNotes(),
      ...computeNudges(NudgeInput(
      lang: lang,
      today: t,
      vendors: vendors,
      statusOn: statusOn,
      bill: currentBill,
      groceries: groceries,
      bonusDate: bonusDate,
      bonusGiven: given,
    )),
    ].where((n) => !hidden.contains(n.id)).toList();
  }

  /// "You have 2 Electricity bills. Name them so you can tell them apart."
  /// For bills of one kind that look alike (no name, or the same name).
  List<Nudge> _nameBillsNotes() {
    final byCat = <String, List<RecurringBill>>{};
    for (final b in bills) {
      // Cards and card EMIs already differ by bank and last 4 digits.
      if (b.isCard || b.isCardEmi) continue;
      byCat.putIfAbsent(b.category, () => []).add(b);
    }
    return [
      for (final e in byCat.entries)
        if (e.value.length > 1 &&
            {for (final b in e.value) _billKey(b)}.length < e.value.length)
          Nudge(
              'name-bills-${e.key}-${e.value.length}',
              '🏷️',
              tr(lang, 'nameBillsNudge')
                  .replaceAll('{n}', '${e.value.length}')
                  .replaceAll('{c}', expenseCat(e.key).name(lang)),
              NudgeAction.nameBills),
    ];
  }

  /// What tells two bills of a kind apart: a loan's kind and lender count
  /// (a car loan and a home loan need no other name).
  String _billKey(RecurringBill b) => b.isLoan
      ? '${b.loanKind}|${b.bank.trim().toLowerCase()}|${b.name.trim().toLowerCase()}'
      : b.name.trim().toLowerCase();

  /// "Your monthly payments are now bills that write themselves: Rent
  /// ₹15,000. Rent was in two places; kept the bill only."
  Nudge _movedNote(List<Map<String, dynamic>> moved) {
    String l(String k) => tr(lang, k);
    String item(Map<String, dynamic> m) =>
        '${m['emoji']} ${m['name']} ${rupees((m['amount'] as num).toDouble())}';
    final now = [for (final m in moved) if (m['twice'] != true) item(m)];
    final twice = [for (final m in moved) if (m['twice'] == true) '${m['name']}'];
    final text = [
      if (now.isNotEmpty) l('movedRepeats').replaceAll('{list}', now.join(', ')),
      if (twice.isNotEmpty) l('movedTwice').replaceAll('{list}', twice.join(', ')),
    ].join(' ');
    return Nudge('moved-repeats-${moved.length}', '🔁', text, NudgeAction.openBills);
  }

  // ---- Expenses and monthly bills ----

  /// Everything spent outside helpers and groceries, newest first.
  List<Expense> expenses = [];
  List<RecurringBill> bills = [];

  Future<void> saveExpense(Expense e) async {
    final stored = await _db.expenses();
    final old = stored.where((x) => x.id == e.id).firstOrNull;
    final bill = bills.where((b) => b.id == e.billId && e.billId != null).firstOrNull;
    if (old != null && bill != null) {
      final updated = RecurringBill.fromMap(bill.toMap());
      e.category = bill.isCard ? (bill.counts ? 'card' : cardRepay) : bill.category;
      final targetDue = _expenseDue(updated, old);
      e.billDue = targetDue;
      final priorTotal = old.billTotal > 0 ? old.billTotal : bill.partTotal > 0
          ? bill.partTotal : stored.where((x) => x.billId == bill.id &&
              _sameBillCycle(updated, x, targetDue))
              .fold(0.0, (sum, x) => sum + x.amount);
      old.billDue = targetDue;
      old.billTotal = priorTotal;
      e.billTotal = priorTotal;
      // A refill moved later than it was: judge it by its new date, so a
      // payment moved past the last one becomes the last one.
      if (updated.everyDays > 0 && e.date.compareTo(old.date) > 0) old.date = e.date;
      _reconcilePayment(updated, old, [for (final row in stored) if (row.id != e.id) row, e]);
      await _db.recordBillPayment(updated, e);
      bills = await _db.bills();
      unawaited(syncAlerts());
    } else {
      e.id = await _db.saveExpense(e);
    }
    expenses = await _db.expenses();
    notifyListeners();
    unawaited(_checkBudget(e.category));
  }

  /// Moves [e] to the bin (Deleted items). Returns the bin item's id, for
  /// Undo.
  Future<int> deleteExpense(Expense e) async {
    if (e.billId != null) {
      final bill = bills.where((b) => b.id == e.billId).firstOrNull;
      if (bill != null) {
        if (e.billDue.isEmpty) e.billDue = _expenseDue(bill, e);
        if (e.billTotal == 0) {
          e.billTotal = bill.partTotal > 0 ? bill.partTotal
              : expenses.where((x) => x.billId == e.billId &&
                  _sameBillCycle(bill, x, e.billDue))
                  .fold(0.0, (sum, x) => sum + x.amount);
        }
      }
    }
    final source = bills.where((b) => b.id != null && b.id == e.billId).firstOrNull;
    final updated = source == null ? null : RecurringBill.fromMap(source.toMap());
    if (updated != null) {
      _reconcilePayment(updated, e, expenses.where((x) => x.id != e.id).toList());
    }
    final c = expenseCat(e.category);
    final binId = await _db.trashRows(
        'expense', '${c.emoji} ${c.name(lang)} ${rupees(e.amount)}',
        [('expenses', 'id = ?', [e.id])], at: now(),
        updatedBill: updated, expenseSnapshot: e);
    expenses = await _db.expenses();
    bills = await _db.bills();
    unawaited(syncAlerts());
    notifyListeners();
    return binId;
  }

  String _expenseDue(RecurringBill bill, Expense e) {
    if (e.billDue.isNotEmpty) return e.billDue;
    if (bill.everyDays > 0) return e.date;
    return bill.coveredDueForDate(e.date);
  }

  bool _sameBillCycle(RecurringBill bill, Expense e, String target) {
    if (e.billDue.isNotEmpty) return e.billDue == target;
    if (bill.everyDays > 0) {
      final a = DateTime.tryParse(e.date);
      final b = DateTime.tryParse(target);
      if (a == null || b == null) return e.date.substring(0, 7) == target.substring(0, 7);
      final gap = (bill.everyDays / 2).floor().clamp(1, 15);
      return a.difference(b).inDays.abs() <= gap;
    }
    return bill.coveredDueForDate(e.date) == target;
  }

  void _reconcilePayment(RecurringBill bill, Expense affected, List<Expense> all) {
    final target = _expenseDue(bill, affected);
    final settled = bill.paidDue.isNotEmpty
        ? bill.paidDue
        : (bill.lastPaid.isNotEmpty ? bill.coveredDueForDate(bill.lastPaid) : '');
    // Earlier statement corrections must not reopen a later settled statement.
    if (bill.everyDays == 0 && settled.isNotEmpty && target.compareTo(settled) < 0) return;
    // A card with a newer statement: that statement carries on from the
    // older one, so a change to an older payment leaves it as it is.
    if (bill.isCard && bill.stmtDate.isNotEmpty &&
        target.compareTo(ymd(bill.dueAfter(DateTime.parse(bill.stmtDate)))) < 0) {
      return;
    }
    // An earlier refill must not reopen a later one; a part of the refill
    // paid last (₹500 then ₹400) does.
    if (bill.everyDays > 0 &&
        bill.lastPaid.isNotEmpty &&
        affected.date.compareTo(bill.lastPaid) < 0 &&
        !all.any((e) => e.billId == bill.id &&
            e.date == bill.lastPaid &&
            _sameBillCycle(bill, e, target))) {
      return;
    }
    final linked = all.where((e) => e.billId == bill.id).toList();
    bool inCycle(Expense e) => _sameBillCycle(bill, e, target);
    final cycle = linked.where(inCycle).toList();
    final paid = cycle.fold(0.0, (sum, e) => sum + e.amount);
    final total = affected.billTotal > 0 ? affected.billTotal
        : bill.partTotal > 0 ? bill.partTotal : bill.isCard ? bill.stmtTotal : bill.amount;
    if (paid >= total - 0.005 && total > 0) {
      final dates = cycle.map((e) => e.date).toList()..sort();
      bill.lastPaid = dates.last;
      bill.paidDue = bill.everyDays > 0 ? '' : target;
      bill.partTotal = 0;
    } else {
      final previous = linked
          .where((e) => !inCycle(e) && _expenseDue(bill, e).compareTo(target) < 0)
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      bill.lastPaid = previous.isEmpty ? '' : previous.last.date;
      bill.paidDue = previous.isEmpty
          ? ''
          : (bill.everyDays > 0 ? '' : _expenseDue(bill, previous.last));
      // A card with nothing paid before: settled up to the statement before
      // this one, so this statement shows as due again (not "note amount").
      if (previous.isEmpty && bill.isCard && bill.stmtDate.isNotEmpty) {
        final stmt = bill.statementFor(DateTime.parse(target));
        bill.paidDue =
            ymd(bill.dueAfter(bill.lastStatement(DateTime(stmt.year, stmt.month, stmt.day - 1))));
      }
      bill.partTotal = paid > 0 ? total : 0;
    }
  }

  Future<void> saveBill(RecurringBill b) async {
    b.id = await _db.saveBill(b);
    bills = await _db.bills();
    if (b.isCard) await _recountCard(b);
    await applyAutoBills(); // "write it for me" on a bill already due
    notifyListeners();
    unawaited(syncAlerts());
  }

  Future<void> recordPrepayment(RecurringBill b, Expense e) async {
    await _db.savePrepayment(b, e);
    bills = await _db.bills();
    expenses = await _db.expenses();
    notifyListeners();
    unawaited(syncAlerts());
  }

  Future<int> deleteBill(RecurringBill b) async {
    // A card takes its card EMIs with it (restoring brings both back).
    final binId = await _db.trashRows(
        'bill', '${expenseCat(b.category).emoji} ${b.fullTitle(lang)}', [
      ('bills', 'id = ?', [b.id]),
      if (b.isCard) ('bills', 'parent_id = ?', [b.id]),
    ], at: now());
    bills = await _db.bills();
    notifyListeners();
    unawaited(syncAlerts());
    return binId;
  }

  /// What has been paid towards [b] this time (part payments), or 0.
  double billPaidSoFar(RecurringBill b) {
    if (b.partTotal <= 0) return 0;
    final due = ymd(b.nextDue(now()));
    return roundRupees(expenses
        .where((e) => e.billId == b.id && (b.everyDays > 0 && e.billDue.isEmpty
            ? e.date.compareTo(b.lastPaid) > 0 : _sameBillCycle(b, e, due)))
        .fold(0.0, (a, e) => a + e.amount));
  }

  /// Still to pay on a bill being paid in parts (0 when not in parts).
  double billLeft(RecurringBill b) {
    if (b.partTotal <= 0) return 0;
    final left = roundRupees(b.partTotal - billPaidSoFar(b));
    return left > 0 ? left : 0;
  }

  /// Pays a monthly bill, all or part: records the expense (the real
  /// amount). With [billTotal] larger than what is paid so far plus
  /// [amount], the bill stays due with the rest left; otherwise it moves to
  /// its next due date. Returns the expense (for undo).
  final Map<int, Expense> _linkedExpenseUndo = {};

  Future<Expense> payBill(RecurringBill b, double amount,
      {String method = 'cash', double? billTotal, String? category, DateTime? paidOn, Expense? existing}) async {
    final t = existing?.date ?? ymd(paidOn ?? now());
    final before = (b.lastPaid, b.partTotal, b.paidDue);
    // The due date this payment is for: the one the user sees as due.
    final dueNow = b.everyDays > 0 ? null : b.nextDue(now());
    final total = billTotal ?? (b.partTotal > 0 ? b.partTotal : amount);
    final paidBefore = billPaidSoFar(b);
    final e = Expense(id: existing?.id, date: existing?.date ?? t, category: category ?? b.category, amount: amount, method: existing?.method ?? method,
        note: existing?.note ?? _billNote(b), billId: b.id,
        billDue: ymd(b.nextDue(now())), billTotal: total);
    if (paidBefore + amount >= total - 0.005) {
      b.lastPaid = t; // fully paid: next time
      if (dueNow != null) b.paidDue = ymd(dueNow);
      b.partTotal = 0;
    } else {
      b.partTotal = total; // a part: the rest stays due
    }
    try {
      e.id = await _db.recordBillPayment(b, e);
    } catch (_) {
      b.lastPaid = before.$1;
      b.partTotal = before.$2;
      b.paidDue = before.$3;
      rethrow;
    }
    expenses = await _db.expenses();
    bills = await _db.bills();
    notifyListeners();
    _undoBill[e.id!] = before;
    if (existing != null) _linkedExpenseUndo[e.id!] = existing;
    unawaited(syncAlerts());
    return e;
  }

  /// The note on a bill's expense: the card, the lender, or its own name.
  String _billNote(RecurringBill b) => b.isCard
      ? b.cardTitle
      : b.isLoan
          ? b.fullTitle(lang)
          : b.name;

  /// A card's bill payments follow its setting: counted as spending, or not
  /// (its purchases are written one by one). Changing it changes them all.
  Future<void> _recountCard(RecurringBill card) async {
    final cat = card.counts ? 'card' : cardRepay;
    var changed = false;
    for (final e in expenses.where((e) => e.billId == card.id && e.category != cat).toList()) {
      if (e.category != 'card' && e.category != cardRepay) continue;
      e.category = cat;
      await _db.saveExpense(e);
      changed = true;
    }
    if (changed) expenses = await _db.expenses();
  }

  /// "Count the bill": the card's bill payments become spending, this month's
  /// and earlier ones too.
  Future<void> setCardCounts(RecurringBill card, bool counts) async {
    card.counts = counts;
    await saveBill(card);
  }

  /// Card bills paid in [month] that are not in spending (the card is set
  /// to "I record every card purchase myself"), with how much.
  List<(RecurringBill, double)> cardBillsNotCounted(DateTime month) {
    final key = ymd(DateTime(month.year, month.month)).substring(0, 7);
    return [
      for (final c in cards)
        if (!c.counts)
          if (expenses
                  .where((e) => e.billId == c.id && e.category == cardRepay && e.date.startsWith(key))
                  .fold(0.0, (a, e) => a + e.amount)
              case final x when x > 0)
            (c, x),
    ];
  }

  /// A monthly bill or loan just added whose day this month has already
  /// come: that due date, when nothing is written for it yet. Null otherwise.
  DateTime? dueEarlierThisMonth(RecurringBill b) {
    if (b.id == null || b.isCard || b.isCardEmi || b.everyDays > 0 || b.dueDay <= 0) return null;
    final t = now();
    final last = DateTime(t.year, t.month + 1, 0).day;
    final due = DateTime(t.year, t.month, b.dueDay > last ? last : b.dueDay);
    if (due.isAfter(DateTime(t.year, t.month, t.day))) return null;
    // Something already paid for it (or after it) this month.
    final key = ymd(due).substring(0, 7);
    if (expenses.any((e) => e.billId == b.id && (e.billDue.isNotEmpty ? e.billDue : e.date).startsWith(key))) return null;
    return due;
  }

  /// "Yes, paid this month already": writes this month's payment, dated
  /// its due day, so this month's reports count it.
  Future<void> recordEarlierThisMonth(RecurringBill b) async {
    final due = dueEarlierThisMonth(b);
    if (due == null) return;
    await _db.saveExpense(Expense(
        date: ymd(due), category: b.category, amount: b.amount, note: _billNote(b),
        method: b.method, billId: b.id, billDue: ymd(due), billTotal: b.amount));
    final pd = DateTime.tryParse(b.paidDue);
    if (pd == null || pd.isBefore(due)) {
      b
        ..paidDue = ymd(due)
        ..lastPaid = ymd(due)
        ..partTotal = 0;
      await _db.saveBill(b);
    }
    expenses = await _db.expenses();
    bills = await _db.bills();
    notifyListeners();
    unawaited(syncAlerts());
  }

  /// "Not yet": this month's payment is still owed, so the bill stays due
  /// (late) from its day this month until it is paid. A bill that writes
  /// itself (auto-debit) is left to start next month: the bank's debit for
  /// this month, if any, happened before it was added.
  Future<void> keepDueThisMonth(RecurringBill b) async {
    final due = dueEarlierThisMonth(b);
    if (due == null || b.writesItself) return;
    b
      ..since = ymd(due)
      ..lastPaid = ''
      ..paidDue = ''
      ..partTotal = 0;
    await _db.saveBill(b);
    bills = await _db.bills();
    notifyListeners();
    unawaited(syncAlerts());
  }

  final _undoBill = <int, (String, double, String)>{};

  /// Undoes [payBill]: removes the expense and puts the bill back as it was.
  Future<void> undoPayBill(RecurringBill b, Expense e) async {
    final linked = _linkedExpenseUndo.remove(e.id);
    if (linked == null) {
      await _db.deleteExpense(e.id!);
    } else {
      await _db.saveExpense(linked);
    }
    final before = _undoBill.remove(e.id) ?? ('', 0.0, '');
    // Deleted in the meantime: don't bring the bill back.
    if (bills.any((x) => x.id == b.id)) {
      b.lastPaid = before.$1;
      b.partTotal = before.$2;
      b.paidDue = before.$3;
      await _db.saveBill(b);
    }
    expenses = await _db.expenses();
    bills = await _db.bills();
    notifyListeners();
  }

  List<RecurringBill> get billsDue => dueBills();

  /// Bills to pay within [days] (or late): not cards (they have their own
  /// rows), not loans already paid off.
  List<RecurringBill> dueBills({int days = 7}) =>
      billsDueSoon(bills, now(), days: days).where((b) => !loanDone(b)).toList();

  // ---- Next 12 months (What if) ----

  /// The usual monthly cost of a bill (gas every 30 days ≈ one a month).
  double _billMonthly(RecurringBill b) => b.everyDays > 0 ? b.amount * 30 / b.everyDays : b.amount;

  /// Spending not tied to a bill (groceries and plain expenses) in [m].
  double _otherSpend(DateTime m) {
    final key = ymd(m).substring(0, 7);
    final e = expenses
        .where((x) => x.billId == null && x.category != cardRepay && x.date.startsWith(key))
        .fold(0.0, (a, x) => a + x.amount);
    return grocerySpend(groceries, m) + e;
  }

  /// The next [count] months, each with its usual cost and what is known
  /// about it: renewals, the festival bonus, a loan's last EMI, and last
  /// year's same month when it was high (school fees, insurance…).
  /// What makes up a forecast month: each helper, bill, running EMI and
  /// the usual other spending (for the tap-to-see breakdown).
  List<(String, String, double)> forecastParts(DateTime m) {
    final t = now();
    final out = <(String, String, double)>[
      for (final v in activeVendors)
        if (usualMonthly(v, t) > 0) ('👥', v.fullName(lang), usualMonthly(v, t)),
      for (final b in bills.where((b) => !b.isCard && !b.isCardEmi && !b.isLoan))
        if (_billMonthly(b) > 0) (expenseCat(b.category).emoji, b.fullTitle(lang), _billMonthly(b)),
    ];
    for (final b in [...loans, ...cardEmis]) {
      if (loanDone(b) || !b.isLoan) continue;
      final end = loanEnds(b);
      if (end != null && end.isBefore(m)) continue;
      out.add(('🏦', b.fullTitle(lang), b.amount));
    }
    final past = [
      for (var i = 1; i <= 3; i++) _otherSpend(DateTime(t.year, t.month - i)),
    ].where((x) => x > 0).toList();
    if (past.isNotEmpty) {
      out.add(('🧾', tr(lang, 'fcOtherUsual'), past.reduce((a, b) => a + b) / past.length));
    }
    return out;
  }

  List<FcMonth> forecast({int count = 12}) {
    final t = now();
    String l(String k) => tr(lang, k);
    final helpers = activeVendors.fold(0.0, (a, v) => a + usualMonthly(v, t));
    final plain = bills
        .where((b) => !b.isCard && !b.isCardEmi && !b.isLoan)
        .fold(0.0, (a, b) => a + _billMonthly(b));
    // Usual other spending: the last 3 full months that have any.
    final past = [
      for (var i = 1; i <= 3; i++) _otherSpend(DateTime(t.year, t.month - i)),
    ].where((x) => x > 0).toList();
    final other = past.isEmpty ? 0.0 : past.reduce((a, b) => a + b) / past.length;
    final out = <FcMonth>[];
    for (var i = 1; i <= count; i++) {
      final m = DateTime(t.year, t.month + i);
      final items = <FcItem>[];
      var loansNow = 0.0;
      for (final b in [...loans, ...cardEmis]) {
        if (loanDone(b)) continue;
        final end = loanEnds(b);
        if (end != null && end.isBefore(m)) continue; // finished by then
        if (b.isLoan) loansNow += b.amount;
        if (end != null && end.year == m.year && end.month == m.month) {
          items.add(FcItem('🎉', l('fcLoanEnds').replaceAll('{name}', b.fullTitle(lang))));
        }
      }
      for (final d in documents) {
        final r = DateTime.tryParse(d.renewDate);
        if (r != null && r.year == m.year && r.month == m.month) {
          items.add(FcItem(d.emoji, '${d.title} · ${l('renewWord')}', 0, true));
        }
      }
      final bd = bonusDate;
      if (bd != null && bd.month == m.month) {
        items.add(FcItem('🪔', l('festivalBonus'), 0, true));
      }
      // Last year's same month, when it was well above the usual.
      final ly = DateTime(m.year - 1, m.month);
      final lyKey = ymd(ly).substring(0, 7);
      if (other > 0) {
        final byCat = <String, double>{};
        for (final e in expenses) {
          if (e.billId != null || e.category == cardRepay || !e.date.startsWith(lyKey)) continue;
          byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
        }
        final extra = _otherSpend(ly) - other;
        if (extra > 1000 && extra > other * 0.2) {
          final top = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          final c = top.isEmpty ? null : expenseCat(top.first.key);
          items.add(FcItem(
              c?.emoji ?? '📈',
              l('fcLastYear')
                  .replaceAll('{what}', c?.name(lang) ?? l('wiExpenses'))
                  .replaceAll('{m}', monthNames[lang]![ly.month - 1]),
              roundRupees(extra)));
        }
      }
      out.add(FcMonth(m, roundRupees(helpers + plain + loansNow + other), items));
    }
    return out;
  }

  // ---- Credit cards, loans, card EMIs ----

  /// Card reminders: 35000 + 4 × id (+0 bill out, +1 day before, +2 three
  /// days before, +3 on the day).
  static int cardAlertId(int id, int k) => 35000 + (id % 1000) * 4 + k;

  List<RecurringBill> get cards => bills.where((b) => b.isCard).toList();
  List<RecurringBill> get loans => bills.where((b) => b.isLoan).toList();
  List<RecurringBill> get cardEmis => bills.where((b) => b.isCardEmi).toList();

  /// EMIs paid on a loan (before it was added here, and since), or on a card
  /// EMI (one each month since it was added).
  int emisPaid(RecurringBill b) {
    if (b.isCardEmi) {
      // Whole months gone by: 28 Jan → 1 Feb is none yet, → 28 Feb is one.
      final from = DateTime.parse(b.since), t = now();
      var months = (t.year - from.year) * 12 + t.month - from.month;
      final lastDay = DateTime(t.year, t.month + 1, 0).day;
      if (t.day < (from.day > lastDay ? lastDay : from.day)) months--;
      return b.emiBefore + (months < 0 ? 0 : months);
    }
    // One EMI per instalment paid in full: ₹5,000 + ₹5,000 is one ₹10,000 EMI.
    final byDue = <String, double>{};
    final need = <String, double>{};
    for (final e in expenses.where((e) => e.billId == b.id)) {
      final due = _expenseDue(b, e);
      byDue[due] = (byDue[due] ?? 0) + e.amount;
      if (e.billTotal > 0) need[due] = e.billTotal;
    }
    final full = byDue.entries.where((x) => x.value >= (need[x.key] ?? b.amount) - 0.005).length;
    return b.emiBefore + full;
  }

  /// A loan or card EMI with every EMI paid: no more reminders.
  bool loanDone(RecurringBill b) =>
      (b.isLoan || b.isCardEmi) && (b.loanClosed || (b.emiTotal > 0 && emisPaid(b) >= b.emiTotal));

  /// The month of the last EMI (for "ends Mar 2029").
  DateTime? loanEnds(RecurringBill b) {
    if (b.emiTotal <= 0) return null;
    final left = b.emiTotal - emisPaid(b);
    final t = now();
    final next = b.isCardEmi ? DateTime(t.year, t.month) : b.nextDue(t);
    return DateTime(next.year, next.month + (left > 0 ? left - 1 : 0));
  }

  /// Where a card's bill stands today.
  CardNow cardNow(RecurringBill b) {
    final t = now();
    final today = DateTime(t.year, t.month, t.day);
    var due = b.nextDue(t);
    var stmt = b.statementFor(due);
    // A newer bill has come while an older one is still open (paid only in
    // part): the rest is in the new one, so that's the one to note.
    final latest = b.lastStatement(t);
    if (latest.isAfter(stmt) && b.stmtDate != ymd(latest)) {
      stmt = latest;
      due = b.dueAfter(latest);
    }
    final known = b.stmtDate == ymd(stmt);
    final paid = known ? billPaidSoFar(b) : 0.0;
    final left = known ? roundRupees(b.stmtTotal - paid) : 0.0;
    final state = today.isBefore(stmt)
        ? CardState.waiting
        : !known
            ? CardState.noteAmount
            : left > 0
                ? CardState.due
                : CardState.paid;
    return CardNow(state, due, stmt, left, paid, due.difference(today).inDays);
  }

  /// The card's bill came: its total and minimum. An earlier bill paid only
  /// in part is closed (the rest is in this new bill, with interest). A
  /// bill of ₹0 is already paid.
  Future<void> setStatement(RecurringBill b, double total, double minimum) async {
    final t = now();
    final stmt = b.lastStatement(t);
    final due = b.dueAfter(stmt);
    if (b.stmtDate != ymd(stmt)) {
      // A new bill: anything older still open (paid in part, or never
      // noted) is over; its rest is in this one. Payments from the bill
      // date on count towards it.
      final before = b.dueAfter(b.lastStatement(DateTime(stmt.year, stmt.month, stmt.day - 1)));
      b
        ..paidDue = ymd(before)
        ..partTotal = 0;
      if (b.lastPaid.compareTo(ymd(stmt)) < 0) b.lastPaid = ymd(DateTime(stmt.year, stmt.month, stmt.day - 1));
    }
    b
      ..stmtDate = ymd(stmt)
      ..stmtTotal = total
      ..minDue = minimum
      ..amount = total;
    if (total <= 0) {
      b.paidDue = ymd(due);
    } else if (b.paidDue == ymd(due)) {
      final paidSoFar = roundRupees(expenses
          .where((e) => e.billId == b.id && _sameBillCycle(b, e, ymd(due)))
          .fold(0.0, (a, e) => a + e.amount));
      if (paidSoFar < total - 0.005) {
        // Due again with the rest: settled up to the bill before this one.
        b.paidDue = ymd(b.dueAfter(b.lastStatement(DateTime(stmt.year, stmt.month, stmt.day - 1))));
        b.partTotal = paidSoFar > 0 ? total : 0;
      }
    }
    await _db.saveBill(b);
    bills = await _db.bills();
    notifyListeners();
    unawaited(syncAlerts());
  }

  /// Pays a card's bill (all, the minimum, or any amount). Less than all
  /// keeps it due with the rest left.
  Future<Expense> payCard(RecurringBill b, double amount, {String method = 'upi', DateTime? paidOn}) =>
      payBill(b, amount, method: method, billTotal: b.stmtTotal,
          category: b.counts ? 'card' : cardRepay, paidOn: paidOn);

  /// What an earlier bill still owes each monthly helper (only those owed).
  Map<Vendor, double> get payDue {
    final out = <Vendor, double>{};
    for (final v in vendors) {
      if (v.paysDaily) continue;
      final owed = previousBalanceFor(v, currentPeriodMonth(v));
      if (owed > 0.5) out[v] = roundRupees(owed);
    }
    return out;
  }

  /// "How much did I spend this month?", read out.
  String answerSpent() {
    final t = now();
    final m = DateTime(t.year, t.month);
    var helpers = 0.0;
    for (final v in vendors) {
      helpers += helperSpend(v, m);
    }
    final g = grocerySpend(groceries, m), e = expenseSpend(expenses, m);
    var text = tr(lang, 'askSpent')
        .replaceAll('{x}', rupees(roundRupees(helpers + g + e)))
        .replaceAll('{h}', rupees(roundRupees(helpers)))
        .replaceAll('{g}', rupees(g))
        .replaceAll('{e}', rupees(e));
    final budget = monthlyBudget;
    if (budget > 0) {
      final left = roundRupees(budget - (helpers + g + e));
      text += ' ${tr(lang, left >= 0 ? 'askBudgetLeft' : 'askBudgetOver').replaceAll('{x}', rupees(left.abs()))}';
    }
    return text;
  }

  /// "Who do I still have to pay?", read out: each helper owed, and bills
  /// due today or tomorrow.
  String answerOwed() {
    final parts = <String>[];
    for (final v in vendors) {
      final o = outstandingFor(v);
      if (o > 0.5) parts.add('${v.fullName(lang)} ${rupees(o)}');
    }
    final g = groceryUnpaid(groceries);
    if (g > 0) parts.add('${tr(lang, 'groceries')} ${rupees(g)}');
    final t = now();
    final bills = [
      for (final b in dueBills(days: 1))
        tr(lang, 'askBillDue')
            .replaceAll('{name}', b.fullTitle(lang))
            .replaceAll('{when}', tr(lang, b.daysLeft(t) <= 0 ? 'today' : 'tomorrowWord').toLowerCase()),
    ];
    if (parts.isEmpty && bills.isEmpty) return tr(lang, 'askOwedNone');
    final head = parts.isEmpty
        ? ''
        : tr(lang, 'askOwedList')
            .replaceAll('{x}', rupees(totalDueNow()))
            .replaceAll('{list}', parts.join(', '));
    return [head, ...bills].where((x) => x.isNotEmpty).join(' ');
  }

  /// "What's due this week?", read out.
  String answerWeek() {
    final items = upcoming;
    if (items.isEmpty) return tr(lang, 'askWeekNone');
    return tr(lang, 'askWeek').replaceAll(
        '{list}',
        items
            .map((u) => '${shortDate(lang, u.date)}: ${u.title}'
                '${u.amount > 0 ? ' ${u.approx ? '~' : ''}${rupees(u.amount)}' : ''}')
            .join(', '));
  }

  /// How many things "Needs attention" lists: bills due in 3 days (or
  /// late), helpers owed from an earlier bill, and the nudges.
  int get attentionCount =>
      dueBills(days: 3).length +
      cards.where((b) {
        final c = cardNow(b);
        return c.state == CardState.noteAmount || (c.state == CardState.due && c.daysLeft <= 3);
      }).length +
      payDue.length +
      nudges.length;

  /// Bills, pay days, services and renewals in the next 7 days.
  List<Upcoming> get upcoming => [
        ..._upcomingMoney,
        for (final b in cards)
          if (cardNow(b) case final c
              when c.state != CardState.paid && c.daysLeft >= 0 && c.daysLeft <= 7)
            Upcoming(
                date: c.due,
                emoji: '💳',
                title: b.cardTitle,
                amount: c.state == CardState.due ? c.left : 0,
                ref: b),
        for (final (a, d) in servicesDue())
          if (!d.isBefore(DateTime(now().year, now().month, now().day)))
            Upcoming(
                date: d,
                emoji: a.emoji,
                title: '${a.name} · ${tr(lang, 'serviceWord')}',
                amount: 0,
                ref: a),
        for (final x in todos)
          if (!x.done && x.day != null)
            if (x.day!.difference(DateTime(now().year, now().month, now().day)).inDays case final n
                when n >= 0 && n <= 7)
              Upcoming(date: x.day!, emoji: '✓', title: x.title, amount: 0, ref: x),
        for (final d in documents)
          if (d.renewDaysLeft(now()) case final n? when n >= 0 && n <= 7)
            Upcoming(
                date: DateTime.parse(d.renewDate),
                emoji: d.emoji,
                title: '${d.title} · ${tr(lang, 'renewWord')}',
                amount: 0,
                ref: d),
      ]..sort((a, b) => a.date.compareTo(b.date));

  List<Upcoming> get _upcomingMoney => upcomingEvents(
        today: now(),
        bills: bills,
        vendors: vendors,
        lang: lang,
        title: (v) => '${workPicture(v.presetKey, v.kind)} ${v.fullName(lang)}',
        estimate: (v) {
          final o = outstandingFor(v);
          return o > 0 ? o : 0;
        },
        partLeft: billLeft,
      );

  // ---- Groceries ----

  /// Saved grocery lists, newest first.
  List<GroceryList> groceries = [];

  /// The shop's WhatsApp number (optional).
  String get groceryShopPhone => _prefs.getString('groceryShopPhone') ?? '';
  Future<void> setGroceryShopPhone(String p) async {
    await _prefs.setString('groceryShopPhone', p.trim());
    notifyListeners();
  }

  Future<GroceryList> saveGroceryList(GroceryList g) async {
    g.id = await _db.saveGroceryList(g);
    groceries = await _db.groceryLists();
    expenses = await _db.expenses();
    bills = await _db.bills();
    notifyListeners();
    unawaited(_checkBudget('groceries'));
    return g;
  }

  Future<int?> deleteGroceryList(GroceryList g) async {
    if (g.id == null) return null;
    final d = DateTime.parse(g.date);
    final binId = await _db.trashRows(
        'grocery',
        '${g.isVeg ? '🥕' : '🛒'} ${tr(lang, g.isVeg ? 'vegList' : 'groceries')} · ${shortDate(lang, d)}',
        [('grocery_lists', 'id = ?', [g.id])],
        at: now());
    groceries = await _db.groceryLists();
    notifyListeners();
    return binId;
  }

  // ---- Contacts ----

  /// Plumber, electrician, gas agency, doctor... (A–Z).
  List<HomeContact> contacts = [];

  Future<void> saveContact(HomeContact c) async {
    c.id = await _db.saveContact(c);
    contacts = await _db.contacts();
    notifyListeners();
  }

  /// To the bin, like everything else. Returns the bin item's id (Undo).
  Future<int> deleteContact(HomeContact c) async {
    final binId = await _db.trashRows(
        'contact', '${contactGroupEmoji[c.group] ?? '📇'} ${c.name}', [('contacts', 'id = ?', [c.id])],
        at: now());
    contacts = await _db.contacts();
    notifyListeners();
    return binId;
  }

  // ---- Recycle bin (Deleted items) ----

  /// Items stay this long, then go for good.
  static const binDays = 30;

  Future<List<({int id, String kind, String label, DateTime at})>> binItems() =>
      _db.trashItems();

  /// Puts a deleted thing back, with everything that belonged to it.
  Future<void> restoreFromBin(int id) async {
    final before = {for (final e in expenses) e.id};
    await _db.restoreTrash(id);
    _months.clear();
    await _reloadVendors();
    // A bill's payment came back: the bill is paid again (unless it is
    // being paid in parts, which counts the payments itself).
    for (final e in expenses) {
      if (before.contains(e.id) || e.billId == null) continue;
      final b = bills.where((x) => x.id == e.billId).firstOrNull;
      if (b != null) {
        _reconcilePayment(b, e, expenses);
        await _db.saveBill(b);
        bills = await _db.bills();
      }
    }
    await ensureMonth(now());
    notifyListeners();
    unawaited(syncAlerts());
  }

  Future<void> deleteFromBin(int id) async {
    await _db.deleteTrash(id);
    notifyListeners();
  }

  Future<void> emptyBin() async {
    await _deleteFiles(await _db.trashPhotos());
    await _deleteFiles(await _dhobiPhotoPaths(await _db.trashDhobiEntryIds()));
    await _db.purgeTrash();
    notifyListeners();
  }

  /// Clears what has been in the bin longer than [binDays] (with the photos
  /// of appliances and documents that go for good).
  Future<void> purgeOldBin() async {
    final t = now();
    final before = DateTime(t.year, t.month, t.day - binDays);
    await _deleteFiles(await _db.trashPhotos(before));
    await _deleteFiles(await _dhobiPhotoPaths(await _db.trashDhobiEntryIds(before)));
    await _db.purgeTrash(before);
  }

  /// Where the photos of dhobi bundles [ids] are kept (see bundlePhotoFile).
  Future<List<String>> _dhobiPhotoPaths(List<int> ids) async {
    if (ids.isEmpty) return const [];
    try {
      final dir = (await getApplicationSupportDirectory()).path;
      return [for (final id in ids) '$dir/dhobi/bundle_$id.jpg'];
    } catch (_) {
      return const []; // no app folder (tests)
    }
  }

  Future<void> _deleteFiles(List<String> paths) async {
    for (final p in paths) {
      try {
        final f = File(p);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  bool isDismissed(String id) => _dismissedNudges.contains(id);

  // ---- To-dos ----

  List<Todo> todos = [];

  Future<void> saveTodo(Todo t) async {
    t.id = await _db.saveTodo(t);
    todos = await _db.todos();
    notifyListeners();
    unawaited(syncAlerts()); // explainer first, never a bare system prompt
  }

  /// Done: a repeating to-do moves to its next date; others are ticked.
  /// Returns what it was, for Undo.
  Future<Todo> completeTodo(Todo t) async {
    final before = Todo.fromMap(t.toMap());
    final d = t.day;
    if (t.anchorDay == 0 && d != null) t.anchorDay = d.day;
    var next = d == null ? null : t.nextAfter(d);
    // Done late: move on until it's in the future, not to another past date.
    final today = DateTime(now().year, now().month, now().day);
    while (next != null && !next.isAfter(today)) {
      next = t.nextAfter(next);
    }
    if (next != null) {
      t.date = ymd(next);
    } else {
      t.doneAt = ymd(now());
    }
    await _db.saveTodo(t);
    todos = await _db.todos();
    notifyListeners();
    unawaited(syncAlerts());
    return before;
  }

  /// A finished one-time to-do, open again.
  Future<void> reopenTodo(Todo t) async {
    t.doneAt = '';
    await _db.saveTodo(t);
    todos = await _db.todos();
    notifyListeners();
    unawaited(syncAlerts());
  }

  Future<void> restoreTodo(Todo before) async {
    await _db.saveTodo(before);
    todos = await _db.todos();
    notifyListeners();
    unawaited(syncAlerts());
  }

  Future<int> deleteTodo(Todo t) async {
    final binId = await _db.trashRows('todo', '✓ ${t.title}', [('todos', 'id = ?', [t.id])], at: now());
    todos = await _db.todos();
    notifyListeners();
    unawaited(syncAlerts());
    return binId;
  }

  /// Bills, pay days, services, renewals, warranty ends and to-dos in
  /// [month], by day.
  Map<int, List<CalEvent>> eventsIn(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    final out = <int, List<CalEvent>>{};
    void add(DateTime d, CalEvent e) {
      if (d.isBefore(first) || d.isAfter(last)) return;
      out.putIfAbsent(d.day, () => []).add(e);
    }

    final today = DateTime(now().year, now().month, now().day);
    for (final b in bills) {
      if (b.isCardEmi || loanDone(b)) continue; // inside the card's bill / finished
      // Only the bill that is due now can be paid; earlier ones show as
      // paid, later ones just as coming.
      final next = b.nextDue(today);
      if (b.isCard) {
        // The bill date (📄) and pay-by date (💳), every month of the view.
        for (final m in [month.month - 1, month.month, month.month + 1]) {
          final st = b.lastStatement(DateTime(month.year, m + 1, 0));
          add(st, CalEvent('billLater', '📄', b.cardTitle, tr(lang, 'cardBillComes'), b));
          final due = b.dueAfter(st);
          add(due, CalEvent(due.isBefore(next) ? 'billPaid' : 'billLater', '💳', b.cardTitle,
              due.isBefore(next) ? '✓ ${tr(lang, 'paidWord')}' : tr(lang, 'cardPayBy'), b));
        }
        continue;
      }
      CalEvent ev(DateTime d) {
        final emoji = expenseCat(b.category).emoji;
        final usual = b.amount > 0 ? '~${rupees(b.amount)}' : '';
        if (d.isBefore(next)) return CalEvent('billPaid', emoji, b.fullTitle(lang), '✓ ${tr(lang, 'paidWord')}', b);
        if (d == next && !b.writesItself) {
          // Paid in part: say what is left, as Needs attention does.
          final left = b.partTotal > 0 ? billLeft(b) : 0.0;
          final sub = b.partTotal > 0 && left < b.partTotal
              ? tr(lang, 'calLeftOf').replaceAll('{x}', rupees(left)).replaceAll('{t}', rupees(b.partTotal))
              : usual;
          return CalEvent('bill', emoji, b.fullTitle(lang), sub, b);
        }
        return CalEvent('billLater', emoji, b.fullTitle(lang), usual, b);
      }

      if (b.everyDays > 0) {
        var d = next;
        while (d.isAfter(first)) {
          d = DateTime(d.year, d.month, d.day - b.everyDays);
        }
        for (; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + b.everyDays)) {
          add(d, ev(d));
        }
      } else if (b.dueDay > 0) {
        final ld = last.day;
        final d = DateTime(month.year, month.month, b.dueDay > ld ? ld : b.dueDay);
        if (!d.isBefore(DateTime.parse(b.since)) || !next.isAfter(d)) add(d, ev(d));
      }
    }
    for (final v in vendors) {
      if (!paidMonthly(v, today) || priceOn(v, today) <= 0) continue;
      final d = DateTime(month.year, month.month, v.billStartDay);
      final start = DateTime.tryParse(v.startDate);
      if (start != null && !d.isAfter(start.add(const Duration(days: 7)))) continue;
      add(d,
          CalEvent('pay', workPicture(v.presetKey, v.kind), '${v.fullName(lang)} · ${tr(lang, 'payDayLabel')}',
              '', v));
    }
    for (final a in appliances) {
      final d = a.nextService();
      if (d != null) {
        add(d, CalEvent('service', a.emoji, '${a.name} · ${tr(lang, 'serviceWord')}', '', a));
      }
      final w = DateTime.tryParse(a.warrantyUntil);
      if (w != null) add(w, CalEvent('warranty', a.emoji, '${a.name} · ${tr(lang, 'warrantyEnds')}', '', a));
    }
    for (final d in documents) {
      final r = DateTime.tryParse(d.renewDate);
      if (r != null) add(r, CalEvent('renew', d.emoji, '${d.title} · ${tr(lang, 'renewWord')}', '', d));
    }
    for (final x in todos) {
      if (x.done || x.day == null) continue;
      add(x.day!, CalEvent('todo', '✓', x.title,
          x.minutes >= 0 ? '🔔 ${(x.minutes ~/ 60) % 12 == 0 ? 12 : (x.minutes ~/ 60) % 12}${x.minutes % 60 == 0 ? '' : ':${'${x.minutes % 60}'.padLeft(2, '0')}'} ${x.minutes < 720 ? 'AM' : 'PM'}' : '',
          x));
    }
    return out;
  }

  /// Not done and dated today or earlier (Needs attention).
  List<Todo> get todosDue {
    final t = ymd(now());
    return [for (final x in todos) if (!x.done && x.date.isNotEmpty && x.date.compareTo(t) <= 0) x];
  }

  // ---- Category budgets ----

  /// Monthly limits by kind: an expense kind, 'groceries' or 'helpers'.
  Map<String, double> get categoryBudgets {
    final raw = _prefs.getString('categoryBudgets');
    if (raw == null || raw.isEmpty) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
          if (e.value is num && (e.value as num) > 0) e.key: (e.value as num).toDouble()
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> setCategoryBudget(String key, double amount) async {
    final m = categoryBudgets;
    if (amount <= 0) {
      m.remove(key);
    } else {
      m[key] = amount;
    }
    await _prefs.setString('categoryBudgets', jsonEncode(m));
    notifyListeners();
  }

  /// What was spent on [key] in [month].
  /// Spending that isn't helpers or groceries: the "Other" row, so the
  /// three rows add up to [totalSpend].
  double spentOther(DateTime month) {
    final m = DateTime(month.year, month.month);
    return roundRupees(expenseSpend(expenses, m) - (spendByCategory(expenses, m)['groceries'] ?? 0));
  }

  double spentOn(String key, DateTime month) {
    final m = DateTime(month.year, month.month);
    // Grocery lists and purchases written as Groceries: one budget.
    if (key == 'groceries') {
      return roundRupees(grocerySpend(groceries, m) + (spendByCategory(expenses, m)['groceries'] ?? 0));
    }
    if (key == 'helpers') {
      var x = 0.0;
      for (final v in vendors) {
        x += helperSpend(v, m);
      }
      return roundRupees(x);
    }
    return spendByCategory(expenses, m)[key] ?? 0;
  }

  /// Budgets this month at 80% or more (not dismissed), most used first.
  List<(String, double, double)> get budgetsNearLimit {
    final t = now();
    final out = <(String, double, double)>[];
    categoryBudgets.forEach((k, limit) {
      final spent = spentOn(k, t);
      final level = spent >= limit ? 100 : 80;
      if (spent >= limit * 0.8 && !isDismissed('budget-$k-${ymKey(t)}-$level')) {
        out.add((k, spent, limit));
      }
    });
    out.sort((a, b) => (b.$2 / b.$3).compareTo(a.$2 / a.$3));
    return out;
  }

  /// After spending on [key]: a notification the moment its budget is
  /// crossed (once a month).
  Future<void> _checkBudget(String key) async {
    final limit = categoryBudgets[key];
    if (limit == null) return;
    final t = now();
    final spent = spentOn(key, t);
    final flag = 'budgetCrossed-$key-${ymKey(t)}';
    if (spent < limit || (_prefs.getBool(flag) ?? false)) return;
    await _prefs.setBool(flag, true);
    try {
      await Reminder.showAlert(
          30000 + key.hashCode % 1000,
          tr(lang, 'budgetCrossedTitle')
              .replaceAll('{name}', budgetName(key))
              .replaceAll('{x}', rupees(limit)),
          tr(lang, 'budgetCrossedBody').replaceAll('{x}', rupees(spent)),
          lang);
    } catch (e) {
      debugPrint('Budget alert failed: $e');
    }
  }

  /// "🍽️ Eating out", "🛒 Groceries", "👥 Helpers".
  String budgetName(String key) => switch (key) {
        'groceries' => '🛒 ${tr(lang, 'wiGroceries')}',
        'helpers' => '👥 ${tr(lang, 'wiHelpers')}',
        _ => '${expenseCat(key).emoji} ${expenseCat(key).name(lang)}',
      };

  // ---- My home: appliances, documents, repeating expenses ----

  List<Appliance> appliances = [];
  List<ApplianceLog> applianceLogs = [];
  List<HomeDoc> documents = [];
  List<RepeatExpense> repeats = [];

  Future<void> _reloadHome() async {
    appliances = await _db.appliances();
    applianceLogs = await _db.applianceLogs();
    documents = await _db.documents();
    repeats = await _db.repeats();
  }

  Future<void> saveAppliance(Appliance a) async {
    a.id = await _db.saveAppliance(a);
    await _reloadHome();
    notifyListeners();
    unawaited(syncAlerts());
  }

  /// To the bin with its service record. Returns the bin item's id.
  Future<int> deleteAppliance(Appliance a) async {
    final binId = await _db.trashRows('appliance', '${a.emoji} ${a.name}', [
      ('appliance_logs', 'appliance_id = ?', [a.id]),
      ('appliances', 'id = ?', [a.id]),
    ], at: now());
    await _reloadHome();
    notifyListeners();
    unawaited(syncAlerts());
    return binId;
  }

  List<ApplianceLog> logsFor(Appliance a) =>
      [for (final g in applianceLogs) if (g.applianceId == a.id) g];

  /// What [a] has cost in services and repairs.
  double upkeepCost(Appliance a) =>
      roundRupees(logsFor(a).fold(0.0, (x, g) => x + g.cost));

  /// Records a service or repair. A cost is also written as a Repairs
  /// expense, so Reports and the budget stay complete. A service moves the
  /// next one on.
  Future<void> logService(Appliance a, ApplianceLog g, {required bool isService}) async {
    if (g.cost > 0) {
      final e = Expense(
          date: g.date, category: 'repairs', amount: g.cost, note: '${a.name} · ${g.what}'.trim());
      g.expenseId = await _db.saveExpense(e);
    }
    g.id = await _db.saveApplianceLog(g);
    if (isService && g.date.compareTo(a.lastService) > 0) {
      a.lastService = g.date;
      await _db.saveAppliance(a);
    }
    expenses = await _db.expenses();
    await _reloadHome();
    notifyListeners();
    unawaited(syncAlerts());
  }

  /// Removes a record (and the expense it wrote).
  Future<void> deleteLog(ApplianceLog g) async {
    if (g.expenseId != null) await _db.deleteExpense(g.expenseId!);
    await _db.deleteApplianceLog(g.id!);
    // It set "last service": go back to the latest record left (none: blank).
    final a = appliances.where((x) => x.id == g.applianceId).firstOrNull;
    if (a != null && a.lastService == g.date) {
      final left = applianceLogs
          .where((x) => x.applianceId == a.id && x.id != g.id)
          .map((x) => x.date)
          .toList()
        ..sort();
      if (!left.contains(g.date)) {
        a.lastService = left.isEmpty ? '' : left.last;
        await _db.saveAppliance(a);
      }
    }
    expenses = await _db.expenses();
    await _reloadHome();
    notifyListeners();
  }

  Future<void> saveDocument(HomeDoc d) async {
    d.id = await _db.saveDocument(d);
    await _reloadHome();
    notifyListeners();
    unawaited(syncAlerts());
  }

  Future<int> deleteDocument(HomeDoc d) async {
    final binId = await _db.trashRows(
        'document', '${d.emoji} ${d.title}', [('documents', 'id = ?', [d.id])], at: now());
    await _reloadHome();
    notifyListeners();
    unawaited(syncAlerts());
    return binId;
  }

  /// "Same every month": [e] (just saved) is this month's; later months are
  /// written on the 1st.
  Future<void> startRepeat(Expense e) async {
    final r = RepeatExpense(
        category: e.category, amount: e.amount, note: e.note, method: e.method,
        lastMonth: e.date.substring(0, 7));
    r.id = await _db.saveRepeat(r);
    e.repeatId = r.id;
    await _db.saveExpense(e);
    expenses = await _db.expenses();
    await _reloadHome();
    await applyRepeats(); // an older expense: catch up to this month
    notifyListeners();
  }

  Future<void> saveRepeatChanges(RepeatExpense r) async {
    await _db.saveRepeat(r);
    await _reloadHome();
    notifyListeners();
  }

  /// Stops repeating (expenses already written stay).
  Future<void> stopRepeat(int repeatId) async {
    await _db.deleteRepeat(repeatId);
    await _reloadHome();
    notifyListeners();
  }

  RepeatExpense? repeatOf(Expense e) =>
      e.repeatId == null ? null : repeats.where((r) => r.id == e.repeatId).firstOrNull;

  /// Bills that write themselves (rent, EMI): each due date reached and not
  /// yet written gets its expense, dated that day. At most 12 at a time, so a
  /// phone left unopened for long doesn't flood the list. Returns how many.
  Future<int> applyAutoBills() async {
    final t = now();
    final today = DateTime(t.year, t.month, t.day);
    var n = 0;
    for (final b in bills) {
      if (loanDone(b) || !b.writesItself || b.amount <= 0 || b.isCard || b.isCardEmi) continue;
      // Never written yet: start from the first due date on or after the day
      // it was added (not just this month's), so a phone left unopened for a
      // while still gets every month.
      if (b.paidDue.isEmpty && b.lastPaid.isEmpty) {
        b.paidDue = ymd(b.dueMonthBefore(b.firstDueFrom(DateTime.parse(b.since))));
      }
      final paidBefore = b.isLoan ? emisPaid(b) : 0;
      for (var i = 0; i < 12; i++) {
        // The last EMI was paid (counting the ones just written).
        if (b.isLoan && b.emiTotal > 0 && paidBefore + i >= b.emiTotal) break;
        final due = b.nextDue(t);
        if (due.isAfter(today)) break;
        await _db.saveExpense(Expense(
            date: ymd(due), category: b.category, amount: b.amount, note: _billNote(b),
            method: b.method, billId: b.id, billDue: ymd(due), billTotal: b.amount));
        b
          ..lastPaid = ymd(due)
          ..paidDue = ymd(due)
          ..partTotal = 0;
        await _db.saveBill(b);
        n++;
      }
    }
    if (n > 0) {
      expenses = await _db.expenses();
      bills = await _db.bills();
    }
    return n;
  }

  /// "Same every month" expenses became bills that write themselves. Each
  /// one moves once; one that copied an existing bill (rent in two places,
  /// counted twice) just stops. What happened is kept for a note on Today.
  Future<void> _moveRepeatsToBills() async {
    if (repeats.isEmpty) return;
    final moved = <Map<String, Object>>[];
    for (final r in [...repeats]) {
      final copy = bills.where((b) =>
          b.category == r.category && (b.amount - r.amount).abs() < 1).firstOrNull;
      if (copy == null && r.lastMonth.isNotEmpty) {
        final first = '${r.lastMonth}-01';
        await _db.saveBill(RecurringBill(
            category: r.category, name: r.note, amount: r.amount, dueDay: 1,
            since: first, lastPaid: first, paidDue: first, autoPay: true, method: r.method));
      }
      await _db.deleteRepeat(r.id!);
      moved.add({
        'name': r.note.isNotEmpty ? r.note : expenseCat(r.category).name(lang),
        'emoji': expenseCat(r.category).emoji,
        'amount': r.amount,
        'twice': copy != null,
      });
    }
    bills = await _db.bills();
    repeats = await _db.repeats();
    final before = _prefs.getString('movedRepeats');
    final all = [
      if (before != null) ...(jsonDecode(before) as List),
      ...moved,
    ];
    await _prefs.setString('movedRepeats', jsonEncode(all)); // a new note id: shown again
  }

  /// Id of the note (and sheet) about the moved expenses, '' when none.
  String get movedNoteId {
    final n = movedRepeats.length;
    return n == 0 ? '' : 'moved-repeats-$n';
  }

  /// The one-time note about moved "same every month" expenses.
  List<Map<String, dynamic>> get movedRepeats {
    final raw = _prefs.getString('movedRepeats');
    if (raw == null) return const [];
    try {
      return [for (final m in jsonDecode(raw) as List) Map<String, dynamic>.from(m as Map)];
    } catch (_) {
      return const [];
    }
  }

  /// Writes this month's (and any missed months') repeating expenses, dated
  /// the 1st. Returns how many were written.
  Future<int> applyRepeats() async {
    var n = 0;
    for (final r in repeats) {
      final due = repeatMonthsDue(r, now());
      if (due.isEmpty) continue;
      for (final m in due) {
        await _db.saveExpense(Expense(
            date: ymd(m), category: r.category, amount: r.amount, note: r.note,
            method: r.method, repeatId: r.id));
        n++;
      }
      r.lastMonth = ymKey(due.last);
      await _db.saveRepeat(r);
    }
    if (n > 0) {
      expenses = await _db.expenses();
      repeats = await _db.repeats();
    }
    return n;
  }

  /// Appliances whose service is due within [days] (or late), soonest first.
  List<(Appliance, DateTime)> servicesDue({int days = 7}) {
    final t = now();
    final last = DateTime(t.year, t.month, t.day + days);
    final out = <(Appliance, DateTime)>[
      for (final a in appliances)
        if (a.nextService() case final d? when !d.isAfter(last)) (a, d),
    ]..sort((x, y) => x.$2.compareTo(y.$2));
    return out;
  }

  /// Warranties ending within 30 days (not dismissed).
  List<Appliance> warrantiesEnding() => [
        for (final a in appliances)
          if (a.warrantyDaysLeft(now()) case final d? when d >= 0 && d <= 30)
            if (!isDismissed('warranty-${a.id}-${a.warrantyUntil}')) a,
      ];

  /// Documents to renew within 14 days (or up to 30 days late), not dismissed.
  List<HomeDoc> renewalsDue() => [
        for (final d in documents)
          if (d.renewDaysLeft(now()) case final n? when n >= -30 && n <= 14)
            if (!isDismissed('renew-${d.id}-${d.renewDate}')) d,
      ];

  // ---- Helpers ----

  Future<void> _reloadVendors() async {
    vendors = await _db.vendors();
    // A ₹0 starting price means "not known yet": the first real price
    // applies from the start date (fixes ₹0 days before a later price).
    var fixed = false;
    for (final v in vendors) {
      final base = v.kind == VendorKind.staff ? v.salary : v.rate;
      if (base == 0 && v.rateChanges.isNotEmpty) {
        final first = v.rateChanges.first;
        await _db.updateVendor(v.kind == VendorKind.staff
            ? v.copyWith(salary: first.value)
            : v.copyWith(rate: first.value));
        await _db.deleteRate(first.id!);
        fixed = true;
      }
    }
    if (fixed) {
      vendors = await _db.vendors();
      _months.clear();
    }
    groceries = await _db.groceryLists();
    // Expenses and monthly bills too: without this they looked empty after
    // every restart until something else reloaded them.
    expenses = await _db.expenses();
    bills = await _db.bills();
    contacts = await _db.contacts();
    await _reloadHome();
    todos = await _db.todos();
    // "Same every month" expenses are bills now (once, also after restoring
    // an older backup); bills that write themselves catch up on open.
    await _moveRepeatsToBills();
    await applyAutoBills();
    _dhobiAll.clear();
    for (final v in vendors.where((v) => v.kind == VendorKind.dhobi)) {
      _dhobiAll[v.id!] = await _db.entriesForVendor(v.id!);
    }
    await _ensureHistory();
  }

  /// Balances carry from bill to bill, so every month since the earliest
  /// helper started is kept loaded (a few hundred rows a year).
  Future<void> _ensureHistory() async {
    if (vendors.isEmpty) return;
    final first = vendors
        .map((v) => DateTime.parse(v.startDate))
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final today = now();
    for (var m = DateTime(first.year, first.month - 1);
        !m.isAfter(DateTime(today.year, today.month));
        m = DateTime(m.year, m.month + 1)) {
      await ensureMonth(m);
    }
  }

  List<DayEntry> get _allEntries =>
      [for (final d in _months.values) ...d.entries];
  List<Payment> get _allPayments =>
      [for (final d in _months.values) ...d.payments];

  // ---- Balances carried between bills ----

  /// Unpaid (+) or overpaid (−) amount from all of [v]'s bills before the
  /// one starting in [periodMonth].
  double previousBalanceFor(Vendor v, DateTime periodMonth) => previousBalance(
        vendor: v,
        periodMonth: periodMonth,
        entries: _allEntries,
        payments: _allPayments,
        today: now(),
        wholeRupees: wholeRupees,
      );

  /// Everything [v] is owed now: earlier balance plus the running bill.
  double outstandingFor(Vendor v) {
    final pm = currentPeriodMonth(v);
    return roundRupees(previousBalanceFor(v, pm) + billFor(v, pm).due);
  }

  /// Marks the earlier balance as settled (paid outside the app, or a
  /// credit given back): records it on the bill before [periodMonth].
  Future<void> settlePrevious(Vendor v, DateTime periodMonth) async {
    final amount = previousBalanceFor(v, periodMonth);
    if (amount == 0) return;
    await addPayment(v, DateTime(periodMonth.year, periodMonth.month - 1),
        amount, PaymentKind.settlement,
        note: 'settled');
  }

  // ---- Stopped coming / started again ----

  /// [v] stopped coming; [lastDay] is the last day they worked.
  Future<void> stopVendor(Vendor v, DateTime lastDay) =>
      updateVendor(v.copyWith(endDate: ymd(lastDay)));

  /// [v] comes again from [from]. The days they were away are marked as
  /// not coming, so they aren't counted "as usual".
  Future<void> restartVendor(Vendor v, DateTime from) async {
    if (v.endDate.isEmpty) return;
    final back = v.copyWith(endDate: '');
    final gapStart = DateTime.parse(v.endDate).add(const Duration(days: 1));
    final gapEnd = DateTime(from.year, from.month, from.day - 1);
    if (!gapEnd.isBefore(gapStart)) {
      final undo = await _db.setDays(planRange(
        vendor: back,
        from: gapStart,
        to: gapEnd,
        // Staff away: not paid, and their paid leaves stay for real absences.
        status: v.kind == VendorKind.staff ? DayStatus.unpaidLeave : DayStatus.skipped,
        // Coming back on a later date: the days until then are away too.
        today: gapEnd,
      ));
      // Refresh the cached months those days are in.
      for (final m in {for (final x in undo.slots) x.date.substring(0, 7)}) {
        await _refreshMonth(m);
      }
    }
    await updateVendor(back);
  }

  Future<void> addVendor(Vendor v) async {
    await _db.insertVendor(v);
    await _reloadVendors();
    notifyListeners();
  }

  Future<void> updateVendor(Vendor v) async {
    final before = vendors.where((x) => x.id == v.id);
    if (before.isNotEmpty) v = _keepOldTerms(before.first, v);
    await _db.updateVendor(v);
    // A new pay type: the old price history (e.g. milk rates) no longer
    // applies and must not be read as a salary.
    if (before.isNotEmpty && before.first.kind != v.kind) {
      await _db.resetRates(v.id!);
    }
    await _reloadVendors();
    notifyListeners();
  }

  /// A new usual quantity, paid leaves or working days count from the bill
  /// running now; bills before it keep what they were made with.
  Vendor _keepOldTerms(Vendor old, Vendor v) {
    if (old.kind != v.kind) return v.copyWith(oldTerms: const []);
    final same = old.defaultQty == v.defaultQty &&
        old.paidLeaves == v.paidLeaves &&
        old.weeklyOff == v.weeklyOff &&
        old.workDays == v.workDays &&
        old.paysDaily == v.paysDaily &&
        old.dayBase == v.dayBase;
    if (same) return v;
    final pm = currentPeriodMonth(old);
    final start = periodFor(old, pm.year, pm.month).start;
    final until = ymd(DateTime(start.year, start.month, start.day - 1));
    // No earlier bill, or this bill's old terms already kept by an earlier edit.
    if (old.startDate.compareTo(ymd(start)) >= 0 ||
        old.oldTerms.any((t) => t.until.compareTo(until) >= 0)) {
      return v;
    }
    return v.copyWith(oldTerms: [
      ...old.oldTerms,
      VendorTerms(until, old.defaultQty, old.paidLeaves, old.weeklyOff, old.workDays,
          paysDaily: old.paysDaily, dayBase: old.dayBase),
    ]);
  }

  /// The earliest day a new usual quantity can start: the start of the bill
  /// running now (closed bills never change), or the start date if later.
  DateTime qtyChangeFirstDay(Vendor v) {
    final pm = currentPeriodMonth(v);
    final start = periodFor(v, pm.year, pm.month).start;
    final began = DateTime.parse(v.startDate);
    return began.isAfter(start) ? began : start;
  }

  /// Changes [v]'s usual quantity from [from] on, like a price change: days
  /// before [from] keep the quantity they had. [from] is kept within the
  /// bill running now, from [qtyChangeFirstDay] to today.
  Future<void> setUsualQty(Vendor v, double qty, DateTime from) async {
    final first = qtyChangeFirstDay(v);
    final today = now();
    var f = DateTime(from.year, from.month, from.day);
    if (f.isBefore(first)) f = first;
    if (f.isAfter(today)) f = DateTime(today.year, today.month, today.day);
    final until = ymd(DateTime(f.year, f.month, f.day - 1));
    final before = v.qtyOn(DateTime(f.year, f.month, f.day - 1));
    // Changes from [f] on are replaced by this one.
    final kept = v.oldTerms.where((t) => t.until.compareTo(until) < 0).toList();
    final covering = v.oldTerms.where((t) => t.until.compareTo(until) >= 0).firstOrNull;
    final terms = [
      ...kept,
      // Days before [f] keep their quantity (none to keep from the start date).
      if (until.compareTo(v.startDate) >= 0 &&
          (before != qty || covering?.until == until))
        VendorTerms(until, before, covering?.paidLeaves ?? v.paidLeaves,
            covering?.weeklyOff ?? v.weeklyOff, covering?.workDays ?? v.workDays,
            paysDaily: covering?.paysDaily ?? v.paysDaily,
            dayBase: covering?.dayBase ?? v.dayBase),
    ];
    await _db.updateVendor(v.copyWith(defaultQty: qty, oldTerms: terms));
    await _reloadVendors();
    notifyListeners();
  }

  /// A quantity change from [from] can be removed while it is in the bill
  /// running now; one in a closed bill stays, so that bill doesn't change.
  bool canRemoveQtyChange(Vendor v, String from) =>
      from.compareTo(v.startDate) > 0 && from.compareTo(ymd(qtyChangeFirstDay(v))) >= 0;

  /// Removes the quantity change from [from] (a mistake): those days take
  /// the quantity from before it again, up to the next change.
  Future<void> removeQtyChange(Vendor v, String from) async {
    if (!canRemoveQtyChange(v, from)) return;
    final f = DateTime.parse(from);
    final prevDay = ymd(DateTime(f.year, f.month, f.day - 1));
    final prev = v.qtyOn(DateTime.parse(prevDay));
    final later = v.qtyHistory().where((h) => h.from.compareTo(from) > 0).firstOrNull;
    String? end; // last day this change covered (null: still running)
    if (later != null) {
      final g = DateTime.parse(later.from);
      end = ymd(DateTime(g.year, g.month, g.day - 1));
    }
    // The helper's terms as stretches ending on a day; the last runs on.
    final segs = <VendorTerms>[
      ...v.oldTerms,
      VendorTerms('9999-12-31', v.defaultQty, v.paidLeaves, v.weeklyOff, v.workDays,
          paysDaily: v.paysDaily, dayBase: v.dayBase),
    ];
    void splitAt(String day) {
      final i = segs.indexWhere((t) => t.until.compareTo(day) >= 0);
      if (segs[i].until == day) return;
      final t = segs[i];
      segs.insert(i, VendorTerms(day, t.defaultQty, t.paidLeaves, t.weeklyOff, t.workDays,
          paysDaily: t.paysDaily, dayBase: t.dayBase));
    }

    splitAt(prevDay);
    if (end != null) splitAt(end);
    for (var i = 0; i < segs.length; i++) {
      final t = segs[i];
      if (t.until.compareTo(prevDay) > 0 && (end == null || t.until.compareTo(end) <= 0)) {
        segs[i] = VendorTerms(t.until, prev, t.paidLeaves, t.weeklyOff, t.workDays,
            paysDaily: t.paysDaily, dayBase: t.dayBase);
      }
    }
    // Next to each other with the same terms: one stretch.
    bool same(VendorTerms a, VendorTerms b) =>
        a.defaultQty == b.defaultQty &&
        a.paidLeaves == b.paidLeaves &&
        a.weeklyOff == b.weeklyOff &&
        a.workDays == b.workDays &&
        a.paysDaily == b.paysDaily &&
        a.dayBase == b.dayBase;
    for (var i = segs.length - 2; i >= 0; i--) {
      if (same(segs[i], segs[i + 1])) segs.removeAt(i);
    }
    final last = segs.removeLast();
    await _db.updateVendor(v.copyWith(defaultQty: last.defaultQty, oldTerms: segs));
    await _reloadVendors();
    notifyListeners();
  }

  /// Changes [v]'s price (rate, salary or fixed amount) from [from]. Days
  /// before keep the old price, so past bills don't change. From the start
  /// date (or earlier) it becomes the starting price and later changes go.
  Future<void> setPrice(Vendor v, double value, DateTime from) async {
    final start = DateTime.parse(v.startDate);
    // A helper that never had a price: this is the starting price, for every
    // day (otherwise the days before [from] would stay at ₹0).
    final firstPrice = v.rateChanges.isEmpty &&
        (v.kind == VendorKind.staff ? v.salary : v.rate) == 0;
    if (firstPrice || !from.isAfter(start)) {
      await _db.updateVendor(v.kind == VendorKind.staff
          ? v.copyWith(salary: value)
          : v.copyWith(rate: value));
      await _db.resetRates(v.id!);
    } else {
      await _db.setRateFrom(v.id!, ymd(from), value);
    }
    await _dropSameAsBefore(v.id!);
    await _reloadVendors();
    notifyListeners();
  }

  /// Removes price changes that don't change anything (same as the price
  /// before them), e.g. ₹90 from 27 Nov after ₹90 was moved to 1 Nov.
  Future<void> _dropSameAsBefore(int vendorId) async {
    final v = (await _db.vendors()).firstWhere((x) => x.id == vendorId);
    var prev = v.kind == VendorKind.staff ? v.salary : v.rate;
    final sorted = [...v.rateChanges]..sort((a, b) => a.from.compareTo(b.from));
    for (final c in sorted) {
      if (c.value == prev) {
        await _db.deleteRate(c.id!);
      } else {
        prev = c.value;
      }
    }
  }

  /// Paid-on-delivery helpers: marks [day] as not paid yet (or paid again).
  Future<void> setDayUnpaid(Vendor v, DateTime day, bool unpaid) async {
    final e = entryFor(v, day);
    final view = daysFor(v, periodMonthOf(v, day)).where((d) => d.date == day);
    final status = e?.status ?? (view.isEmpty ? DayStatus.came : view.first.status);
    await _db.setDay(DayEntry(
      vendorId: v.id!,
      date: ymd(day),
      status: status,
      qty: e?.qty ?? (status == DayStatus.came ? v.qtyOn(day) : 0),
      note: e?.note ?? '',
      unpaid: unpaid,
    ));
    await _refreshMonth(ym(day));
    notifyListeners();
  }

  /// Removes one price change (a mistake); the earlier price applies again.
  Future<void> deletePriceChange(RateChange c) async {
    await _db.deleteRate(c.id!);
    await _reloadVendors();
    notifyListeners();
  }

  /// "I paid": money given to [v], recorded on the bill for [periodMonth]
  /// (the running one by default). Advances and month-end payments are the
  /// same thing here; balances carry, so the app sorts out the rest.
  Future<Payment> recordPaid(Vendor v, double amount,
          {DateTime? periodMonth, DateTime? paidOn, String note = ''}) =>
      addPayment(v, periodMonth ?? currentPeriodMonth(v), amount,
          PaymentKind.settlement, note: note, paidOn: paidOn);

  /// Deletes [v]; returns a function that undoes it (everything comes back).
  Future<Future<void> Function()> deleteVendorUndoable(Vendor v) async {
    final binId = await _trashVendor(v);
    _months.clear();
    await _reloadVendors();
    await ensureMonth(now());
    notifyListeners();
    return () => restoreFromBin(binId);
  }

  /// A helper goes to the bin with their days, payments and price history.
  Future<int> _trashVendor(Vendor v) => _db.trashRows(
        'helper',
        '${workPicture(v.presetKey, v.kind)} ${v.fullName(lang)}',
        [
          ('entries', 'vendor_id = ?', [v.id]),
          ('payments', 'vendor_id = ?', [v.id]),
          ('rates', 'vendor_id = ?', [v.id]),
          ('vendors', 'id = ?', [v.id]),
        ],
        at: now(),
      );

  Future<void> deleteVendor(Vendor v) async {
    await _trashVendor(v);
    _months.clear();
    await _reloadVendors();
    await ensureMonth(now());
    notifyListeners();
  }

  // ---- Months ----

  /// Loads [month] and its neighbours. A bill period that starts mid-month
  /// ends in the next month, and a calendar month touches the period that
  /// started the month before, so three months of entries are kept.
  Future<void> ensureMonth(DateTime month) async {
    for (var d = -1; d <= 1; d++) {
      final key = ym(DateTime(month.year, month.month + d));
      if (_months.containsKey(key)) continue;
      _months[key] = _MonthData(
        await _db.entriesForMonth(key),
        await _db.paymentsForMonth(key),
      );
    }
  }

  /// Entries of [month] and the months either side.
  List<DayEntry> _entriesAround(DateTime month) => [
        for (var d = -1; d <= 1; d++)
          ...?_months[ym(DateTime(month.year, month.month + d))]?.entries,
      ];

  Future<void> _refreshMonth(String key) async {
    _months[key] = _MonthData(
      await _db.entriesForMonth(key),
      await _db.paymentsForMonth(key),
    );
  }

  /// True when the bill periods starting in [month] can be computed.
  bool isMonthLoaded(DateTime month) =>
      _months.containsKey(ym(month)) &&
      _months.containsKey(ym(DateTime(month.year, month.month + 1)));

  /// The recorded entry for a day, or null if the day is "as usual".
  DayEntry? entryFor(Vendor v, DateTime day) {
    final data = _months[ym(day)];
    if (data == null) return null;
    final key = ymd(day);
    for (final e in data.entries) {
      if (e.vendorId == v.id && e.date == key) return e;
    }
    return null;
  }

  // ---- Bill periods ----
  // A "period month" names the bill period that STARTS in that month. For a
  // helper with bill start day 1 it is simply the calendar month.

  /// The period month of the bill running today for [v].
  DateTime currentPeriodMonth(Vendor v) => periodMonthOf(v, now());

  /// Which of [v]'s periods to show when the user looks at calendar month
  /// [month] (Bills list): the one starting in that month, except that in the
  /// current month, before the start day, it is the bill still running.
  DateTime periodMonthInView(Vendor v, DateTime month) {
    final today = now();
    if (month.year == today.year &&
        month.month == today.month &&
        today.day < v.billStartDay) {
      return DateTime(month.year, month.month - 1);
    }
    return DateTime(month.year, month.month);
  }

  /// Day views of the period starting in [periodMonth].
  List<DayView> daysFor(Vendor v, DateTime periodMonth) {
    final p = periodFor(v, periodMonth.year, periodMonth.month);
    return buildDays(
      vendor: v,
      year: periodMonth.year,
      month: periodMonth.month,
      entries: _entriesAround(p.end),
      upTo: _cutoff(p.end),
    );
  }

  /// Bills count up to today while running and to the end when finished.
  DateTime _cutoff(DateTime end) {
    final today = now();
    return end.isBefore(today) ? end : today;
  }

  MonthBill billFor(Vendor v, DateTime periodMonth) {
    final p = periodFor(v, periodMonth.year, periodMonth.month);
    return computeBill(
      vendor: v,
      year: periodMonth.year,
      month: periodMonth.month,
      entries: _entriesAround(p.end),
      payments: _months[p.key]?.payments ?? const [],
      upTo: _cutoff(p.end),
      wholeRupees: wholeRupees,
    );
  }

  /// The bill running today.
  MonthBill currentBill(Vendor v) => billFor(v, currentPeriodMonth(v));

  /// The whole bill for the period, counting the days still to come as
  /// usual (staff present, the usual quantity, leaves already marked kept).
  /// Same as [billFor] once the period is over. Dhobi and on-demand visits
  /// can't be guessed, so they stay at what was earned.
  MonthBill expectedBillFor(Vendor v, DateTime periodMonth) {
    final p = periodFor(v, periodMonth.year, periodMonth.month);
    return computeBill(
      vendor: v,
      year: periodMonth.year,
      month: periodMonth.month,
      entries: _entriesAround(p.end),
      payments: _months[p.key]?.payments ?? const [],
      upTo: p.end,
      wholeRupees: wholeRupees,
    );
  }

  /// Delivery amounts ahead are a guess (the quantity can change): shown
  /// as "about". Salary and fixed amounts are known.
  bool expectedIsEstimate(Vendor v) =>
      v.kind == VendorKind.delivery && !(v.isVisit && v.workDays == 0 && v.weeklyOff == 0);

  /// All helpers' bills shown for calendar month [month]: the whole month
  /// expected, earned up to today, paid, and still owed now.
  ({double expected, double earned, double paid, double owed, bool estimate, bool running})
      helpersMonth(DateTime month) {
    double expected = 0, earned = 0, paid = 0, owed = 0;
    var estimate = false, running = false;
    final n = now();
    final today = DateTime(n.year, n.month, n.day);
    for (final v in vendors) {
      final pm = periodMonthInView(v, month);
      final b = billFor(v, pm);
      final whole = expectedBillFor(v, pm);
      final e = b.gross + b.extrasTotal;
      final x = whole.gross + whole.extrasTotal;
      if (e <= 0 && x <= 0) continue;
      earned += e;
      expected += x;
      paid += paymentsFor(v, pm)
              .where((p) => p.kind != PaymentKind.extra)
              .fold(0.0, (a, p) => a + p.amount) +
          b.paidDaily;
      final left = b.due + previousBalanceFor(v, pm);
      if (left > 0) owed += left;
      if (x > e) {
        running = true;
        if (expectedIsEstimate(v)) estimate = true;
      } else if (!periodFor(v, pm.year, pm.month).end.isBefore(today)) {
        running = true;
      }
    }
    return (
      expected: roundRupees(expected),
      earned: roundRupees(earned),
      paid: roundRupees(paid),
      owed: roundRupees(owed),
      estimate: estimate,
      running: running,
    );
  }

  /// Day-by-day amounts for one helper in CALENDAR month [month].
  /// What today adds to this helper's bill (₹), for the Today cards.
  double todayAmount(Vendor v) {
    final t = now();
    final a = dayItemsFor(v, t)[t.day]?.amount ?? 0;
    return wholeRupees ? a.roundToDouble() : a; // "₹167", not "₹166.67"

  }

  Map<int, DayItem> dayItemsFor(Vendor v, DateTime month) {
    return dayItems(
      vendor: v,
      year: month.year,
      month: month.month,
      entries: _entriesAround(month),
      upTo: _cutoff(DateTime(month.year, month.month + 1, 0)),
    );
  }

  /// What the month cost (before advances and payments), across helpers.
  /// For months before any helper started this is 0.
  double helperSpend(Vendor v, DateTime month) {
    final charges = dayItemsFor(v, month).values.fold(0.0, (sum, day) => sum + day.amount);
    final key = ym(month);
    final extras = _months.values.expand((m) => m.payments).where((p) =>
        p.vendorId == v.id && p.kind == PaymentKind.extra && p.date.startsWith(key));
    // Rounded like the bills (whole rupees when that's on), so Reports and
    // budgets show the same ₹4,833 as the bill, not ₹4,833.33.
    // A discount bigger than the month's charges is ₹0 spent, not less.
    final total = charges + extras.fold(0.0, (sum, p) => sum + p.amount);
    return money(total < 0 ? 0 : total);
  }

  /// How this month's spending is likely to end, as of [today]. Bills,
  /// EMIs and rent are paid once (often early in the month), so they are
  /// counted as they are, plus the ones still due this month; helpers at
  /// their whole month; and only everyday spending (expenses and groceries)
  /// is stretched to the month's end. Null in the first week: too little to
  /// go on.
  double? projectedSpend(DateTime today) {
    if (today.day < 7) return null;
    final month = DateTime(today.year, today.month);
    final key = ymd(month).substring(0, 7);
    double fixed = 0, everyday = grocerySpend(groceries, month);
    for (final e in expenses) {
      if (e.category == cardRepay || !e.date.startsWith(key)) continue;
      if (e.billId != null) {
        fixed += e.amount;
      } else {
        everyday += e.amount;
      }
    }
    for (final b in bills) {
      if (b.isCard || b.isCardEmi || loanDone(b)) continue;
      final due = b.nextDue(today);
      if (due.year == today.year && due.month == today.month) {
        fixed += b.partTotal > 0 ? billLeft(b) : b.amount;
      }
    }
    final days = daysInMonth(today.year, today.month);
    return roundRupees(fixed + helpersMonth(month).expected + everyday / today.day * days);
  }

  double totalSpend(DateTime month) {
    double sum = 0;
    for (final v in vendors) {
      sum += helperSpend(v, month);
    }
    sum += grocerySpend(groceries, month);
    sum += expenseSpend(expenses, month);
    return roundRupees(sum);
  }

  /// Cash actually handed to helpers with a payment dated in [month]
  /// (salary, advances, part payments), whichever bill it went to.
  double helperPaidIn(DateTime month) {
    final key = ym(month);
    final sum = _months.values
        .expand((m) => m.payments)
        .where((p) => p.kind != PaymentKind.extra && p.date.startsWith(key))
        .fold(0.0, (a, p) => a + p.amount);
    // Paid on delivery: no payment is written; each day of this calendar
    // month knows what was paid on the spot.
    double daily = 0;
    for (final v in vendors.where((v) => v.paysDaily)) {
      daily += dayItemsFor(v, month).values.fold(0.0, (a, i) => a + i.paidOnSpot);
    }
    return roundRupees(sum + daily);
  }

  /// All money that actually left your hands in [month]: helper payments,
  /// paid bills, purchases, card bill payments and paid grocery lists.
  /// Purchases put on a card count when the card bill is paid instead.
  double paidOutIn(DateTime month) {
    final key = ym(month);
    final spent = expenses
        .where((e) => e.method != 'card' && e.date.startsWith(key))
        .fold(0.0, (a, e) => a + e.amount);
    final groc = groceries
        .where((g) => g.paid && g.spendDate.startsWith(key))
        .fold(0.0, (a, g) => a + g.amount);
    return roundRupees(helperPaidIn(month) + spent + groc);
  }

  /// Loads several months at once (reports).
  Future<void> ensureMonths(Iterable<DateTime> months) async {
    var changed = false;
    for (final m in months) {
      if (!isMonthLoaded(m)) {
        await ensureMonth(m);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// What is due on the bills running today.
  /// Everything owed today, including earlier unpaid bills and helpers who
  /// have stopped coming but still have money due. Credit on one helper
  /// never lowers what is owed to another.
  double totalDueNow() {
    double sum = 0;
    for (final v in vendors) {
      final due = outstandingFor(v);
      if (due > 0) sum += due;
    }
    sum += groceryUnpaid(groceries);
    return roundRupees(sum);
  }

  /// Household bills (not cards, not finished loans) still to pay now.
  List<RecurringBill> get unpaidHouseholdBills =>
      billsDue.where((b) => !b.isCard && !b.isCardEmi && !loanDone(b)).toList();

  /// Card bills that are out and not fully paid.
  List<RecurringBill> get unpaidCards =>
      cards.where((c) => cardNow(c).state == CardState.due).toList();

  /// What the household bills and card bills still need.
  double billsDueNow() => roundRupees(
      unpaidHouseholdBills.fold(0.0, (a, b) => a + (b.partTotal > 0 ? billLeft(b) : b.amount)) +
          unpaidCards.fold(0.0, (a, c) => a + cardNow(c).left));

  /// Everything still to pay: helpers, groceries, bills, EMIs and cards.
  /// The ONE "due" figure every screen shows.
  double allDueNow() => roundRupees(totalDueNow() + billsDueNow());

  /// What is due on the bills shown for calendar month [month].
  double totalDue(DateTime month) {
    double sum = 0;
    for (final v in vendors) {
      final pm = periodMonthInView(v, month);
      final due = billFor(v, pm).due + previousBalanceFor(v, pm);
      if (due > 0) sum += due;
    }
    return roundRupees(sum);
  }

  double dhobiPendingFor(Vendor v) => dhobiPending(v, _dhobiAll[v.id] ?? const []);

  List<Payment> paymentsFor(Vendor v, DateTime month) =>
      (_months[ym(month)]?.payments ?? const [])
          .where((p) => p.vendorId == v.id)
          .toList();

  // ---- Recording ----

  Future<void> setDay(Vendor v, DateTime day, DayStatus status,
      {double? qty, String note = '', bool? unpaid}) async {
    final before = entryFor(v, day);
    await _db.setDay(DayEntry(
      vendorId: v.id!,
      date: ymd(day),
      status: status,
      qty: qty ?? (status == DayStatus.came ? v.qtyOn(day) : 0),
      unpaid: unpaid ?? before?.unpaid ?? false,
      note: note,
    ));
    await _refreshMonth(ym(day));
    notifyListeners();
  }

  /// Saves many days at once (one transaction). Returns what to undo.
  Future<BulkUndo> markDays(List<DayEntry> entries, {String? earlierStart}) async {
    final undo = await _db.setDays(entries, earlierStart: earlierStart);
    await _refreshSlots(undo);
    return undo;
  }

  /// Restores exactly what [markDays] replaced.
  Future<void> undoMarkDays(BulkUndo undo) async {
    await _db.undoDays(undo);
    await _refreshSlots(undo);
  }

  Future<void> _refreshSlots(BulkUndo undo) async {
    if (undo.starts.isNotEmpty) await _reloadVendors();
    final months = {for (final s in undo.slots) s.date.substring(0, 7)};
    for (final m in months) {
      if (_months.containsKey(m)) await _refreshMonth(m);
    }
    notifyListeners();
  }

  Future<void> clearDay(Vendor v, DateTime day) async {
    await _db.clearDay(v.id!, ymd(day));
    await _refreshMonth(ym(day));
    notifyListeners();
  }

  /// Returns the new entry's id (its bundle photo is named after it).
  Future<int> addDhobi(Vendor v, DayStatus status, double pieces,
      {String note = '', Map<String, double> items = const {}}) async {
    final today = now();
    final prices = status == DayStatus.given
        ? (items.isEmpty
            ? {'': priceOn(v, today)}
            : {for (final k in items.keys) k: dhobiRate(v, k, today)})
        : const <String, double>{};
    final id = await _db.addEntry(DayEntry(
      vendorId: v.id!,
      date: ymd(today),
      status: status,
      qty: pieces,
      note: note,
      items: items,
      itemPrices: prices,
    ));
    _dhobiAll[v.id!] = await _db.entriesForVendor(v.id!);
    await _refreshMonth(ym(today));
    notifyListeners();
    return id;
  }

  /// Removes one dhobi entry (a mistake), with its bundle photo kept aside.
  Future<void> deleteDhobiEntry(Vendor v, DayEntry e) async {
    await _db.deleteEntryById(e.id!);
    _dhobiAll[v.id!] = await _db.entriesForVendor(v.id!);
    await _refreshMonth(e.date.substring(0, 7));
    notifyListeners();
  }

  /// Redraw after something outside the data changed (a new photo).
  void notifyAll() => notifyListeners();

  /// Every given / returned entry for a dhobi helper, newest first.
  List<DayEntry> dhobiEntriesFor(Vendor v) =>
      [...(_dhobiAll[v.id] ?? const <DayEntry>[])]
        ..sort((a, b) => b.date.compareTo(a.date) != 0
            ? b.date.compareTo(a.date)
            : (b.id ?? 0).compareTo(a.id ?? 0));

  /// Saves a payment and returns it (with its id, for Undo).
  Future<Payment> addPayment(Vendor v, DateTime month, double amount,
      PaymentKind kind,
      {String note = '', DateTime? paidOn}) async {
    final p = Payment(
      vendorId: v.id!,
      date: ymd(paidOn ?? now()),
      amount: amount,
      kind: kind,
      month: ym(month),
      note: note,
    );
    final id = await _db.addPayment(p);
    await _refreshMonth(ym(month));
    notifyListeners();
    return Payment(
        id: id, vendorId: p.vendorId, date: p.date, amount: p.amount,
        kind: p.kind, month: p.month, note: p.note);
  }

  /// How many advances and payments [v] has, in any period.
  Future<int> paymentCount(Vendor v) => _db.paymentCount(v.id!);

  /// Every helper payment ever saved (for the payment history list).
  Future<List<Payment>> allHelperPayments() => _db.allPayments();

  /// Changes a saved helper payment; the bill it went to stays the same.
  Future<void> updatePayment(Payment p) async {
    await _db.updatePayment(p);
    await _refreshMonth(p.month);
    notifyListeners();
  }

  /// Puts back a payment removed by mistake (Undo).
  Future<void> restorePayment(Payment p) async {
    final binId = _paymentBin.remove(p.id);
    if (binId != null) return restoreFromBin(binId);
    await _db.addPayment(p);
    await _refreshMonth(p.month);
    notifyListeners();
  }

  /// Payment id → its Deleted items entry, so Undo puts back the same row.
  final Map<int?, int> _paymentBin = {};

  /// Removed payments go to Deleted items; [toBin] false is for Undo of a
  /// payment just recorded, which should simply vanish.
  Future<void> deletePayment(Payment p, {bool toBin = true}) async {
    if (toBin) {
      final v = vendors.where((x) => x.id == p.vendorId).firstOrNull;
      _paymentBin[p.id] = await _db.trashRows(
          'payment', '💸 ${rupees(p.amount)} → ${v?.name ?? ''}', [('payments', 'id = ?', [p.id])],
          at: now());
    } else {
      await _db.deletePayment(p.id!);
    }
    await _refreshMonth(p.month);
    notifyListeners();
  }
}
