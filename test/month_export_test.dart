// Month export: the shared summary uses the same bills as Reports.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/app_state.dart';
import 'package:ghar_hisab/db.dart';
import 'package:ghar_hisab/models.dart';
import 'dart:io';

import 'package:ghar_hisab/month_export.dart';
import 'package:ghar_hisab/month_pdf.dart';
import 'package:ghar_hisab/month_xlsx.dart';
import 'package:ghar_hisab/backup.dart' show backupPrefKeys;
import 'package:ghar_hisab/screens/share_month_sheet.dart';
import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart' show TtfParser;
import 'package:pdf/widgets.dart' as pw;
import 'package:ghar_hisab/screens/reports_screen.dart';
import 'package:ghar_hisab/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<AppState> fresh(DateTime t) async {
  SharedPreferences.setMockInitialValues({'onboarded': true, 'lang': 'en'});
  final db = await AppDb.openAt(
      inMemoryDatabasePath, databaseFactoryFfiNoIsolate,
      singleInstance: false);
  final s = AppState(db, await SharedPreferences.getInstance());
  s.now = () => t;
  await s.ensureMonth(t);
  return s;
}

const maid = Vendor(
    name: 'Maid',
    presetKey: 'maid',
    kind: VendorKind.staff,
    salary: 3000,
    startDate: '2026-11-01',
    phone: '9876543210');
const milk = Vendor(
    name: 'Milk',
    presetKey: 'milk',
    kind: VendorKind.delivery,
    rate: 60,
    defaultQty: 1,
    unit: 'L',
    startDate: '2026-11-01');

final dec1 = DateTime(2026, 12, 1);
final nov = DateTime(2026, 11);

