import 'dart:math';

import 'package:flutter/material.dart';

import '../core/rules.dart';
import 'art.dart';
import 'chance_bar.dart';
import 'look.dart';
import 'paper.dart';
import 'scene.dart';

/// A way drawn on the board: from square to square, with a badge at the end.
class Trail {
  const Trail(this.uci, this.color, {this.badge, this.weight = 1});
  final String uci;
  final Color color;
  final String? badge;

  /// 1 for the move itself, less for later ones.
  final double weight;

  /// The path's own shape: 0 round, 1 square on its tip, 2 triangle.
  int get shape => max(0, Look.paths.indexOf(color));
}

/// Their moves: drawn in ink.
const inkTrail = inkColor;

/// The shape a path is known by, besides its colour and letter.
Path pathShape(int shape, Offset c, double r) => switch (shape) {
  1 => Path()..addPolygon([c - Offset(0, r * 1.22), c + Offset(r * 1.22, 0), c + Offset(0, r * 1.22), c - Offset(r * 1.22, 0)], true),
  2 => Path()..addPolygon([c + Offset(0, -r * 1.4), c + Offset(r * 1.3, r * .95), c + Offset(-r * 1.3, r * .95)], true),
  _ => Path()..addOval(Rect.fromCircle(center: c, radius: r)),
};

/// A lettered stop, for the lists next to the board.
class PathBadge extends StatelessWidget {
  const PathBadge(this.i, {super.key, this.size = 34});
  final int i;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _BadgePainter(i));
}

class _BadgePainter extends CustomPainter {
  _BadgePainter(this.i);
  final int i;
  @override
  void paint(Canvas canvas, Size size) => drawStop(canvas, i, size.center(Offset.zero), size.width * .4, 'ABC'[i], Look.paths[i]);
  @override
  bool shouldRepaint(_BadgePainter o) => o.i != i;
}

void drawStop(Canvas canvas, int shape, Offset c, double r, String? letter, Color color) {
  canvas
    ..drawPath(pathShape(shape, c, r), Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .36
      ..strokeJoin = StrokeJoin.round)
    ..drawPath(pathShape(shape, c, r), Paint()..color = color);
  if (letter == null) return;
  final tp = TextPainter(
    text: TextSpan(text: letter, style: TextStyle(fontFamily: 'Gabarito', fontWeight: FontWeight.w800, fontSize: r * (shape == 2 ? 1.15 : 1.35), height: 1, color: Colors.white)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2 - (shape == 2 ? r * .22 : 0)));
}

class _Piece {
  _Piece(this.type, this.white, this.square) : from = square;
  String type;
  final bool white;

  /// Where it stands, and where its last slide began.
  String square, from;
}

/// The board. Tap a piece and a square, or drag. [onMove] null = look only.
class Board extends StatefulWidget {
  const Board({
    super.key, required this.pos, this.whiteBelow = true, this.onMove, this.last, this.trails = const [],
    this.marks = const {},
  });
  final Pos pos;
  final bool whiteBelow;
  final ValueChanged<String>? onMove;
  final String? last;
  final List<Trail> trails;

  /// Squares tinted, such as a wrong try.
  final Map<String, Color> marks;

  @override
  State<Board> createState() => _BoardState();
}

class _BoardState extends State<Board> with TickerProviderStateMixin {
  final _pieces = <_Piece>[];
  _Piece? _taken;

  /// One move: the slide, then the taken piece going over.
  late final _slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  late final _mate = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  /// The paths drawing themselves.
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  bool get _still => WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
  String? _sel, _dropped;
  List<Mv> _promo = [];
  Offset? _down, _drag;
  bool _wasSelected = false;
  double _s = 0;

  @override
  void initState() {
    super.initState();
    _match();
    if (widget.pos.isMate) _mate.value = 1;
    if (widget.trails.isNotEmpty && !_still) _draw.forward(from: 0);
  }

  @override
  void dispose() {
    _slide.dispose();
    _mate.dispose();
    _draw.dispose();
    super.dispose();
  }

  static String _ways(List<Trail> t) => [for (final x in t) '${x.uci}${x.badge}'].join();

