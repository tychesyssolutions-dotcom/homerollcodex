import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import 'splash_screen.dart' show HomerollIcon;

const appVersion = '1.0.0';

/// About Homeroll: what it is, the privacy promise, the disclaimer and the
/// licences of what it is built with.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    // Each promise as a tile: a coloured picture and one line.
    Widget promise(String emoji, Color tint, String text) => Container(
          padding: const EdgeInsets.all(14),
          decoration: AppDecor.card(radius: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: tint.withValues(alpha: AppColors.dark ? 0.25 : 0.14),
                    borderRadius: BorderRadius.circular(14)),
                child: Text(emoji, style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(text, style: const TextStyle(fontSize: 15.5, height: 1.5))),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(l('aboutTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // A saffron header, like the money card: this page is about the app
          // itself, so it looks different from every settings section.
          HeroCard(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 8)),
                    ],
                  ),
                  child: const HomerollIcon(size: 80),
                ),
                const SizedBox(height: 14),
                const Text('Homeroll',
                    style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: Colors.white)),
                const SizedBox(height: 2),
                Text(l('tagline').replaceAll('\n', ' '),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.gold)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999)),
                  child: Text('${l('version')} $appVersion',
                      style: const TextStyle(fontSize: 13, color: Color(0xFFFFF8EF))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text(l('aboutPrivacy'),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ),
          promise('📱', AppColors.success, l('aboutP1')),
          const SizedBox(height: 10),
          promise('🚫', AppColors.warn, l('aboutP2')),
          const SizedBox(height: 10),
          promise('📤', AppColors.primary, l('aboutP3')),
          const SizedBox(height: 10),
          promise('🎤', const Color(0xFF2F6DB5), l('aboutP4')),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.warnSoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE3B77D)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(l('disclaimer'),
                      style: TextStyle(fontSize: 14.5, height: 1.55, color: AppColors.warnText)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          // The licences must be reachable (open-source terms), but they are
          // for the curious: a quiet link at the very end.
          Center(
            child: TextButton.icon(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: 'Homeroll',
                applicationVersion: appVersion,
                applicationIcon: const Padding(
                  padding: EdgeInsets.all(12),
                  child: HomerollIcon(size: 56),
                ),
              ),
              icon: Icon(Icons.description_outlined, size: 18, color: AppColors.muted),
              label: Text(l('licencesLink'),
                  style: TextStyle(fontSize: 14, color: AppColors.muted)),
            ),
          ),
          Center(
            child: SelectableText('${l('contactUs')}: hello@tychesys.com',
                style: TextStyle(fontSize: 14, color: AppColors.ink)),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(l('madeFor'),
                style: TextStyle(fontSize: 13, color: AppColors.muted)),
          ),
        ],
      ),
    );
  }
}
