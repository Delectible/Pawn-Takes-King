import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'art.dart';
import 'board.dart';
import 'look.dart';
import 'paper.dart';
import 'scene.dart';

/// The pieces as pictures, all on one sheet, made once for each size. Drawn
/// from their shapes, a full board was hundreds of paths and clips, worked
/// out again on every frame, whatever moved.
class PieceSheet {
  PieceSheet._(this._px) {
    final rec = ui.PictureRecorder(), canvas = Canvas(rec), size = _cell * _px;
    for (final (y, how) in Cut.values.indexed) {
      for (final (x, (type, white)) in _order.indexed) {
        if (how == Cut.shadow && !white || how == Cut.crown && type != 'q') continue;
        final box = Rect.fromLTWH(x * size + _room * _px, y * size + _room * _px, _px.toDouble(), _px.toDouble());
        switch (how) {
          case Cut.shadow:
            drawPieceShadow(canvas, type, box);
          case Cut.crown:
            drawPiece(canvas, type, white, box, part: Part.crown, shadow: false);
          case Cut.whole || Cut.bare:
            drawPiece(canvas, type, white, box, shadow: how == Cut.whole);
        }
      }
    }
    final pic = rec.endRecording();
    _image = pic.toImageSync((_order.length * size).ceil(), (Cut.values.length * size).ceil());
    pic.dispose();
  }

  /// For pieces [side] wide on a screen with [ratio] pixels to the point.
  factory PieceSheet.of(double side, double ratio) {
    final px = (side * ratio).ceil().clamp(16, 320), had = _made.remove(px);
    if (had == null && _made.length > 3) _made.remove(_made.keys.first)!._image.dispose();
    return _made[px] = had ?? PieceSheet._(px);
  }
  static final _made = <int, PieceSheet>{};
  static const _order = [
    ('p', true), ('n', true), ('b', true), ('r', true), ('q', true), ('k', true),
    ('p', false), ('n', false), ('b', false), ('r', false), ('q', false), ('k', false),
  ];

  /// Room around each piece for its edge and shadow, in parts of its size.
  static const _room = .14, _cell = 1 + 2 * _room;
  final int _px;
  late final ui.Image _image;

  void draw(Canvas canvas, String type, bool white, Rect box, {Cut cut = Cut.whole, double alpha = 1}) {
    final x = _order.indexOf((type, white || cut == Cut.shadow)), size = _cell * _px;
    canvas.drawImageRect(
      _image,
      Rect.fromLTWH(x * size, cut.index * size, size, size),
      Rect.fromLTWH(box.left - box.width * _room, box.top - box.height * _room, box.width * _cell, box.height * _cell),
      Paint()
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, alpha),
    );
  }
}

enum Cut { whole, bare, shadow, crown }

/// One of every kind of drawing the app does, asked for in its first frames,
/// before anything moves. The browser builds a small program for each kind
/// the first time, and that frame comes late. (Learnt from Duel's DrawAhead;
/// tool/smooth_check.js counts what's still built later.)
class DrawAhead extends StatefulWidget {
  const DrawAhead({super.key});
  @override
  State<DrawAhead> createState() => _DrawAheadState();
}

class _DrawAheadState extends State<DrawAhead> {
  static bool _done = false;
  int _frames = 0;

  @override
  void initState() {
    super.initState();
    if (!_done) _next();
  }

  // The very first picture is sometimes thrown away: a few in a row.
  void _next() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    setState(() => _done = ++_frames > 4);
    if (!_done) _next();
  });

  @override
  Widget build(BuildContext context) => _done
      ? const SizedBox()
      : IgnorePointer(child: CustomPaint(painter: _Kinds(_frames, context.look, MediaQuery.devicePixelRatioOf(context), MediaQuery.sizeOf(context))));
}

class _Kinds extends CustomPainter {
  _Kinds(this.frame, this.l, this.ratio, this.screen);
  final int frame;
  final Look l;
  final double ratio;
  final Size screen;

  @override
  void paint(Canvas canvas, Size size) {
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    _all(c);
    final pic = rec.endRecording(), image = pic.toImageSync(240, 240);
    // There, but too faint to see: what's hidden isn't drawn.
    canvas.drawImageRect(image, const Rect.fromLTWH(0, 0, 240, 240), const Rect.fromLTWH(0, 0, 4, 4), Paint()..color = const Color(0x03000000));
    pic.dispose();
    image.dispose();
    // The board's own pieces, ready before the first game.
    PieceSheet.of(min(screen.width, screen.height * .6) / 8, ratio).draw(canvas, 'p', true, const Rect.fromLTWH(0, 0, 4, 4), alpha: .01);
  }

  void _all(Canvas c) {
    var n = 0;
    void cell(void Function() draw, [void Function()? clip]) {
      c
        ..save()
        ..translate(n % 6 * 40.0, n ~/ 6 * 40.0);
      n++;
      clip?.call();
      draw();
      c.restore();
    }

    const box = Rect.fromLTWH(2, 2, 36, 36);
    final cut = const CutBorder().getOuterPath(box), fill = Paint()..color = redColor, faint = Paint()..color = inkColor.withValues(alpha: .3);
    final line = Paint()
      ..color = inkColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void words(double size, String font, FontWeight w) => (TextPainter(
      text: TextSpan(text: 'Knf3', style: TextStyle(fontFamily: font, fontSize: size, fontWeight: w, color: inkColor)),
      textDirection: TextDirection.ltr,
    )..layout()).paint(c, Offset.zero);

    cell(() => c.drawRect(box, fill));
    cell(() => c.drawRect(box, faint));
    cell(() => c.drawPath(cut, fill));
    cell(() => c.drawPath(cut, line));
    cell(() => c.drawCircle(box.center, 12, fill));
    cell(() => c.drawCircle(box.center, 12, faint));
    cell(() => c.drawLine(box.topLeft, box.bottomRight, line));
    cell(() => c.drawPath(Path()..moveTo(4, 4)..lineTo(30, 4)..lineTo(30, 36), line));
    cell(() => drawPiece(c, 'n', true, box));
    cell(() => drawPiece(c, 'q', false, box));
    cell(() => drawGuide(c, box, Mood.happy, 1));
    cell(() => drawGuide(c, box, Mood.worried, 1));
    cell(() => drawToppled(c, false, box, .5));
    for (var i = 0; i < 3; i++) {
      cell(() => drawStop(c, i, box.center, 9, 'A', redColor));
    }
    cell(() => words(16, 'Gabarito', FontWeight.w600));
    cell(() => words(28, 'Poster', FontWeight.w900));
    // A tap's ripple, cut to its card.
    cell(() => c.drawCircle(box.center, 22, faint), () => c.clipPath(cut));
    cell(() => c.drawRect(box, faint), () => c.clipPath(cut));
    cell(() => drawPiece(c, 'b', true, box), () => c.clipRect(const Rect.fromLTWH(5.5, 5.5, 20, 20)));
    // The swipe.
    cell(() => c.drawPath(Path()..addPolygon(const [Offset(20, 0), Offset(38, 0), Offset(20, 40), Offset(2, 40)], true), fill));
    cell(() => c.drawPath(cut, faint..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)));
  }

  @override
  bool shouldRepaint(_Kinds o) => o.frame != frame;
}
