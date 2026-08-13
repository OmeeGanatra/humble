// Brand asset generator. Renders the app icon and logo lockups with the
// app's own palette and typeface, deterministically:
//
//   flutter test tool/brand_assets.dart
//
// writes design/icon-1024.png and the logo PNGs, after which
// tool/apply_icon.sh fans the icon out into the iOS AppIcon set.
//
// The mark: a lowercase Georgia "h" ending in a small accent heart as its
// full stop — humble, literal, and quietly a dating app.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const paper = Color(0xFFFAF5EF);
const accent = Color(0xFFB84E18);
const accentDeep = Color(0xFF96400F);
const darkInk = Color(0xFFF4EDE5);

Future<void> loadGeorgia() async {
  final file = File('/System/Library/Fonts/Supplemental/Georgia.ttf');
  if (!file.existsSync()) {
    throw StateError('Georgia.ttf not found — generate on macOS.');
  }
  final bytes = file.readAsBytesSync();
  final loader = FontLoader('Georgia')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

/// A plump classic heart; [s] is the horizontal half-width-ish scale,
/// centered on [c], bottom tip at c.dy + 0.5*s.
Path heart(Offset c, double s) {
  double x(double u) => c.dx + u * s;
  double y(double v) => c.dy + v * s;
  return Path()
    ..moveTo(x(0), y(-0.30))
    ..cubicTo(x(-0.18), y(-0.62), x(-0.55), y(-0.54), x(-0.55), y(-0.22))
    ..cubicTo(x(-0.55), y(0.06), x(-0.26), y(0.24), x(0), y(0.50))
    ..cubicTo(x(0.26), y(0.24), x(0.55), y(0.06), x(0.55), y(-0.22))
    ..cubicTo(x(0.55), y(-0.54), x(0.18), y(-0.62), x(0), y(-0.30))
    ..close();
}

TextPainter georgia(String s, double size, Color color) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontFamily: 'Georgia', fontSize: size, color: color),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  return tp;
}

/// Draws `text` + heart full stop, heart tip resting on the baseline.
/// Returns nothing; the mark is centered in the canvas box [w] x [h].
void drawMark(
  Canvas canvas,
  double w,
  double h,
  String text,
  double fontSize, {
  required Color ink,
  Color? bg,
}) {
  if (bg != null) {
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = bg);
  }
  final tp = georgia(text, fontSize, ink);
  final toBaseline = tp.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  final hs = fontSize * 0.215; // heart scale
  final gap = fontSize * 0.085;
  final heartW = 1.1 * hs;
  final markW = tp.width + gap + heartW;
  // Center the ink block (ascender..baseline) vertically; Georgia's
  // lowercase ascender is ~0.76 em.
  final inkH = fontSize * 0.76;
  final baseline = h / 2 + inkH / 2;
  final x0 = (w - markW) / 2;
  tp.paint(canvas, Offset(x0, baseline - toBaseline));
  canvas.drawPath(
    heart(Offset(x0 + tp.width + gap + 0.55 * hs, baseline - 0.5 * hs), hs),
    Paint()
      ..color = accent
      ..isAntiAlias = true,
  );
}

Future<void> savePng(ui.Picture picture, int w, int h, String path) async {
  final img = await picture.toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render brand assets into design/', () async {
    await loadGeorgia();

    // App icon, 1024 full-bleed (iOS masks its own corners).
    {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      drawMark(canvas, 1024, 1024, 'h', 700, ink: accentDeep, bg: paper);
      await savePng(rec.endRecording(), 1024, 1024, 'design/icon-1024.png');
    }

    // Wordmark lockups: transparent and on paper.
    for (final (name, bg) in [
      ('design/logo-wordmark.png', null),
      ('design/logo-wordmark-paper.png', paper),
    ]) {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      drawMark(canvas, 1600, 520, 'humble', 240, ink: accentDeep, bg: bg);
      await savePng(rec.endRecording(), 1600, 520, name);
    }

    // Launch images, written straight into the iOS asset catalog. Drawn on
    // transparency so the storyboard's LaunchBackground colour (which has
    // its own dark variant) shows through; the ink switches with it, so a
    // dark-mode launch never flashes a light screen before the app.
    const launchDir = 'ios/Runner/Assets.xcassets/LaunchImage.imageset';
    for (final (suffix, ink) in [('', accentDeep), ('Dark', darkInk)]) {
      for (final scale in [1, 2, 3]) {
        final w = 280 * scale, h = 84 * scale;
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec);
        drawMark(
          canvas,
          w.toDouble(),
          h.toDouble(),
          'humble',
          46.0 * scale,
          ink: ink,
        );
        final at = scale == 1 ? '' : '@${scale}x';
        await savePng(
          rec.endRecording(),
          w,
          h,
          '$launchDir/LaunchImage$suffix$at.png',
        );
      }
    }
  });
}
