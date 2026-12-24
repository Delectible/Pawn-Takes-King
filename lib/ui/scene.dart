import 'dart:math';

import 'package:flutter/material.dart';

import 'art.dart';
import 'look.dart';
import 'paper.dart';

/// Where everything on the home screen goes. The first picture in
/// web/index.html (tool/make_art.js) has the same sums in CSS: change both,
/// or the start-up jumps.
class HomeShape {
  HomeShape(Size size, EdgeInsets safe) {
    wide = size.width / size.height >= 1.05;
    if (wide) {
      nav = 84;
      w = (size.width - nav) * .52;
      h = size.height;
      final k = min(min(w * .98, h * .86), 680.0);
      scene = Rect.fromLTWH(nav + (w - k) / 2, h - k * 1.02, k, k);
      word = Rect.fromLTWH(104, safe.top + 18, 0, min(h * .34, 250));
      land = Rect.fromLTRB(nav + w - 40, 0, size.width, h);
    } else {
      nav = 64 + safe.bottom;
      w = size.width;
      h = size.height - nav - panel;
      final k = min(min(w, h * 1.12), 560.0);
      scene = Rect.fromLTWH((w - k) / 2, h - k * .985, k, k);
      word = Rect.fromLTWH(20, safe.top + 18, 0, min(h * .55 - 64, 200));
      land = Rect.fromLTRB(0, h - 34, w, size.height - nav);
    }
  }
  static const panel = 252.0;
  late final bool wide;

  /// [nav]: bar height, or rail width. [w], [h]: the picture's part.
  late final double nav, w, h;
  late final Rect scene, word, land;

  Path get landPath {
    final r = land;
    return wide
        ? (Path()..addPolygon([Offset(r.left + 80, 0), r.topRight, r.bottomRight, r.bottomLeft], true))
        : (Path()..addPolygon([Offset(r.left, r.top + 34), r.topRight, r.bottomRight, r.bottomLeft], true));
  }
}

/// The poster: rays, the board's corner, the pawn and the king it's after.
class Scene extends StatefulWidget {
  const Scene({super.key, required this.shape});
  final HomeShape shape;
  @override
  State<Scene> createState() => SceneState();
}

class SceneState extends State<Scene> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));

  /// The pawn takes the king. Done when the next screen may come.
  Future<void> take() async {
    if (MediaQuery.of(context).disableAnimations) return;
    _c.forward(from: 0).ignore();
    await Future<void>.delayed(const Duration(milliseconds: 330));
  }

  void reset() => _c.value = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).brightness == Brightness.dark ? sceneNight : sceneDay;
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(child: CustomPaint(painter: _Ground(widget.shape, c, context.look.ground))),
      RepaintBoundary(child: ClipPath(clipper: _AboveLand(widget.shape), child: CustomPaint(painter: _Two(widget.shape, _c)))),
    ]);
  }
}

class _AboveLand extends CustomClipper<Path> {
  _AboveLand(this.s);
  final HomeShape s;
  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addPath(s.landPath, Offset.zero);
  @override
  bool shouldReclip(_AboveLand o) => o.s.land != s.land;
}

class _Ground extends CustomPainter {
  _Ground(this.s, this.c, this.land);
  final HomeShape s;
  final SceneColors c;
  final Color land;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = c.sky, k = s.scene.width / 400;
    canvas
      ..drawRect(Offset.zero & size, p)
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(s.scene.left, s.scene.top)
      ..scale(k)
      ..drawPath(cutPath(sceneRays), p..color = c.ray)
      ..drawPath(cutPath(sceneSide), p..color = c.side)
      ..drawPath(cutPath(sceneTiles[0]), p..color = c.a)
      ..drawPath(cutPath(sceneTiles[1]), p..color = c.b)
      ..restore()
      ..save()
      ..translate(s.word.left, s.word.top)
      ..scale(s.word.height / 275)
      ..drawPath(cutPath(wordPath), p..color = c.word)
      ..restore()
      ..drawPath(s.landPath, p..color = land);
  }

  @override
  bool shouldRepaint(_Ground o) => o.s.scene != s.scene || o.s.land != s.land || o.c != c;
}

class _Two extends CustomPainter {
  _Two(this.s, this.t) : super(repaint: t);
  final HomeShape s;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value, k = s.scene.width / 400;
    // The pawn is in the air for the first half, the king falls in the rest.
    final jump = Curves.easeInOut.transform((v / .5).clamp(0, 1)), fall = Curves.easeIn.transform(((v - .32) / .68).clamp(0, 1));
    canvas
      ..save()
      ..translate(s.scene.left, s.scene.top)
      ..scale(k);
    drawToppled(canvas, false, sceneKing, fall);
    final to = Offset(sceneKing.center.dx - scenePawn.center.dx - 18, 6);
    drawGuide(canvas, scenePawn.shift(to * jump - Offset(0, 90 * sin(pi * jump))), v > 0 ? Mood.happy : Mood.calm, 1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Two o) => o.s.scene != s.scene;
}

/// A king going over, [t] 0 (standing) to 1 (down), its crown rolling off.
void drawToppled(Canvas canvas, bool white, Rect box, double t) {
  if (t == 0) return drawPiece(canvas, 'k', white, box);
  final foot = Offset(box.left + box.width * .8, box.top + box.height * .91);
  canvas
    ..save()
    ..translate(foot.dx, foot.dy)
    ..rotate(1.42 * t)
    ..translate(-foot.dx, -foot.dy);
  drawPiece(canvas, 'k', white, box, part: Part.body, shadow: false);
  canvas.restore();
  // The crown leaves on the same arc, then rolls on along the diagonal.
  final c = box.center + Offset(0, -box.height * .24), w = box.width;
  final at = Offset(c.dx + w * .62 * t, c.dy + w * (.62 * t * t - .22 * sin(pi * t)));
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(1.9 * t)
    ..translate(-c.dx, -c.dy);
  drawPiece(canvas, 'k', white, box, part: Part.crown, shadow: false);
  canvas.restore();
}