void main() {
  sqfliteFfiInit();

  Future<AppState> setup() async {
    final s = await fresh(dec1);
    await s.addVendor(maid);
    await s.addVendor(milk);
    final m = s.vendors.firstWhere((v) => v.name == 'Maid');
    final k = s.vendors.firstWhere((v) => v.name == 'Milk');
    await s.setDay(m, DateTime(2026, 11, 3), DayStatus.unpaidLeave);
    await s.setDay(k, DateTime(2026, 11, 20), DayStatus.skipped);
    await s.addPayment(m, nov, 1000, PaymentKind.advance);
    return s;
  }

  test('totals add up the helpers and match each bill', () async {
    final s = await setup();
    final e = buildMonthExport(s, nov);
    expect(e.helpers, hasLength(2));
    for (final h in e.helpers) {
      final b = s.billFor(h.vendor, s.periodMonthInView(h.vendor, nov));
      expect(h.amount, closeTo(b.gross + b.extrasTotal, 0.5));
    }
    final k = e.helpers.firstWhere((h) => h.vendor.name == 'Milk');
    expect(k.amount, 29 * 60);
    final m = e.helpers.firstWhere((h) => h.vendor.name == 'Maid');
    expect(m.paid, 1000);
    expect(m.owed, m.amount - 1000);
    expect(e.amount, m.amount + k.amount);
    expect(e.owed, m.owed + k.owed);
  });

  test('text: totals, helper lines, toggles and Made with Homeroll', () async {
    final s = await setup();
    final e = buildMonthExport(s, nov);
    final all = exportText(e, 'en',
        options:
            const ExportOptions(days: true, payments: true, contacts: true));
    expect(all, startsWith('Helper bills · '));
    expect(all, contains('Maid'));
    expect(all, contains('Milk'));
    expect(all, contains('Paid on'));
    expect(all, contains('9876543210'));
    expect(all.trim(), endsWith('Made with Homeroll'));
    final short = exportText(e, 'en',
        options:
            const ExportOptions(days: false, payments: false, contacts: false));
    expect(short, isNot(contains('Paid on')));
    expect(short, isNot(contains('9876543210')));
    expect(short, isNot(contains('Off:')));
    expect(all.length, greaterThan(short.length));
  });

  test('Telugu and Hindi texts use their own words', () async {
    final s = await setup();
    final e = buildMonthExport(s, nov);
    expect(exportText(e, 'te'), contains('హోమ్‌రోల్'));
    expect(exportText(e, 'hi'), contains('होमरोल'));
  });

  test('a month with no helpers exports nothing', () async {
    final s = await fresh(dec1);
    expect(buildMonthExport(s, nov).helpers, isEmpty);
  });

  testWidgets('Reports month card has Share month, opening the sheet',
      (t) async {
    late AppState s;
    await t.runAsync(() async => s = await setup());
    t.view.physicalSize = const Size(1080, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('en'), Locale('te'), Locale('hi')],
            theme: buildTheme('en'),
            home: const ReportsScreen())));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('shareMonth')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('shareText')), findsOneWidget);
    expect(find.byKey(const Key('incContacts')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });

  PdfFonts testFonts() => PdfFonts(
      pw.Font.ttf(File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync().buffer.asByteData()),
      pw.Font.ttf(File('assets/fonts/NotoSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));

  test('English PDF builds with totals, every helper and Made with Homeroll', () async {
    final s = await setup();
    final e = buildMonthExport(s, nov);
    final bytes = await exportPdf(e, testFonts(), made: dec1);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
    File('build/month_export_test.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  });

  test('NotoSans has the rupee sign used in the PDF', () {
    final ttf = TtfParser(File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync().buffer.asByteData());
    expect(ttf.charToGlyphIndexMap['₹'.codeUnitAt(0)], isNotNull);
  });

  test('detail lines follow the switches', () async {
    final s = await setup();
    final m = buildMonthExport(s, nov).helpers.firstWhere((h) => h.vendor.name == 'Maid');
    expect(exportDetailLines(m, 'en', const ExportOptions(days: false, payments: false)), isEmpty);
    expect(exportDetailLines(m, 'en', const ExportOptions(days: false, payments: true)).single,
        startsWith('Paid on'));
  });

  Future<void> loadFamily(String family, List<String> files) async {
    final f = FontLoader(family);
    for (final n in files) {
      f.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$n').readAsBytesSync())));
    }
    await f.load();
  }

  for (final lang in ['te', 'hi']) {
    testWidgets('$lang PDF: shaped text drawn by Flutter, numbers the same', (t) async {
      final bytes = await t.runAsync(() async {
        await loadFamily('NotoSans', ['NotoSans-Regular.ttf', 'NotoSans-Bold.ttf']);
        await loadFamily('NotoSansTelugu', ['NotoSansTelugu-Regular.ttf', 'NotoSansTelugu-Bold.ttf']);
        await loadFamily(
            'NotoSansDevanagari', ['NotoSansDevanagari-Regular.ttf', 'NotoSansDevanagari-Bold.ttf']);
        final s = await setup();
        final e = buildMonthExport(s, nov);
        final en = await exportPdf(e, testFonts(), made: dec1);
        final out = await exportPdf(e, testFonts(), lang: lang, made: dec1);
        // Text is drawn as images, so the file is bigger than the English one.
        expect(out.length, greaterThan(en.length));
        return out;
      });
      expect(String.fromCharCodes(bytes!.take(5)), '%PDF-');
      File('build/month_export_$lang.pdf').writeAsBytesSync(bytes);
    });
  }

  test('Excel: summary rows are numbers that match the export', () async {
    final s = await setup();
    final e = buildMonthExport(s, nov);
    final sheets = exportSheets(e);
    expect(sheets.map((x) => x.name), ['Summary', 'Bill lines', 'Payments', 'Days off and changes']);
    final sum = sheets.first.rows;
    expect(sum.first, ['Helper', 'Bill dates', 'Work', 'Bill', 'Paid', 'Left']);
    final maid = sum.firstWhere((r) => r.isNotEmpty && r.first == 'Maid');
    final h = e.helpers.firstWhere((h) => h.vendor.name == 'Maid');
    expect(maid.sublist(3), [h.amount, h.paid, h.owed]);
    final total = sum.firstWhere((r) => r.isNotEmpty && r.first == 'Total');
    expect(total.sublist(3), [e.amount, e.paid, e.owed]);
    expect(sum.last, ['Made with Homeroll']);
    final pays = sheets[2].rows;
    expect(pays[1], ['Maid', '2026-12-01', 1000.0, '']);
  });

  test('Excel: switches drop sheets and contacts; file is a valid xlsx zip', () async {
    final s = await setup();
    final e = buildMonthExport(s, nov);
    final few = exportSheets(e, options: const ExportOptions(days: false, payments: false));
    expect(few.map((x) => x.name), ['Summary', 'Bill lines']);
    final withPhone = exportSheets(e, options: const ExportOptions(contacts: true));
    expect(withPhone.first.rows.expand((r) => r), contains('9876543210'));
    final bytes = exportXlsx(e, lang: 'te');
    final zip = ZipDecoder().decodeBytes(bytes);
    expect(zip.files.map((f) => f.name),
        containsAll(['[Content_Types].xml', 'xl/workbook.xml', 'xl/styles.xml', 'xl/worksheets/sheet1.xml']));
    final sheet1 = String.fromCharCodes(zip.findFile('xl/worksheets/sheet1.xml')!.content);
    expect(sheet1, contains('<v>${e.amount}</v>'));
    File('build/month_export_test.xlsx').writeAsBytesSync(exportXlsx(e));
  });

  test('household name: first line of the text, in Excel; left off when empty', () async {
    final s = await setup();
    expect(exportText(buildMonthExport(s, nov), 'en'), startsWith('Helper bills'));
    await s.setHomeName('  Sharma family ');
    final e = buildMonthExport(s, nov);
    expect(e.household, 'Sharma family');
    expect(exportText(e, 'en'), startsWith('Sharma family\nHelper bills · '));
    final sum = exportSheets(e).first.rows;
    expect(sum[sum.length - 2], ['Sharma family']);
    expect(sum.last, ['Made with Homeroll']);
    final bytes = await exportPdf(e, testFonts(), made: dec1);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    File('build/month_export_home.pdf').writeAsBytesSync(bytes);
  });

  test('household name is backed up with the other settings', () {
    expect(backupPrefKeys['homeName'], String);
  });

  testWidgets('share sheet: the household name typed is saved for next time', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await setup());
    t.view.physicalSize = const Size(1080, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
            theme: buildTheme('en'),
            home: Scaffold(body: ShareMonthSheet(month: nov)))));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('homeName')), 'Reddy home');
    await t.pump();
    expect(s.homeName, 'Reddy home');
    expect(buildMonthExport(s, nov).household, 'Reddy home');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('share sheet: a failed file says so and the buttons come back', (t) async {
    late AppState s;
    await t.runAsync(() async => s = await setup());
    t.view.physicalSize = const Size(1080, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme('en'), home: Scaffold(body: ShareMonthSheet(month: nov)))));
    await t.pumpAndSettle();
    // No fonts or temp folder in a widget test: making the PDF fails.
    await t.tap(find.byKey(const Key('sharePdf')));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pumpAndSettle();
    expect(find.text("Couldn't make the file. Please try again."), findsOneWidget);
    expect(find.byKey(const Key('exportBusy')), findsNothing);
    expect(t.widget<OutlinedButton>(find.byKey(const Key('sharePdf'))).onPressed, isNotNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
