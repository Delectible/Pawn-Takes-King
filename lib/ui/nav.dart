import 'package:flutter/material.dart';

import 'art.dart';
import 'look.dart';
import 'paper.dart';
import 'scene.dart';

/// Play, Train, Games: a strip of ink, a red slip under where you are.
class Nav extends StatelessWidget {
  const Nav({super.key, required this.at, required this.onPick, required this.shape});
  final int at;
  final ValueChanged<int> onPick;
  final HomeShape shape;
  static const tabs = ['Play', 'Train', 'Games'];

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    final items = [
      for (final (i, t) in tabs.indexed)
        Expanded(
          flex: shape.wide ? 0 : 1,
          child: Semantics(
            button: true, selected: i == at,
            child: InkWell(
              onTap: () => onPick(i),
              child: SizedBox(
                height: shape.wide ? 92 : 64,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  AnimatedContainer(
                    duration: Duration(milliseconds: still ? 0 : 180),
                    curve: Curves.easeOutBack,
                    width: i == at ? 58 : 40, height: shape.wide ? 40 : 34,
                    decoration: ShapeDecoration(color: i == at ? redColor : redColor.withValues(alpha: 0), shape: const _Slip()),
                    child: CustomPaint(painter: _NavIcon(i)),
                  ),
                  const SizedBox(height: 3),
                  Text(t, style: TextStyle(fontFamily: 'Gabarito', fontSize: 14, height: 1.1, fontWeight: FontWeight.w600, color: const Color(0xFFFFEBD0).withValues(alpha: i == at ? 1 : .78))),
                ]),
              ),
            ),
          ),
        ),
    ];
    return Material(
      color: context.look.nav,
      child: shape.wide
          ? SizedBox(width: shape.nav, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: items))
          : SizedBox(height: shape.nav, child: Align(alignment: Alignment.topCenter, child: SizedBox(height: 64, child: Row(children: items)))),
    );
  }
}

/// A slanted slip.
class _Slip extends OutlinedBorder {
  const _Slip();
  Path _path(Rect r) => Path()..addPolygon([Offset(r.left + r.height * .3, r.top), r.topRight, Offset(r.right - r.height * .3, r.bottom), r.bottomLeft], true);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect);
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
  @override
  _Slip copyWith({BorderSide? side}) => this;
  @override
  ShapeBorder scale(double t) => this;
}

class _NavIcon extends CustomPainter {
  _NavIcon(this.i);
  final int i;
  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromCenter(center: size.center(Offset.zero), width: 32, height: 32);
    switch (i) {
      case 0:
        drawPiece(canvas, 'p', true, box, shadow: false);
      case 1:
        // The march: steps, the last one gold.
        for (var k = 0; k < 4; k++) {
          final x = box.left + 2 + k * 7.2;
          canvas.drawPath(
            Path()..addPolygon([Offset(x, box.bottom - 5), Offset(x, box.bottom - 10 - k * 5), Offset(x + 6, box.bottom - 13 - k * 5), Offset(x + 6, box.bottom - 5)], true),
            Paint()..color = k == 3 ? goldColor : const Color(0xFFFFFBF2),
          );
        }
      case _:
        canvas
          ..save()
          ..translate(box.center.dx, box.center.dy)
          ..rotate(1.25)
          ..translate(-box.center.dx, -box.center.dy);
        drawPiece(canvas, 'k', true, box, shadow: false);
        canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_NavIcon o) => o.i != i;
}
