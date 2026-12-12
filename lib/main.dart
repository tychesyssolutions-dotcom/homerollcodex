import 'package:flutter/foundation.dart' show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:home_widget/home_widget.dart';
import 'package:provider/provider.dart';

import 'app_lock.dart';
import 'app_state.dart';
import 'reminder.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'strings.dart';
import 'theme.dart';
import 'widget_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled Noto fonts' licence, shown under About → Licences.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
        ['Noto Sans, Noto Sans Telugu, Noto Sans Devanagari'],
        await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final state = await AppState.load();
  // The widget's 🎤 button opens the app on the daily check-in, whether the
  // app was closed or already running.
  void fromWidget(Uri? uri) {
    if (uri?.host == 'checkin') state.showCheckIn();
  }
  HomeWidget.initiallyLaunchedFromHomeWidget().then(fromWidget);
  HomeWidget.widgetClicked.listen(fromWidget);
  // Tapping the daily reminder opens the Today screen.
  Reminder.onTap = state.showToday;
  if (await Reminder.launchedFromReminder()) state.showToday();
  // Widget taps run in the background and write to the same database.
  await HomeWidget.registerInteractivityCallback(widgetCallback);
  runApp(ChangeNotifierProvider.value(value: state, child: const GharHisabApp()));
}

class GharHisabApp extends StatefulWidget {
  const GharHisabApp({super.key});

  @override
  State<GharHisabApp> createState() => _GharHisabAppState();
}

class _GharHisabAppState extends State<GharHisabApp> with WidgetsBindingObserver {
  /// App lock: covered until the phone's fingerprint / screen lock is used.
  late bool _locked;
  DateTime? _pausedAt;
  /// The Homeroll splash, shown for a moment when the app opens.
  bool _splash = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = context.read<AppState>().lockEnabled;
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _splash = false);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final state = context.read<AppState>();
    if (s == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (s == AppLifecycleState.resumed) {
      // Lock again after a minute away (short trips to WhatsApp or the
      // share sheet don't ask again).
      if (state.lockEnabled && AppLock.shouldRelock(_pausedAt, DateTime.now())) {
        setState(() => _locked = true);
      }
      _pausedAt = null;
      state.reloadFromDb();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return MaterialApp(
      title: 'Homeroll',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(state.lang),
      darkTheme: buildTheme(state.lang, dark: true),
      themeMode: switch (state.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      // Large text mode: 25% bigger on top of the phone's own setting.
      builder: (context, child) {
        // Light or dark: every colour in the app reads this, and a change
        // rebuilds everything underneath.
        final dark = Theme.of(context).brightness == Brightness.dark;
        AppColors.dark = dark;
        // The lock screen sits on top, so whatever was open is still there
        // after unlocking.
        // Keep every screen above the phone's navigation bar (Android 15
        // draws apps edge to edge, which hid bottom buttons like Save).
        Widget page = Stack(
          key: ValueKey(dark),
          children: [
            ColoredBox(
              color: AppColors.ground,
              child: SafeArea(top: false, child: child!),
            ),
            if (_locked && state.lockEnabled)
              LockScreen(onUnlocked: () => setState(() => _locked = false)),
          ],
        );
        page = NavigatorPopHandler(
          enabled: _locked && state.lockEnabled,
          onPopWithResult: (_) {},
          child: page,
        );
        // Tablets and wide windows: keep screens a readable width in the
        // middle instead of stretching buttons and cards edge to edge.
        final wide = MediaQuery.sizeOf(context).width;
        if (wide > 900) {
          final mq = MediaQuery.of(context);
          const w = 840.0;
          page = ColoredBox(
            color: AppColors.ground,
            child: Center(
              child: SizedBox(
                width: w,
                child: MediaQuery(data: mq.copyWith(size: Size(w, mq.size.height)), child: page),
              ),
            ),
          );
        }
        final scriptBoost = switch (state.lang) { 'te' => 1.08, 'hi' => 1.04, _ => 1.0 };
        final mult = (state.largeText ? 1.25 : 1.0) * scriptBoost;
        final mq = MediaQuery.of(context);
        // The phone's font size × Large text × the script boost, up to
        // [maxTextScale]: "Largest" on the phone with Large text on would
        // otherwise be about 2.7× and break the screens.
        final scale = textScaleFor(mq.textScaler.scale(1), mult);
        if (scale == mq.textScaler.scale(1)) return page;
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
          child: page,
        );
      },
      locale: Locale(state.lang),
      supportedLocales: supportedLangs.map(Locale.new).toList(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: _splash
          ? SplashView(lang: state.lang)
          : state.onboarded
              ? const HomeShell()
              : const OnboardingScreen(),
    );
  }
}

/// The largest text size the screens are built and tested for.
const maxTextScale = 1.5;

/// The phone's text size times the app's own, capped at [maxTextScale].
double textScaleFor(double phone, double app) {
  final want = phone * app;
  return want > maxTextScale ? maxTextScale : want;
}