  @override
  void didUpdateWidget(Board old) {
    super.didUpdateWidget(old);
    if (old.pos.fen != widget.pos.fen) {
      _match();
      _sel = _drag = _down = null;
      _promo = [];
      _slide.value = 0;
      _still ? _slide.value = 1 : _slide.forward();
      if (!widget.pos.isMate) {
        _mate.value = 0;
      } else if (_still) {
        _mate.value = 1;
      } else {
        _mate.forward(from: 0);
      }
    }
    if (_ways(old.trails) != _ways(widget.trails)) _still ? _draw.value = 1 : _draw.forward(from: 0);
    if (widget.onMove == null) {
      _sel = _drag = null;
      _promo = [];
    }
  }

  /// Keeps each piece's widget as it moves, so it slides there.
  void _match() {
    for (final p in _pieces) {
      p.from = p.square;
    }
    _taken = null;
    final want = {...widget.pos.pieces};
    final loose = <_Piece>[];
    for (final p in _pieces) {
      if (want[p.square] == (p.type, p.white)) {
        want.remove(p.square);
      } else {
        loose.add(p);
      }
    }
    for (final e in want.entries) {
      _Piece? from;
      double far = 99;
      for (final p in loose.where((p) => p.white == e.value.$2 && (p.type == e.value.$1 || p.type == 'p'))) {
        final double d = 0.0 + (fileOf(p.square) - fileOf(e.key)).abs() + (rankOf(p.square) - rankOf(e.key)).abs() + (p.type == e.value.$1 ? 0 : 20);
        if (d < far) (from, far) = (p, d);
      }
      if (from != null) {
        loose.remove(from);
        from
          ..from = from.square == _dropped ? e.key : from.square
          ..square = e.key
          ..type = e.value.$1;
        // Let go over its square: it's there already.
        if (e.key == _dropped) from.from = e.key;
      } else {
        _pieces.add(_Piece(e.value.$1, e.value.$2, e.key));
      }
    }
    if (loose.length == 1) _taken = loose.first;
    _pieces.removeWhere(loose.contains);
  }

  Offset _at(String s) => widget.whiteBelow
      ? Offset(fileOf(s) * _s, (7 - rankOf(s)) * _s)
      : Offset((7 - fileOf(s)) * _s, rankOf(s) * _s);

  String? _square(Offset o) {
    final f = (o.dx / _s).floor(), r = (o.dy / _s).floor();
    if (f < 0 || f > 7 || r < 0 || r > 7) return null;
    return widget.whiteBelow ? sq(f, 7 - r) : sq(7 - f, r);
  }

  Iterable<Mv> _from(String? s) => widget.onMove == null || s == null ? const [] : widget.pos.legal.where((m) => m.from == s);

  void _try(String from, String to, {bool dropped = false}) {
    final ms = _from(from).where((m) => m.to == to).toList();
    if (ms.isEmpty) return;
    if (ms.length > 1) {
      setState(() => _promo = ms);
      return;
    }
    _dropped = dropped ? to : null;
    _sel = null;
    widget.onMove!(ms.first.uci);
  }

  void _pointerDown(PointerDownEvent e) {
    if (widget.onMove == null || _promo.isNotEmpty) return;
    final s = _square(e.localPosition);
    if (s == null) return;
    _dropped = null;
    final mine = widget.pos.at(s)?.$2 == widget.pos.whiteToMove;
    setState(() {
      _down = e.localPosition;
      _wasSelected = _sel == s;
      if (mine) _sel = s;
    });
  }

  void _pointerMove(PointerMoveEvent e) {
    if (_down == null || _sel == null || _square(_down!) != _sel) return;
    if (_drag == null && (e.localPosition - _down!).distance < 6) return;
    setState(() => _drag = e.localPosition);
  }

