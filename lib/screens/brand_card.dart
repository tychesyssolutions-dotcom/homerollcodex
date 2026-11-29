import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../strings.dart';
import '../share_dir.dart';
import '../theme.dart';
import 'splash_screen.dart' show HomerollIcon;

/// The ONE look for everything the app sends (bill, payment receipt,
/// grocery list): saffron header with the app name, white body, same footer.
/// Fixed width and text size so the picture looks the same on every phone.
class BrandCard extends StatelessWidget {
  const BrandCard({
    super.key,
    required this.lang,
    required this.title,
    required this.subtitle,
    required this.child,
    this.emoji = '',
  });
  final String lang;
  final String title;
  final String subtitle;
  final String emoji;
  final Widget child;

  static const width = 360.0;

  /// Text style for card contents (the card's own font, no large-text scaling).
  static TextStyle text(String lang, double size,
          {FontWeight w = FontWeight.w400, Color c = LightColors.ink, String? f}) =>
      TextStyle(
          fontFamily: f ?? fontFor(lang),
          fontFamilyFallback: const ['NotoSans', 'NotoSansTelugu', 'NotoSansDevanagari'],
          fontSize: size,
          fontWeight: w,
          color: c,
          height: lang == 'en' ? 1.3 : 1.5,
          decoration: TextDecoration.none);

  @override
  Widget build(BuildContext context) {
    TextStyle t(double s, {FontWeight w = FontWeight.w400, Color c = LightColors.ink}) =>
        text(lang, s, w: w, c: c);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
        width: width,
        color: LightColors.ground,
        padding: const EdgeInsets.all(14),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: LightColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: LightColors.primary,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFFFE9D2), width: 1.2),
                          ),
                          child: const HomerollIcon(size: 20),
                        ),
                        const SizedBox(width: 6),
                        Text(tr(lang, 'appName'),
                            style: t(12, w: FontWeight.w600, c: const Color(0xFFFFE9D2))),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(emoji.isEmpty ? title : '$emoji  $title',
                        style: t(22, w: FontWeight.w700, c: Colors.white)),
                    Text(subtitle, style: t(13, c: const Color(0xFFFFE9D2))),
                  ],
                ),
              ),
              child,
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Text(tr(lang, 'sentWith'),
                    textAlign: TextAlign.center, style: t(11, c: LightColors.muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Turns the card under [key] into a PNG file.
Future<File> cardToPng(GlobalKey key, String fileName) async {
  final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 3);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  // The one folder handed to other apps; emptied of older files each time.
  final file = File('${(await shareDir()).path}/$fileName.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
  return file;
}

const _wa = MethodChannel('ghar_hisab/whatsapp');

/// Sends the card picture (with [caption]) straight to [number]'s WhatsApp
/// chat when possible; otherwise opens the share sheet. The user still taps
/// Send in WhatsApp.
Future<void> sendCard(GlobalKey key,
    {required String fileName, required String caption, String? number}) async {
  final file = await cardToPng(key, fileName);
  if (number != null && Platform.isAndroid) {
    try {
      final ok = await _wa
          .invokeMethod<bool>('sendImage', {'path': file.path, 'number': number, 'text': caption});
      if (ok == true) return;
    } catch (_) {}
  }
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: 'image/png')],
    text: caption,
  ));
}
