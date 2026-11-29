import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';

/// Where a payment's signature is kept (inside the app, with the weekly
/// backups' folder neighbours; null if none).
Future<File> signatureFile(int paymentId) async {
  final dir = Directory('${(await getApplicationSupportDirectory()).path}/signatures');
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}/payment_$paymentId.png');
}

Future<File?> existingSignature(int paymentId) async {
  final f = await signatureFile(paymentId);
  return await f.exists() ? f : null;
}

/// "Sign here": the helper signs with a finger to confirm they got the
/// cash. Pops true when saved.
class SignatureScreen extends StatefulWidget {
  const SignatureScreen(
      {super.key, required this.paymentId, required this.who, required this.amount});
  final int paymentId;
  final String who;
  final String amount;

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  final _strokes = <List<Offset>>[];

  Future<void> _save() async {
    // Only the inked part (plus a margin), dark ink on white, at 2x so the
    // signature fills the receipt line instead of a big empty box.
    final pts = [for (final st in _strokes) ...st];
    final minX = pts.map((p) => p.dx).reduce((a, b) => a < b ? a : b) - 12;
    final minY = pts.map((p) => p.dy).reduce((a, b) => a < b ? a : b) - 12;
    final maxX = pts.map((p) => p.dx).reduce((a, b) => a > b ? a : b) + 12;
    final maxY = pts.map((p) => p.dy).reduce((a, b) => a > b ? a : b) + 12;
    final box = Rect.fromLTRB(minX, minY, maxX, maxY);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const k = 2.0;
    c.scale(k);
    c.translate(-box.left, -box.top);
    c.drawRect(box, Paint()..color = Colors.white);
    final pen = Paint()
      ..color = const Color(0xFF1B2A4A)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in _strokes) {
      final p = Path();
      for (var i = 0; i < s.length; i++) {
        i == 0 ? p.moveTo(s[i].dx, s[i].dy) : p.lineTo(s[i].dx, s[i].dy);
      }
      if (s.length == 1) p.lineTo(s[0].dx + 0.1, s[0].dy);
      c.drawPath(p, pen);
    }
    final img = await rec.endRecording().toImage((box.width * k).round(), (box.height * k).round());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = await signatureFile(widget.paymentId);
    await f.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Scaffold(
      appBar: AppBar(title: Text(l('signTitle'))),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('signAsk').replaceAll('{name}', widget.who).replaceAll('{x}', widget.amount),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, height: 1.5)),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.line, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: GestureDetector(
                      onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                      onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                      child: CustomPaint(
                        painter: _InkPainter(_strokes),
                        child: Center(
                          child: _strokes.isEmpty
                              ? Text(l('signHere'),
                                  style: const TextStyle(fontSize: 22, color: Color(0xFFB9B0A6)))
                              : null,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
                    child: Text(l('signClear')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: AppColors.onStrong,
                        minimumSize: const Size.fromHeight(56)),
                    onPressed: _strokes.isEmpty ? null : _save,
                    child: Text(l('save'), style: const TextStyle(fontSize: 18)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = const Color(0xFF1B2A4A)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      final p = Path();
      for (var i = 0; i < s.length; i++) {
        i == 0 ? p.moveTo(s[i].dx, s[i].dy) : p.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(p, pen);
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => true;
}