  void _pointerUp(PointerUpEvent e) {
    if (_down == null) return;
    final s = _square(e.localPosition), start = _square(_down!), dragged = _drag != null, sel = _sel;
    setState(() => _down = _drag = null);
    if (s == null || sel == null) return;
    if (dragged) {
      if (s != sel) _try(sel, s, dropped: true);
    } else if (s != sel) {
      if (_from(sel).any((m) => m.to == s)) {
        _try(sel, s);
      } else {
        setState(() => _sel = null);
      }
    } else if (_wasSelected && start == s) {
      setState(() => _sel = null);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final side = min(box.maxWidth, box.maxHeight);
    _s = side / 8;
    final l = context.look;
    final to = {for (final m in _from(_sel)) m.to};
    final checked = widget.pos.isCheck
        ? widget.pos.pieces.entries.where((e) => e.value == ('k', widget.pos.whiteToMove)).firstOrNull?.key
        : null;
    final last = widget.last;
    final tints = {
      if (last != null) ...{last.substring(0, 2): inkColor.withValues(alpha: .2), last.substring(2, 4): inkColor.withValues(alpha: .26)},
      // Not `?key:`: with a const value it crashes the web compiler (3.47.8).
      if (checked != null) checked: Look.red.withValues(alpha: .6),
      ...widget.marks,
      if (_sel case final s?) s: inkColor.withValues(alpha: .5),
    };
    final dragging = _drag == null ? null : _pieces.where((p) => p.square == _sel).firstOrNull;
    return Center(
      child: Semantics(
        label: 'Chess board, ${widget.pos.whiteToMove ? 'White' : 'Black'} to move',
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: (_) => setState(() => _down = _drag = null),
          child: SizedBox.square(
            dimension: side,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Squares(l, widget.whiteBelow, tints, last?.substring(0, 2))))),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _PiecesPainter([..._pieces], _taken, dragging, _sel, _at, _s, widget.pos, _slide, _mate)),
                ),
              ),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Trails(widget.trails, _at, _s, _draw)))),
              if (to.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _Dots([for (final s in to) (_at(s), widget.pos.at(s) != null)], _s, l.ink)),
                  ),
                ),
              if (dragging != null)
                Positioned(
                  left: _drag!.dx - _s * .65, top: _drag!.dy - _s * .8, width: _s * 1.3, height: _s * 1.3,
                  child: PieceIcon(dragging.type, white: dragging.white, size: _s * 1.3),
                ),
              if (_promo.isNotEmpty) _choosePromo(l),
            ]),
          ),
        ),
      ),
    );
  });

  Widget _choosePromo(Look l) => Positioned.fill(
    child: ColoredBox(
      color: l.ink.withValues(alpha: .45),
      child: Center(
        child: Material(
          color: l.light,
          shape: const CutBorder(cut: 16),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final t in ['q', 'r', 'b', 'n'])
              IconButton(
                tooltip: 'Make a ${pieceName[t]}',
                icon: PieceIcon(t, white: widget.pos.whiteToMove, size: 52),
                onPressed: () {
                  final m = _promo.firstWhere((m) => m.promo == t);
                  setState(() {
                    _promo = [];
                    _sel = null;
                  });
                  widget.onMove!(m.uci);
                },
              ),
          ]),
        ),
      ),
    ),
  );
}

class _Squares extends CustomPainter {
  _Squares(this.l, this.whiteBelow, this.tints, this.left);

  /// The square just left: only its half in the shade is tinted.
  final String? left;
  final Look l;
  final bool whiteBelow;
  final Map<String, Color> tints;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 8, p = Paint();
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final name = whiteBelow ? sq(x, 7 - y) : sq(7 - x, y);
        final light = (x + y).isEven, r = Rect.fromLTWH(x * s, y * s, s + .5, s + .5);
        canvas.drawRect(r, p..color = light ? l.light : l.dark);
        if (tints[name] case final t?) {
          name == left && t.a < .21
              ? canvas.drawPath(Path()..addPolygon([r.topRight, r.bottomRight, r.bottomLeft], true), p..color = t)
              : canvas.drawRect(r, p..color = t);
        }
        void write(String t, Offset at) => (TextPainter(
          text: TextSpan(text: t, style: TextStyle(fontFamily: 'Gabarito', fontWeight: FontWeight.w600, fontSize: (s * .2).clamp(9, 14), color: inkColor.withValues(alpha: .7))),
          textDirection: TextDirection.ltr,
        )..layout()).paint(canvas, at);
        if (x == 0) write(name[1], Offset(r.left + s * .05, r.top + s * .03));
        if (y == 7) write(name[0], Offset(r.right - min(s * .17, 11), r.bottom - min(s * .27, 19)));
      }
    }
  }

  @override
  bool shouldRepaint(_Squares o) => o.l != l || o.left != left || o.whiteBelow != whiteBelow || o.tints.toString() != tints.toString();
}

