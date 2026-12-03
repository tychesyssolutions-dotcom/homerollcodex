// Home-screen widget: what it shows and what a tap does.
//
// All logic lives here in Dart. The native side (TodayWidgetProvider.kt) only
// draws the strings saved below and sends taps back to [widgetCallback],
// which runs in a background isolate, writes to the same SQLite database as
// the app, and redraws the widget.

import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'billing.dart';
import 'db.dart';
import 'grocery.dart';
import 'app_state.dart';
import 'models.dart';
import 'reminder.dart';
import 'strings.dart';
import 'theme.dart' show rupees;
import 'numbers.dart';

const widgetProvider = 'com.tychesys.homeroll.TodayWidgetProvider';
const widgetMaxButtons = 4;

/// One button on the widget.
class WidgetButton {
  const WidgetButton(this.vendorId, this.name, this.done, this.status);
  final int vendorId;
  final String name;

  /// True when the helper came / is present today.
  final bool done;

  /// "Came ✓" or "Tap to mark", in the app language.
  final String status;
}

class WidgetModel {
  const WidgetModel(this.date, this.title, this.total, this.buttons, this.empty);
  final String date; // yyyy-MM-dd the data is for
  final String title;
  final String total;
  final List<WidgetButton> buttons;

  /// Shown when there are no helpers to mark.
  final String? empty;
}

/// Today's effective status: the recorded entry, else the "as usual" default.
DayStatus todayStatus(Vendor v, DayEntry? entry, DateTime today) {
  if (entry != null) return entry.status;
  final off = (v.kind == VendorKind.staff || v.kind == VendorKind.delivery) &&
      v.isOffDay(today);
  return off ? DayStatus.holiday : DayStatus.came;
}

/// What a widget tap does: deliveries toggle came/skipped, staff toggle
/// present/absent. Going back to "came" clears the entry when "as usual"
/// already means came, so the day returns to normal rather than being pinned.
({bool clear, DayStatus? set}) widgetToggle(
    Vendor v, DayEntry? entry, DateTime today) {
  final now = todayStatus(v, entry, today);
  final asUsual = todayStatus(v, null, today);
  // Weekly off: tapping toggles "came on the off day" and back to off,
  // never absent.
  if (asUsual == DayStatus.holiday && v.kind == VendorKind.staff) {
    return now == DayStatus.came
        ? (clear: true, set: null)
        : (clear: false, set: DayStatus.came);
  }
  if (now == DayStatus.came) return (clear: false, set: DayStatus.skipped);
  if (entry != null && asUsual == DayStatus.came) {
    return (clear: true, set: null);
  }
  return (clear: false, set: DayStatus.came);
}

/// Builds what the widget shows. Pure: tested without a device.
WidgetModel buildWidgetModel({
  required List<Vendor> vendors,
  required List<DayEntry> entries,
  required List<Payment> payments,
  required DateTime today,
  required String lang,
  List<GroceryList> groceries = const [],
  bool wholeRupees = false,
  bool hideAmounts = false,
}) {
  String l(String k) => tr(lang, k);
  final key = ymd(today);
  final active = vendors.where((v) => v.active).toList();

  // Same total as the app: running bills plus earlier unpaid balances,
  // including helpers who stopped but are still owed money.
  double due = 0;
  for (final v in vendors) {
    final pm = periodMonthOf(v, today);
    final b = computeBill(
        vendor: v, year: pm.year, month: pm.month,
        entries: entries, payments: payments, upTo: today,
        wholeRupees: wholeRupees);
    final owed = b.due +
        previousBalance(vendor: v, periodMonth: pm,
            entries: entries, payments: payments, today: today,
            wholeRupees: wholeRupees);
    if (owed > 0) due += owed;
  }

  due += groceryUnpaid(groceries);

  final buttons = <WidgetButton>[];
  for (final v in active) {
    if (buttons.length == widgetMaxButtons) break;
    if (v.kind != VendorKind.delivery && v.kind != VendorKind.staff) continue;
    if (DateTime.parse(v.startDate).isAfter(today)) continue;
    if (!v.worksOn(today)) continue; // stopped coming
    final entry = entries.where((e) => e.vendorId == v.id && e.date == key);
    final st = todayStatus(v, entry.isEmpty ? null : entry.first, today);
    final done = st == DayStatus.came;
    buttons.add(WidgetButton(v.id!, v.fullName(lang), done,
        done ? l('widgetCame') : l('widgetTapToMark')));
  }

  return WidgetModel(
    key,
    l('widgetTitle'),
    // With the app lock on, money isn't shown on the home screen.
    hideAmounts
        ? l('widgetLocked')
        : '${l('dueSoFar')}: ${rupees(roundRupees(due))}',
    buttons,
    buttons.isEmpty ? l('widgetEmpty') : null,
  );
}

