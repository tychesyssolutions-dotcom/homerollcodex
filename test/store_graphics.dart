// Renders the Play Store icon and feature graphic into store/.
// Run on demand: flutter test test/store_graphics.dart
// (No _test suffix, so the normal test run skips it.)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar_hisab/screens/splash_screen.dart';
import 'package:ghar_hisab/theme.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(File('assets/fonts/$f').readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await l.load();
}

Future<void> _shot(WidgetTester t, Widget w, Size size, String out) async {
  final key = GlobalKey();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.pumpWidget(MediaQuery(
    data: MediaQueryData(size: size),
    child: Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(key: key, child: SizedBox.fromSize(size: size, child: w))),
  ));
  await t.pump();
  await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File(out).writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('store graphics', (t) async {
    await t.runAsync(() async {
      await _font('NotoSans', ['NotoSans-Regular.ttf', 'NotoSans-SemiBold.ttf', 'NotoSans-Bold.ttf']);
    });
    AppColors.dark = false;

    // 512 x 512: full square (Play rounds the corners itself).
    await _shot(
        t,
        ColoredBox(
          color: AppColors.primary,
          child: const Center(child: HomerollIcon(size: 512)),
        ),
        const Size(512, 512),
        'store/icon-512.png');

    // 1024 x 500 feature graphic: saffron, kolam rings, icon, name, line.
    await _shot(
        t,
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFB0601C), Color(0xFF9A4A08), Color(0xFF6E3305)],
              stops: [0, 0.45, 1],
            ),
          ),
          child: Stack(children: [
            Positioned(
              right: -120,
              top: -120,
              child: CustomPaint(size: const Size(520, 520), painter: _Rings()),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 72),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(54),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 30, offset: Offset(0, 14))],
                  ),
                  child: const HomerollIcon(size: 200),
                ),
                const SizedBox(width: 56),
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Homeroll',
                          style: TextStyle(
                              fontFamily: 'NotoSans',
                              fontSize: 92,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -2,
                              color: Colors.white)),
                      SizedBox(height: 6),
                      Text("Your home's accounts.\nOne tap a day.",
                          style: TextStyle(
                              fontFamily: 'NotoSans',
                              fontSize: 36,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFF3C77A))),
                    ],
                  ),
                ),
              ]),
            ),
          ]),
        ),
        const Size(1024, 500),
        'store/feature-graphic-1024x500.png');
  });
}

class _Rings extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x33FFD796);
    for (var r = 26.0; r < size.width / 2; r += 26) {
      canvas.drawCircle(c, r, p);
    }
    final dot = Paint()..color = const Color(0x4DFFD796);
    for (var i = 0; i < 16; i++) {
      canvas.drawCircle(c + Offset.fromDirection(i * 3.14159265 / 8, 156), 5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
