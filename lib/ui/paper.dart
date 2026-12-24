import 'dart:math';

import 'package:flutter/material.dart';

import 'art.dart';
import 'look.dart';

/// Everything cut from paper: the pieces, the guide, the march, the edges.
/// Light comes from the top left, so every shadow falls down to the right.

final _paths = <String, Path>{};

/// SVG path data of our own drawings (absolute M L C Q Z only).
Path cutPath(String d) => _paths[d] ??= () {
  final p = Path(), n = <double>[];
  var c = '';
  void flush() {
    switch (c) {
      case 'M':
        p.moveTo(n[0], n[1]);
        for (var i = 2; i + 1 < n.length; i += 2) {
          p.lineTo(n[i], n[i + 1]);
        }
      case 'L':
        for (var i = 0; i + 1 < n.length; i += 2) {
          p.lineTo(n[i], n[i + 1]);
        }
      case 'C':
        for (var i = 0; i + 5 < n.length; i += 6) {
          p.cubicTo(n[i], n[i + 1], n[i + 2], n[i + 3], n[i + 4], n[i + 5]);
        }
      case 'Q':
        for (var i = 0; i + 3 < n.length; i += 4) {
          p.quadraticBezierTo(n[i], n[i + 1], n[i + 2], n[i + 3]);
        }
      case 'Z':
        p.close();
    }
    n.clear();
  }

  for (final m in RegExp(r'[MLCQZ]|-?\d*\.?\d+').allMatches(d)) {
    final t = m[0]!;
    if (t.codeUnitAt(0) >= 65) {
      if (c.isNotEmpty) flush();
      c = t;
    } else {
      n.add(double.parse(t));
    }
  }
  flush();
  return p;
}();

enum Part { all, body, crown }

final _pictures = <(String, bool, Part, bool), _Draw>{};
typedef _Draw = void Function(Canvas);

/// Draws a piece into [box]. Its base sits at 91% of the height.
void drawPiece(Canvas canvas, String type, bool white, Rect box, {Part part = Part.all, bool shadow = true}) {
  final paint = _pictures[(type, white, part, shadow)] ??= _piece(type, white, part, shadow);
  canvas
    ..save()
    ..translate(box.left, box.top)
    ..scale(box.width / 100, box.height / 100);
  paint(canvas);
  canvas.restore();
}

_Draw _piece(String type, bool white, Part part, bool shadow) {
  final cut = pieceCuts[type]!, c = pieceColors[white]!;
  final body = part == Part.crown ? null : cutPath(cut.body);
  final gold = part == Part.body || cut.gold == null ? null : cutPath(cut.gold!);
  final all = Path();
  if (body != null) all.addPath(body, const Offset(7, 6));
  if (gold != null) all.addPath(gold, const Offset(7, 6));
  final fill = Paint(), edge = Paint()
    ..color = c.edge
    ..style = PaintingStyle.stroke
    ..strokeWidth = edgeWidth
    ..strokeJoin = StrokeJoin.round;
  void sheet(Canvas k, Path p, Color front, String shade, Color back) {
    k
      ..drawPath(p, edge)
      ..drawPath(p, fill..color = front)
      ..save()
      ..clipPath(p)
      ..drawPath(cutPath(shade), fill..color = back)
      ..restore();
  }

  return (k) {
    if (shadow) k.drawPath(all, fill..color = inkColor.withValues(alpha: .28));
    if (body != null) sheet(k, body, c.body, cut.shade, c.shade);
    if (cut.cut case final x? when body != null) k.drawPath(cutPath(x), fill..color = c.edge);
    if (gold != null) sheet(k, gold, goldColor, goldShade, goldDark);
  };
}

/// A piece on its own, as a picture.
class PieceIcon extends StatelessWidget {
  const PieceIcon(this.type, {super.key, this.white = false, this.size = 40, this.shadow = true, this.turns = 0});
  final String type;
  final bool white, shadow;
  final double size, turns;
  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: turns * 2 * pi,
    child: CustomPaint(size: Size.square(size), painter: _PiecePainter(type, white, shadow)),
  );
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(this.type, this.white, this.shadow);
  final String type;
  final bool white, shadow;
  @override
  void paint(Canvas canvas, Size size) => drawPiece(canvas, type, white, Offset.zero & size, shadow: shadow);
  @override
  bool shouldRepaint(_PiecePainter o) => o.type != type || o.white != white || o.shadow != shadow;
}

/// How the pawn feels about what just happened.
enum Mood { calm, happy, worried, thinking, proud }

/// The pawn who comes along: hops when it goes well, leans back when not.
/// [beat] changes when something new happened, so the same mood plays again.
class Guide extends StatefulWidget {
  const Guide({super.key, this.mood = Mood.calm, this.size = 64, this.beat});
  final Mood mood;
  final double size;
  final Object? beat;
  @override
  State<Guide> createState() => _GuideState();
}