class _Dots extends CustomPainter {
  _Dots(this.at, this.s, this.ink);
  final List<(Offset, bool)> at;
  final double s;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    for (final (o, takes) in at) {
      final c = o + Offset(s / 2, s / 2);
      final p = Paint()..color = inkColor.withValues(alpha: .5), r = s * .17, e = s * .28;
      if (takes) {
        // Four corners cut, with the piece in the middle.
        for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]) {
          final k = c + Offset(x * s / 2, y * s / 2);
          canvas.drawPath(Path()..addPolygon([k, k - Offset(x * e, 0), k - Offset(0, y * e)], true), p);
        }
      } else {
        canvas.drawPath(Path()..addPolygon([c - Offset(0, r), c + Offset(r, 0), c + Offset(0, r), c - Offset(r, 0)], true), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots o) => true;
}

/// All the pieces on one sheet. A move lifts, slides and lands; what's taken
/// goes over, away from the piece that takes it.
class _PiecesPainter extends CustomPainter {
  _PiecesPainter(this.pieces, this.taken, this.dragging, this.picked, this.at, this.s, this.pos, this.t, this.mate)
    : super(repaint: Listenable.merge([t, mate]));
  final List<_Piece> pieces;
  final _Piece? taken, dragging;
  final String? picked;
  final Offset Function(String) at;
  final double s;
  final Pos pos;
  final Animation<double> t, mate;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value, go = Curves.easeInOutCubic.transform((v / .55).clamp(0, 1)), full = Size.square(s);
    final lost = mate.value > 0 && pos.isMate ? pos.whiteToMove : null;
    final moving = <_Piece>[];
    _Piece? fallen;
    for (final p in pieces) {
      if (p == dragging) continue;
      if (p.type == 'k' && p.white == lost) {
        fallen = p;
      } else if (v < 1 && p.from != p.square) {
        moving.add(p);
      } else {
        final up = p.square == picked ? s * .07 : 0.0;
        drawPiece(canvas, p.type, p.white, (at(p.square) - Offset(up, up)) & full);
      }
    }
    if (taken case final x? when v < 1) {
      final by = moving.where((p) => p.square == x.square).firstOrNull;
      final fall = Curves.easeIn.transform(((v - .4) / .6).clamp(0, 1)), way = by != null && at(by.from).dx > at(x.square).dx ? -1.0 : 1.0;
      final foot = at(x.square) + Offset(s * (.5 + .28 * way), s * .91);
      canvas
        ..saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - Curves.easeIn.transform(((v - .75) / .25).clamp(0, 1))))
        ..translate(foot.dx + way * s * .35 * fall, foot.dy + s * .12 * fall)
        ..rotate(way * 1.5 * fall)
        ..translate(-foot.dx, -foot.dy);
      drawPiece(canvas, x.type, x.white, at(x.square) & full);
      canvas.restore();
    }
    for (final p in moving) {
      final a = at(p.from), o = Offset.lerp(a, at(p.square), go)!, lift = sin(pi * go) * s * .12;
      final land = .07 * sin(pi * ((v - .55) / .3).clamp(0, 1));
      canvas
        ..save()
        ..translate(o.dx + s / 2 - lift * .6, o.dy + s * .91 - lift)
        ..scale((1 + land) * (1 + lift / s * .8), (1 - land) * (1 + lift / s * .8))
        ..translate(-s / 2, -s * .91);
      drawPiece(canvas, p.type, p.white, Offset.zero & full);
      canvas.restore();
    }
    if (fallen != null) drawToppled(canvas, fallen.white, at(fallen.square) & full, Curves.easeIn.transform(((mate.value - .25) / .6).clamp(0, 1)));
  }

  @override
  bool shouldRepaint(_PiecesPainter o) => true;
}

/// Paths look like walking routes: a rounded line with a pale edge, a small
/// start mark and a lettered stop. Knights walk their corner.
class _Trails extends CustomPainter {
  _Trails(this.trails, this.at, this.s, this.t) : super(repaint: t);
  final List<Trail> trails;
  final Offset Function(String) at;
  final double s;
  final Animation<double> t;