/// Reads the database, saves the widget's strings and redraws it. Also arms
/// a redraw just after midnight, when "today" changes.
Future<void> refreshHomeWidget(AppDb db,
    {required String lang,
    DateTime? now,
    bool wholeRupees = true,
    bool hideAmounts = false}) async {
  final today = now ?? DateTime.now();
  final vendors = await db.vendors();
  // All history: balances carry from bill to bill.
  final entries = await db.allEntries();
  final payments = await db.allPayments();
  final model = buildWidgetModel(
      vendors: vendors, entries: entries, payments: payments, groceries: await db.groceryLists(),
      today: today, lang: lang, wholeRupees: wholeRupees,
      hideAmounts: hideAmounts);

  await HomeWidget.saveWidgetData<String>('w_date', model.date);
  await HomeWidget.saveWidgetData<String>('w_title', model.title);
  await HomeWidget.saveWidgetData<String>('w_total', model.total);
  await HomeWidget.saveWidgetData<String>('w_empty', model.empty);
  await HomeWidget.saveWidgetData<String>('w_count', '${model.buttons.length}');
  for (var i = 0; i < widgetMaxButtons; i++) {
    final b = i < model.buttons.length ? model.buttons[i] : null;
    await HomeWidget.saveWidgetData<String>('w_id$i', b == null ? null : '${b.vendorId}');
    await HomeWidget.saveWidgetData<String>('w_name$i', b?.name);
    await HomeWidget.saveWidgetData<String>('w_status$i', b?.status);
    await HomeWidget.saveWidgetData<bool>('w_done$i', b?.done);
  }
  await HomeWidget.updateWidget(qualifiedAndroidName: widgetProvider);

  // Inexact is fine: the provider asks for a refresh when the date is stale.
  final midnight = DateTime(today.year, today.month, today.day + 1, 0, 1);
  try {
    await HomeWidget.scheduleWidgetUpdates([midnight],
        qualifiedAndroidName: widgetProvider);
  } catch (e) {
    debugPrint('Widget schedule failed: $e');
  }
}

/// Runs in a background isolate for widget taps, the midnight refresh and
/// clock/timezone changes. Must be a top-level function.
@pragma('vm:entry-point')
Future<void> widgetCallback(Uri? uri) async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // pick up settings the app changed
  final lang = prefs.getString('lang') ?? 'en';
  final db = await AppDb.open();
  final today = DateTime.now();

  switch (uri?.host) {
    case 'toggle':
      final id = parseIntAny(uri!.queryParameters['id'] ?? '');
      final v = (await db.vendors()).where((v) => v.id == id).firstOrNull;
      if (v != null) {
        final key = ymd(today);
        final found = (await db.entriesForVendor(v.id!)).where((e) => e.date == key);
        final action = widgetToggle(v, found.isEmpty ? null : found.first, today);
        if (action.clear) {
          await db.clearDay(v.id!, key);
        } else {
          await db.setDay(DayEntry(
            vendorId: v.id!,
            date: key,
            status: action.set!,
            qty: action.set == DayStatus.came ? v.defaultQty : 0,
          ));
        }
      }
      break;
    case 'timechanged':
      // The reminder is stored as an absolute time; recompute 8:30 PM local.
      if (prefs.getBool('reminderOn') ?? false) {
        await Reminder.schedule(
          hour: prefs.getInt('reminderHour') ?? 20,
          minute: prefs.getInt('reminderMinute') ?? 30,
          lang: lang,
        );
      }
      final state = AppState(db, prefs);
      state.now = () => today;
      await state.reloadFromDb();
      await state.syncAlerts();
      break;
  }
  await refreshHomeWidget(db,
      lang: lang,
      now: today,
      wholeRupees: prefs.getBool('wholeRupees') ?? true,
      hideAmounts: prefs.getBool('lockEnabled') ?? false);
}