class _GuideState extends State<Guide> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);

  @override
  void didUpdateWidget(Guide old) {
    super.didUpdateWidget(old);
    if ((old.mood != widget.mood || old.beat != widget.beat) && !MediaQuery.of(context).disableAnimations) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(widget.size), painter: _GuidePainter(widget.mood, _c)),
  );
}

class _GuidePainter extends CustomPainter {
  _GuidePainter(this.mood, this.t) : super(repaint: t);
  final Mood mood;
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size size) => drawGuide(canvas, Offset.zero & size, mood, t.value);
  @override
  bool shouldRepaint(_GuidePainter o) => o.mood != mood;
}

/// The guide pawn in [box] at [t] (0 to 1) of its little move.
void drawGuide(Canvas canvas, Rect box, Mood mood, double t, {bool shadow = true}) {
  final hop = switch (mood) { Mood.happy => 16.0, Mood.proud => 26.0, _ => 0.0 } * sin(pi * t);
  final lean = switch (mood) {
    Mood.worried => -.13 * Curves.easeOut.transform(t) + .06 * sin(t * pi * 6) * (1 - t),
    Mood.thinking => .07 * Curves.easeOut.transform(t),
    Mood.proud => .1 * sin(pi * 2 * t),
    _ => 0.0,
  };
  // It lands with weight.
  final squash = mood == Mood.happy || mood == Mood.proud ? .1 * sin(pi * ((t - .8) / .2).clamp(0, 1)) : 0.0;
  canvas
    ..save()
    ..translate(box.left + box.width * .5, box.top + box.height * .91)
    ..scale(box.width / 100)
    ..translate(hop * .3, -hop)
    ..rotate(lean)
    ..scale(1 + squash, 1 - squash)
    ..translate(-50, -91);
  drawPiece(canvas, 'p', true, const Rect.fromLTWH(0, 0, 100, 100), shadow: shadow);
  final p = Paint()..color = inkColor;
  final line = Paint()
    ..color = inkColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round;
  for (final (i, e) in eyes.indexed) {
    switch (mood) {
      case Mood.happy || Mood.proud:
        canvas.drawArc(Rect.fromCenter(center: e.translate(0, 1), width: 7, height: 7), pi, pi, false, line);
      case Mood.worried:
        canvas
          ..drawOval(Rect.fromCenter(center: e.translate(0, 1.5), width: eyeSize.width, height: eyeSize.height * .75), p)
          ..drawLine(e.translate(-3.2, i == 0 ? -4.5 : -7.5), e.translate(3.2, i == 0 ? -7.5 : -4.5), line..strokeWidth = 2.2);
      case Mood.thinking:
        canvas.drawOval(Rect.fromCenter(center: e.translate(1.6, -2.6), width: eyeSize.width, height: eyeSize.height), p);
      case Mood.calm:
        canvas.drawOval(Rect.fromCenter(center: e, width: eyeSize.width, height: eyeSize.height), p);
    }
  }
  canvas.restore();
}

/// The one picture of progress: a pawn walks eight ranks up the diagonal,
/// and the last one crowns it. A real pawn starts on the second.
class March extends StatelessWidget {
  const March(this.at, {super.key, this.height = 92, this.of = 8, this.label});

  /// Rank it stands on, 0 (not started) to [of].
  final int at, of;
  final double height;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label ?? 'Rank $at of $of',
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: at.toDouble()),
      duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
      builder: (context, v, _) => CustomPaint(size: Size(double.infinity, height), painter: _MarchPainter(v, of, context.look)),
    ),
  );
}

class _MarchPainter extends CustomPainter {
  _MarchPainter(this.v, this.of, this.l);
  final double v;
  final int of;
  final Look l;

  @override
  void paint(Canvas canvas, Size size) {
    // Steps cut from one sheet: each a little higher than the last.
    final w = size.width / of, pawn = min(size.height * .62, w * 1.5), low = size.height * .16, high = size.height - pawn * .86;
    double top(num i) => size.height - low - (high - low) * i / (of - 1);
    final p = Paint();
    for (var i = 0; i < of; i++) {
      final x = i * w, y = top(i), done = i < v - .5, last = i == of - 1;
      final step = Path()
        ..moveTo(x + 1.5, y + w * .12)
        ..lineTo(x + w - 1.5, y)
        ..lineTo(x + w - 1.5, size.height)
        ..lineTo(x + 1.5, size.height)
        ..close();
      canvas.drawPath(step, p..color = last ? goldColor.withValues(alpha: done ? 1 : .55) : done ? redColor : l.line);
    }
    // Not started: it waits on the first step.
    final i = max(0.0, v - 1), f = i - i.floorToDouble(), x = (i + .5) * w;
    final y = top(i) + w * .06 - sin(pi * f) * pawn * .3;
    final box = Rect.fromLTWH(x - pawn / 2, y - pawn * .91, pawn, pawn);
    if (v > of - .02) {
      drawPiece(canvas, 'q', true, box);
    } else {
      drawGuide(canvas, box, Mood.calm, 1);
    }
  }

