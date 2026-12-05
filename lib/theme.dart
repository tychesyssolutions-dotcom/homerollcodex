import 'package:flutter/material.dart';

import 'models.dart';

/// Warm and homely, with large touch targets: easy for the whole family.
/// Every colour has a light and a dark value; [dark] follows the phone
/// (set by the app's root before each build).
class AppColors {
  static bool dark = false;
  static Color _c(int light, int night) => Color(dark ? night : light);

  static Color get primary => _c(0xFF9A4A08, 0xFFB0601C); // deep saffron
  static Color get primarySoft => _c(0xFFFCEBD9, 0xFF3A2716);
  static Color get warn => _c(0xFFB42318, 0xFFF0857A);
  static Color get warnSoft => _c(0xFFFFF3E0, 0xFF3A2A18);
  static Color get warnText => _c(0xFF7A3A06, 0xFFF0B07A);
  static Color get ground => _c(0xFFFBF6EE, 0xFF110D0A); // night: near-black brown
  static Color get card => _c(0xFFFFFFFF, 0xFF2A211A); // night: lifted, clearly a card
  static Color get border => _c(0xFFEFE4D4, 0xFF46382B);
  static Color get line => _c(0xFFE8DCCB, 0xFF4A3D31);
  static Color get divider => _c(0xFFF3EADD, 0xFF2E251E);
  static Color get muted => _c(0xFF6B5E52, 0xFFB8AA9C);
  static Color get ink => _c(0xFF2B2118, 0xFFF3EBE2);
  static Color get whatsapp => _c(0xFF1F7A45, 0xFF2E9E5E);
  static Color get success => _c(0xFF1F5C38, 0xFF6BCB93);
  static Color get successSoft => _c(0xFFE7F3EC, 0xFF1B3125);
  static Color get cream => _c(0xFFFFF8EF, 0xFF2A2119);
  static Color get softRed => _c(0xFFFDECEA, 0xFF3A201D);
  static Color get offSoft => _c(0xFFEDEAE2, 0xFF2B2622);
  /// Calendar: a normal day that counted, and a day with something extra.
  static Color get calDay => _c(0xFFDCE7F5, 0xFF1E2C3E);
  static Color get calDayText => _c(0xFF123257, 0xFFCFE0F5);
  static Color get calWarm => _c(0xFFFBE3CC, 0xFF3A2716);
  /// Text and icons on a primary / success / warn filled button.
  /// Marigold gold: small accents on the saffron card (labels, budget bar).
  static Color get gold => _c(0xFFF3C77A, 0xFFE9B860);
  static Color get onStrong => _c(0xFFFFFFFF, 0xFF16110D);
}

/// The light palette, always: for cards shared as pictures (bill, receipt,
/// grocery list) so they look the same in every chat.
class LightColors {
  static const primary = Color(0xFF9A4A08);
  static const ground = Color(0xFFFBF6EE);
  static const card = Colors.white;
  static const border = Color(0xFFEFE4D4);
  static const divider = Color(0xFFF3EADD);
  static const muted = Color(0xFF6B5E52);
  static const ink = Color(0xFF2B2118);
  static const success = Color(0xFF1F5C38);
  static const warn = Color(0xFFB42318);
  static const cream = Color(0xFFFFF8EF);
  static const softRed = Color(0xFFFDECEA);
}

/// Colour and icon for each kind of helper (calendar dots, card icons).
({Color color, Color soft, IconData icon}) kindStyle(VendorKind k) {
  Color tint(Color c, Color lightSoft) =>
      AppColors.dark ? c.withValues(alpha: 0.20) : lightSoft;
  switch (k) {
    case VendorKind.delivery:
      const c = Color(0xFF2F6DB5);
      return (color: c, soft: tint(c, const Color(0xFFE6EEF8)), icon: Icons.local_drink_outlined);
    case VendorKind.staff:
      return (color: AppColors.primary, soft: AppColors.primarySoft, icon: Icons.person_outline);
    case VendorKind.fixed:
      const c = Color(0xFF1F6F74);
      return (color: c, soft: tint(c, const Color(0xFFE2F2F2)), icon: Icons.newspaper_outlined);
    case VendorKind.dhobi:
      const c = Color(0xFF7E3FA0);
      return (color: c, soft: tint(c, const Color(0xFFF1E8F6)), icon: Icons.iron_outlined);
  }
}