  /// How far trail [i] has come: each starts a little after the one before.
  double _far(int i) => Curves.easeOut.transform(((t.value * (1 + .3 * (trails.length - 1)) - i * .3)).clamp(0, 1));

  @override
  void paint(Canvas canvas, Size size) {
    final half = Offset(s / 2, s / 2);
    double length(Trail t) => (at(t.uci.substring(2, 4)) - at(t.uci.substring(0, 2))).distance;
    // Long ones first, and every stop on top: no letter hides under a line.
    final order = [...trails]..sort((a, b) => length(b).compareTo(length(a)));
    for (final t in order) {
      final a = at(t.uci.substring(0, 2)) + half, b = at(t.uci.substring(2, 4)) + half, d = b - a;
      var path = Path()..moveTo(a.dx, a.dy);
      final knight = (d.dx.abs() - d.dy.abs()).abs() > s * .5 && d.dx.abs() > s * .5 && d.dy.abs() > s * .5;
      if (knight) {
        final corner = d.dx.abs() > d.dy.abs() ? Offset(b.dx, a.dy) : Offset(a.dx, b.dy);
        path.lineTo(corner.dx, corner.dy);
      }
      path.lineTo(b.dx, b.dy);
      final far = _far(trails.indexOf(t));
      if (far <= 0) continue;
      if (far < 1) path = path.computeMetrics().first.extractPath(0, path.computeMetrics().first.length * far);
      final w = s * .15 * (.55 + .45 * t.weight);
      Paint pen(Color c, double width) => Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas
        ..drawPath(path, pen(Colors.white.withValues(alpha: .85), w + s * .06))
        ..drawPath(path, pen(t.color, w))
        ..drawCircle(a, w * .95, Paint()..color = t.color);
    }
    final stops = <String, int>{};
    for (final (i, t) in trails.indexed) {
      final pop = ((_far(i) - .75) / .25).clamp(0.0, 1.0);
      if (pop <= 0) continue;
      final to = t.uci.substring(2, 4);
      // Two paths can end on one square: their stops sit side by side.
      final n = stops[to] = (stops[to] ?? 0) + 1, r = s * (t.badge == null ? .13 : .21) * pop;
      final c = at(to) + half - Offset((n - 1) * s * .34, (n - 1) * s * .34);
      drawStop(canvas, t.shape, c, r, t.badge, t.color);
    }
  }

  @override
  bool shouldRepaint(_Trails o) => true;
}

/// Board and panel: stacked when tall, side by side when wide.
class BoardSplit extends StatelessWidget {
  const BoardSplit({super.key, required this.board, required this.panel, this.foot, this.bar});
  final Widget board, panel;

  /// Stands on the left of the board, [ChanceBar.width] wide.
  final Widget? bar;
  final Widget? foot;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final w = box.maxWidth, h = box.maxHeight, extra = bar == null ? 0.0 : ChanceBar.width + 4;
    Widget squares(double side) => SizedBox(
      width: side + extra, height: side,
      child: bar == null ? board : Row(children: [SizedBox(width: ChanceBar.width, child: bar), const SizedBox(width: 4), Expanded(child: board)]),
    );
    if (w > h * 1.05) {
      final side = min(h - 24, w - 16 * 3 - 300 - extra);
      final panelW = min(420.0, w - side - 48 - extra);
      return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: squares(side)),
        SizedBox(
          width: panelW, height: side + 16,
          child: Column(children: [
            Expanded(child: SingleChildScrollView(padding: const EdgeInsets.only(top: 8, right: 4), child: panel)),
            if (foot != null) Padding(padding: const EdgeInsets.only(top: 8), child: foot),
          ]),
        ),
        const SizedBox(width: 12),
      ]);
    }
    final side = min(w - extra, h * .6);
    return Column(children: [
      squares(side),
      Expanded(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(max(12, (w - 620) / 2), 10, max(12, (w - 620) / 2), 12), child: panel)),
      if (foot != null) Padding(padding: EdgeInsets.fromLTRB(max(12, (w - 620) / 2), 4, max(12, (w - 620) / 2), 10), child: foot),
    ]);
  });
}
