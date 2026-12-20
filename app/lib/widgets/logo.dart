import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Das Zeichen: kräftiges C, darin ein Löffel mit voller Kelle, dessen Stiel vorn
/// unten links über das C hinausragt. Nachgezeichnet aus der SVG-Vorlage (Ansicht 6 10 80×80).
class CMark extends StatelessWidget {
  const CMark({super.key, this.height = 32, this.color, this.spoon});

  final double height;
  final Color? color;
  final Color? spoon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: height,
    child: CustomPaint(painter: _CMarkPainter(color ?? context.pal.ink, spoon ?? context.pal.accent)),
  );
}

class _CMarkPainter extends CustomPainter {
  _CMarkPainter(this.letter, this.spoon);

  final Color letter;
  final Color spoon;

  static const _handleStart = Offset(50, 45);
  static const _handleEnd = Offset(26, 83);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.height / 80);
    canvas.translate(-6, -10);
    Paint stroke(Color c, double width) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Das C in eigener Ebene, damit der Stiel eine Lücke hineinschneiden kann
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 96, 96), Paint());
    final c = Path()
      ..moveTo(70, 26)
      ..arcToPoint(const Offset(70, 70), radius: const Radius.circular(30), largeArc: true, clockwise: false);
    canvas.drawPath(c, stroke(letter, 9));
    canvas.drawLine(const Offset(46, 51), _handleEnd, stroke(letter, 12)..blendMode = BlendMode.clear);
    canvas.restore();

    // Löffel: volle Kelle und Stiel
    canvas.save();
    canvas.translate(54, 38);
    canvas.rotate(35 * 3.141592653589793 / 180);
    final bowl = Rect.fromCenter(center: Offset.zero, width: 14, height: 18);
    canvas.drawOval(bowl, Paint()..color = spoon);
    canvas.drawOval(bowl, stroke(spoon, 5));
    canvas.restore();
    canvas.drawLine(_handleStart, _handleEnd, stroke(spoon, 5));
  }

  @override
  bool shouldRepaint(_CMarkPainter old) => old.letter != letter || old.spoon != spoon;
}

/// Quer-Logo: großes Zeichen, daneben „CODEX“ klein über „Culinarium“.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 24, this.color});

  /// Schriftgröße von „Culinarium“; Zeichen und „CODEX“ wachsen mit
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CMark(height: size * 2, color: color),
        SizedBox(width: size * 0.4),
        _Name(size: size, color: color ?? p.ink, crossAxis: CrossAxisAlignment.start),
      ],
    );
  }
}

/// Gestapeltes Logo für Startseite und Anmeldung: Zeichen über dem Namen.
class StackedLogo extends StatelessWidget {
  const StackedLogo({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      CMark(height: size * 3.4),
      SizedBox(height: size * 0.4),
      _Name(size: size, color: context.pal.ink, crossAxis: CrossAxisAlignment.center),
    ],
  );
}

class _Name extends StatelessWidget {
  const _Name({required this.size, required this.color, required this.crossAxis});

  final double size;
  final Color color;
  final CrossAxisAlignment crossAxis;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Codex Culinarium',
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAxis,
      children: [
        Text(
          'CODEX',
          style: TextStyle(
            fontFamily: sans,
            fontWeight: FontWeight.w600,
            fontSize: size * 0.42,
            letterSpacing: size * 0.42 * 0.32,
            height: 1.1,
            color: context.pal.accentText,
          ),
        ),
        Text(
          'Culinarium',
          style: TextStyle(fontFamily: serif, fontWeight: FontWeight.w600, fontSize: size, height: 1, color: color),
        ),
      ],
    ),
  );
}