/// Fonts are bundled so Telugu and Hindi look the same on every phone,
/// even offline. Latin text and digits use Noto Sans.
String fontFor(String lang) => switch (lang) {
      'te' => 'NotoSansTelugu',
      'hi' => 'NotoSansDevanagari',
      _ => 'NotoSans',
    };

ThemeData buildTheme(String lang, {bool dark = false}) {
  AppColors.dark = dark;
  final scheme = ColorScheme.fromSeed(
    brightness: dark ? Brightness.dark : Brightness.light,
    seedColor: AppColors.primary,
    onPrimary: Colors.white,
    primary: AppColors.primary,
    surface: AppColors.ground,
    onSurface: AppColors.ink,
  );
  final family = fontFor(lang);
  const fallback = ['NotoSans', 'NotoSansTelugu', 'NotoSansDevanagari'];
  // Telugu and Devanagari have marks above and below the letters; extra
  // line height stops them being clipped or crowding the next line.
  final height = lang == 'te' ? 1.6 : (lang == 'hi' ? 1.55 : 1.35);
  TextStyle? fix(TextStyle? t) => t?.copyWith(
      fontFamily: family, fontFamilyFallback: fallback, height: height,
      color: AppColors.ink);
  final base = dark ? Typography.material2021().white : Typography.material2021().black;
  final text = TextTheme(
    displayLarge: fix(base.displayLarge), displayMedium: fix(base.displayMedium),
    displaySmall: fix(base.displaySmall), headlineLarge: fix(base.headlineLarge),
    headlineMedium: fix(base.headlineMedium), headlineSmall: fix(base.headlineSmall),
    titleLarge: fix(base.titleLarge), titleMedium: fix(base.titleMedium),
    titleSmall: fix(base.titleSmall), bodyLarge: fix(base.bodyLarge?.copyWith(fontSize: 16)),
    bodyMedium: fix(base.bodyMedium?.copyWith(fontSize: 15)), bodySmall: fix(base.bodySmall?.copyWith(fontSize: 13)),
    labelLarge: fix(base.labelLarge), labelMedium: fix(base.labelMedium),
    labelSmall: fix(base.labelSmall),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: family,
    fontFamilyFallback: fallback,
    textTheme: text,
    scaffoldBackgroundColor: AppColors.ground,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.ground,
      foregroundColor: AppColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: dark ? 0 : 3,
      shadowColor: const Color(0x55502D0A),
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: dark ? BorderSide(color: AppColors.border) : BorderSide.none,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: AppColors.card,
      indicatorColor: AppColors.primarySoft,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(
          TextStyle(fontFamily: family, fontFamilyFallback: fallback, fontSize: 12, fontWeight: FontWeight.w600)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        // A little weight: they look pressable, still calm.
        elevation: dark ? 0 : 2,
        shadowColor: const Color(0x99502D0A),
        textStyle: TextStyle(fontFamily: family, fontFamilyFallback: fallback, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: shape,
        foregroundColor: AppColors.ink,
        backgroundColor: AppColors.card,
        side: BorderSide(color: AppColors.line, width: 1.5),
        textStyle: TextStyle(fontFamily: family, fontFamilyFallback: fallback, fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// The premium finish: depth instead of lines.
class AppDecor {
  /// Soft warm shadow under white cards (light); a quiet dark one at night.
  static List<BoxShadow> get shadow => AppColors.dark
      ? const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)]
      : const [
          BoxShadow(color: Color(0x0F502D0A), blurRadius: 2, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x2E502D0A), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -12),
        ];

  /// A white card with the warm shadow (and a hairline at night).
  static BoxDecoration card({double radius = 22, Color? color}) => BoxDecoration(
        color: color ?? AppColors.card,
        // At night a card is lifted: lighter than the ground, a warm
        // hairline, and a faint light top edge.
        gradient: AppColors.dark && color == null
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF30261E), Color(0xFF2A211A)])
            : null,
        borderRadius: BorderRadius.circular(radius),
        border: AppColors.dark ? Border.all(color: AppColors.border) : null,
        boxShadow: shadow,
      );

  /// The deep saffron of the money card.
  static BoxDecoration hero({double radius = 26}) => BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppColors.dark
              ? const [Color(0xFF8A4A16), Color(0xFF6E3305), Color(0xFF4A2203)]
              : const [Color(0xFFB0601C), Color(0xFF9A4A08), Color(0xFF6E3305)],
          stops: const [0, 0.45, 1],
        ),
        boxShadow: [
          BoxShadow(
              color: AppColors.dark ? const Color(0x99000000) : const Color(0xA66E3305),
              blurRadius: 30,
              offset: const Offset(0, 18),
              spreadRadius: -16),
        ],
      );
}

