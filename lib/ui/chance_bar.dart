import 'package:flutter/material.dart';

import 'art.dart';
import 'look.dart';

/// Who's better, at a glance: a bar beside the board, white's part in paper
/// and black's in ink, your side at the bottom like your pieces. The edge
/// between them is cut on the diagonal a pawn takes on.
class ChanceBar extends StatelessWidget {
  const ChanceBar({super.key, required this.chance, required this.white});

  /// Your winning chance, 0 to 100, and your colour.
  final double chance;
  final bool white;
  static const width = 26.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'You ${chance.round()} percent, they ${100 - chance.round()}',
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: chance),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, c, _) => CustomPaint(size: const Size(width, double.infinity), painter: _BarPainter(c, chance.round(), white, context.look)),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.at, this.says, this.white, this.l);
  final double at;
  final int says;
  final bool white;
  final Look l;
  static const _paper = Color(0xFFFFF7E9);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, y = h * (1 - at / 100);
    // The slant flattens out at both ends, so 0 and 100 fill the bar.
    final s = [w * .5, y, h - y].reduce((a, b) => a < b ? a : b) / 2;
    canvas.drawRect(Offset.zero & size, Paint()..color = white ? inkColor : _paper);
    canvas.drawPath(Path()..addPolygon([Offset(0, y + s), Offset(w, y - s), Offset(w, h), Offset(0, h)], true), Paint()..color = white ? _paper : inkColor);
    // Half way.
    canvas.drawRect(Rect.fromLTWH(0, h / 2 - 1, w, 2), Paint()..color = Look.red);
    canvas.drawRect((Offset.zero & size).deflate(.75), Paint()..color = l.ink..style = PaintingStyle.stroke..strokeWidth = 1.5);
    // The number stands on the side that's better.
    final yours = says >= 50;
    final t = TextPainter(
      text: TextSpan(text: '${yours ? says : 100 - says}', style: TextStyle(fontFamily: 'Gabarito', fontSize: 13, fontWeight: FontWeight.w600, color: yours == white ? inkColor : _paper)),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, Offset((w - t.width) / 2, yours ? h - t.height - 5 : 5));
  }

  @override
  bool shouldRepaint(_BarPainter o) => o.at != at || o.says != says || o.white != white || o.l != l;
}
