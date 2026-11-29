import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';

/// The Homeroll "home tick" icon: saffron tile, cream house, gold tick.
class HomerollIcon extends StatelessWidget {
  const HomerollIcon({super.key, this.size = 132});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(width: size, height: size, child: CustomPaint(painter: _IconPainter())),
      );
}

class _IconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 108; // drawn on a 108 x 108 grid
    canvas.scale(k);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 108, 108), const Radius.circular(26)),
      Paint()..color = AppColors.primary,
    );
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const cream = Color(0xFFFFF4E6);
    canvas.drawPath(
        Path()
          ..moveTo(24, 54)
          ..lineTo(54, 28)
          ..lineTo(84, 54),
        stroke(cream));
    canvas.drawPath(
        Path()
          ..moveTo(33, 50)
          ..lineTo(33, 82)
          ..lineTo(75, 82)
          ..lineTo(75, 50),
        stroke(cream));
    canvas.drawPath(
        Path()
          ..moveTo(42, 66)
          ..lineTo(51, 75)
          ..lineTo(68, 56),
        stroke(const Color(0xFFFFC46B)));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Shown for a moment when the app opens: icon, name, tagline and the
/// "works offline" promise.
class SplashView extends StatelessWidget {
  const SplashView({super.key, required this.lang});
  final String lang;

  @override
  Widget build(BuildContext context) {
    String l(String k) => tr(lang, k);
    return Scaffold(
      backgroundColor: AppColors.ground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 32),
          child: Column(
            children: [
              const Spacer(),
              const HomerollIcon(),
              const SizedBox(height: 22),
              Text('Homeroll',
                  style: TextStyle(
                      fontFamily: 'NotoSans',
                      fontSize: 48,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                      letterSpacing: -0.5)),
              const SizedBox(height: 14),
              Text(l('tagline'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, height: 1.45)),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.verified_user_outlined, size: 18, color: AppColors.success),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(l('offlinePromise'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