/// The saffron money card: gradient, warm shadow and a faint kolam ring in
/// the corner.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.onTap});
  final Widget child;
  final EdgeInsets padding;

  /// When set, the whole card is one button.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
        decoration: AppDecor.hero(),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            const Positioned(
              right: -46,
              top: -46,
              child: IgnorePointer(
                child: CustomPaint(size: Size(200, 200), painter: _KolamPainter()),
              ),
            ),
            if (onTap == null)
              Padding(padding: padding, child: child)
            else
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
              ),
          ],
        ),
      );
}

class _KolamPainter extends CustomPainter {
  const _KolamPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x38FFD796);
    for (var r = 12.0; r < size.width / 2; r += 12) {
      canvas.drawCircle(c, r, ring);
    }
    final dot = Paint()..color = const Color(0x4DFFD796);
    for (var i = 0; i < 12; i++) {
      final a = i * 3.14159265 / 6;
      canvas.drawCircle(c + Offset.fromDirection(a, 60), 2, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Numbers and ₹ amounts always use Noto Sans so digits stay crisp.
const amountFont = 'NotoSans';

String rupees(double v) {
  final whole = v.roundToDouble() == v;
  final s = whole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  // Indian digit grouping: 1,23,456
  final parts = s.split('.');
  var n = parts[0];
  final neg = n.startsWith('-');
  if (neg) n = n.substring(1);
  String grouped;
  if (n.length <= 3) {
    grouped = n;
  } else {
    final last3 = n.substring(n.length - 3);
    var rest = n.substring(0, n.length - 3);
    final buf = <String>[];
    while (rest.length > 2) {
      buf.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) buf.insert(0, rest);
    grouped = '${buf.join(',')},$last3';
  }
  return '₹${neg ? '-' : ''}$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// A quantity as people say it: 1¼, 1½, ¾ (for showing, not for typing).
String qtyLabel(double q) {
  final whole = q.floor();
  final frac = ((q - whole) * 100).round();
  const marks = {25: '¼', 50: '½', 75: '¾'};
  final m = marks[frac];
  if (m == null) return qtyText(q);
  return whole == 0 ? m : '$whole$m';
}

String qtyText(double q) =>
    q.roundToDouble() == q ? q.toStringAsFixed(0) : q.toString();

/// A picture for each kind of work (the phone's own emoji, so it works
/// offline and adds nothing to the app size).
String workPicture(String presetKey, VendorKind kind) => switch (presetKey) {
      'milk' => '🥛',
      'maid' => '🧹',
      'cook' => '🍳',
      'water' => '💧',
      'newspaper' => '📰',
      'dhobi' => '👕',
      'driver' => '🚗',
      'flowers' => '🌼',
      'gardener' => '🌿',
      'carwash' => '🧽',
      _ => switch (kind) {
          VendorKind.delivery => '📦',
          VendorKind.staff => '🧑',
          VendorKind.fixed => '🗓️',
          VendorKind.dhobi => '👕',
        },
    };

/// Each helper keeps ONE colour everywhere (cards, calendar, reports),
/// chosen from their id so it never changes.
const helperPalette = [
  Color(0xFF2F6DB5), // blue
  Color(0xFFD9822B), // orange
  Color(0xFF2E8B57), // green
  Color(0xFF8E44AD), // purple
  Color(0xFFC0392B), // red
  Color(0xFF16A085), // teal
  Color(0xFFB7950B), // mustard
  Color(0xFFE84393), // pink
  Color(0xFF5D6D7E), // slate
  Color(0xFF6D4C41), // cocoa
];

Color helperColor(int? id) => helperPalette[(id ?? 0) % helperPalette.length];