  @override
  bool shouldRepaint(_MarchPainter o) => o.v != v || o.l != l || o.of != of;
}

/// The march in one small line, for lists: eight slanted cuts.
class SmallMarch extends StatelessWidget {
  const SmallMarch(this.at, {super.key, this.of = 8, this.width = 96, this.height = 12});
  final int at, of;
  final double width, height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Rank $at of $of',
    child: CustomPaint(size: Size(width, height), painter: _SmallMarchPainter(at, of, context.look)),
  );
}

class _SmallMarchPainter extends CustomPainter {
  _SmallMarchPainter(this.at, this.of, this.l);
  final int at, of;
  final Look l;
  @override
  void paint(Canvas canvas, Size size) {
    final slant = size.height * .6, w = (size.width - slant) / of;
    for (var i = 0; i < of; i++) {
      final x = i * w;
      canvas.drawPath(
        Path()
          ..moveTo(x + slant, 0)
          ..lineTo(x + slant + w - 2, 0)
          ..lineTo(x + w - 2, size.height)
          ..lineTo(x, size.height)
          ..close(),
        Paint()..color = i >= at ? l.line : at == of ? goldColor : redColor,
      );
    }
  }

  @override
  bool shouldRepaint(_SmallMarchPainter o) => o.at != at || o.l != l || o.of != of;
}

/// A sheet with one corner cut off on the diagonal.
class CutBorder extends OutlinedBorder {
  const CutBorder({this.cut = 14, super.side});
  final double cut;

  Path _path(Rect r) {
    final c = min(cut, r.shortestSide / 2);
    return Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.right - c, r.top)
      ..lineTo(r.right, r.top + c)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect.deflate(side.width));
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint()..strokeJoin = StrokeJoin.miter);
  }

  @override
  CutBorder copyWith({BorderSide? side}) => CutBorder(cut: cut, side: side ?? this.side);
  @override
  ShapeBorder scale(double t) => CutBorder(cut: cut * t, side: side.scale(t));
}

/// A card that can be tapped.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.child, this.onTap, this.color, this.padding = const EdgeInsets.all(14), this.selected});
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final EdgeInsets padding;
  final bool? selected;
  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null, selected: selected,
    child: Material(
      color: color ?? context.look.card,
      shape: const CutBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    ),
  );
}

/// Every new screen is wiped on along the diagonal, a red strip ahead of it.
class Wipe extends StatelessWidget {
  const Wipe({super.key, required this.t, required this.child});
  final Animation<double> t;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return AnimatedBuilder(
      animation: t,
      child: child,
      builder: (context, child) => Stack(fit: StackFit.passthrough, children: [
        ClipPath(clipper: t.value >= 1 ? null : _WipeClip(t.value), child: child),
        if (t.value > 0 && t.value < 1) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _WipeStrip(t.value)))),
      ]),
    );
  }
}

double _front(Size s, double t) {
  final slant = s.height * .5, strip = s.width * .16;
  return -slant - strip + (s.width + slant + strip) * t;
}

class _WipeClip extends CustomClipper<Path> {
  _WipeClip(this.t);
  final double t;
  @override
  Path getClip(Size s) {
    final x = _front(s, t);
    return Path()
      ..moveTo(0, 0)
      ..lineTo(x + s.height * .5, 0)
      ..lineTo(x, s.height)
      ..lineTo(0, s.height)
      ..close();
  }

  @override
  bool shouldReclip(_WipeClip o) => o.t != t;
}

class _WipeStrip extends CustomPainter {
  _WipeStrip(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final x = _front(s, t), w = s.width * .16, slant = s.height * .5;
    canvas.drawPath(
      Path()
        ..moveTo(x + slant, 0)
        ..lineTo(x + slant + w, 0)
        ..lineTo(x + w, s.height)
        ..lineTo(x, s.height)
        ..close(),
      Paint()..color = redColor,
    );
  }

  @override
  bool shouldRepaint(_WipeStrip o) => o.t != t;
}

/// A win.
class Crown extends StatelessWidget {
  const Crown({super.key, this.size = 24});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size * .8), painter: const _CrownPainter());
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter();
  @override
  void paint(Canvas canvas, Size size) {
    // The queen's crown fills 13..87 across and 7..43 down.
    final k = size.width / 74;
    drawPiece(canvas, 'q', false, Rect.fromLTWH(-13 * k, -6 * k, 100 * k, 100 * k), part: Part.crown, shadow: false);
  }

  @override
  bool shouldRepaint(_CrownPainter o) => false;
}
