import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/rules.dart';
import 'look.dart';

/// A way drawn on the board: from square to square, with a badge at the end.
class Trail {
  const Trail(this.uci, this.color, {this.badge, this.weight = 1});
  final String uci;
  final Color color;
  final String? badge;

  /// 1 for the move itself, less for later ones.
  final double weight;
}

class _Piece {
  _Piece(this.id, this.type, this.white, this.square);
  final int id;
  String type;
  final bool white;
  String square;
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

class _BoardState extends State<Board> {
  final _pieces = <_Piece>[];
  int _nextId = 0;
  String? _sel, _dropped;
  List<Mv> _promo = [];
  Offset? _down, _drag;
  bool _wasSelected = false;
  double _s = 0;

  @override
  void initState() {
    super.initState();
    _match();
  }

  @override
  void didUpdateWidget(Board old) {
    super.didUpdateWidget(old);
    if (old.pos.fen != widget.pos.fen) {
      _match();
      _sel = _drag = _down = null;
      _promo = [];
    }
    if (widget.onMove == null) {
      _sel = _drag = null;
      _promo = [];
    }
  }

  /// Keeps each piece's widget as it moves, so it slides there.
  void _match() {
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
          ..square = e.key
          ..type = e.value.$1;
      } else {
        _pieces.add(_Piece(_nextId++, e.value.$1, e.value.$2, e.key));
      }
    }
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
    final l = context.look, still = MediaQuery.of(context).disableAnimations;
    final to = {for (final m in _from(_sel)) m.to};
    final checked = widget.pos.isCheck
        ? widget.pos.pieces.entries.where((e) => e.value == ('k', widget.pos.whiteToMove)).firstOrNull?.key
        : null;
    final last = widget.last;
    final tints = {
      if (last != null) ...{last.substring(0, 2): const Color(0x66F2C230), last.substring(2, 4): const Color(0x88F2C230)},
      // Not `?key:`: with a const value it crashes the web compiler (3.47.8).
      if (checked != null) checked: Look.red.withValues(alpha: .6),
      ...widget.marks,
      if (_sel case final s?) s: const Color(0xAAF2C230),
    };
    Widget piece(_Piece p) => SvgPicture.asset('assets/pieces/${p.white ? 'w' : 'b'}${p.type.toUpperCase()}.svg', width: _s, height: _s);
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
              Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Squares(l, widget.whiteBelow, tints)))),
              for (final p in _pieces)
                if (p != dragging)
                  AnimatedPositioned(
                    key: ValueKey(p.id),
                    duration: still || p.square == _dropped ? Duration.zero : const Duration(milliseconds: 190),
                    curve: Curves.easeOutCubic,
                    left: _at(p.square).dx, top: _at(p.square).dy, width: _s, height: _s,
                    child: piece(p),
                  ),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Trails(widget.trails, _at, _s, widget.whiteBelow)))),
              if (to.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _Dots([for (final s in to) (_at(s), widget.pos.at(s) != null)], _s, l.ink)),
                  ),
                ),
              if (dragging != null)
                Positioned(
                  left: _drag!.dx - _s * .65, top: _drag!.dy - _s * .8, width: _s * 1.3, height: _s * 1.3,
                  child: SvgPicture.asset('assets/pieces/${dragging.white ? 'w' : 'b'}${dragging.type.toUpperCase()}.svg'),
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
          borderRadius: BorderRadius.circular(16),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final t in ['q', 'r', 'b', 'n'])
              IconButton(
                tooltip: 'Make a ${pieceName[t]}',
                icon: SvgPicture.asset('assets/pieces/${widget.pos.whiteToMove ? 'w' : 'b'}${t.toUpperCase()}.svg', width: 52, height: 52),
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
  _Squares(this.l, this.whiteBelow, this.tints);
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
        if (tints[name] case final t?) canvas.drawRect(r, p..color = t);
        void write(String t, Offset at) => (TextPainter(
          text: TextSpan(text: t, style: TextStyle(fontFamily: 'Gabarito', fontWeight: FontWeight.w600, fontSize: (s * .2).clamp(9, 14), color: const Color(0xFF3A2C52))),
          textDirection: TextDirection.ltr,
        )..layout()).paint(canvas, at);
        if (x == 0) write(name[1], Offset(r.left + s * .05, r.top + s * .03));
        if (y == 7) write(name[0], Offset(r.right - min(s * .17, 11), r.bottom - min(s * .27, 19)));
      }
    }
  }

  @override
  bool shouldRepaint(_Squares o) => o.l != l || o.whiteBelow != whiteBelow || o.tints.toString() != tints.toString();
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
      final p = Paint()..color = const Color(0xFF241A35).withValues(alpha: .42);
      if (takes) {
        canvas.drawCircle(c, s * .44, p..style = PaintingStyle.stroke..strokeWidth = s * .08);
      } else {
        canvas.drawCircle(c, s * .15, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots o) => true;
}

/// Paths look like walking routes: a rounded line with a pale edge, a small
/// start mark and a lettered stop. Knights walk their corner.
class _Trails extends CustomPainter {
  _Trails(this.trails, this.at, this.s, this.whiteBelow);
  final List<Trail> trails;
  final Offset Function(String) at;
  final double s;
  final bool whiteBelow;

  @override
  void paint(Canvas canvas, Size size) {
    final half = Offset(s / 2, s / 2);
    double length(Trail t) => (at(t.uci.substring(2, 4)) - at(t.uci.substring(0, 2))).distance;
    // Long ones first, and every stop on top: no letter hides under a line.
    final order = [...trails]..sort((a, b) => length(b).compareTo(length(a)));
    for (final t in order) {
      final a = at(t.uci.substring(0, 2)) + half, b = at(t.uci.substring(2, 4)) + half, d = b - a;
      final path = Path()..moveTo(a.dx, a.dy);
      final knight = (d.dx.abs() - d.dy.abs()).abs() > s * .5 && d.dx.abs() > s * .5 && d.dy.abs() > s * .5;
      if (knight) {
        final corner = d.dx.abs() > d.dy.abs() ? Offset(b.dx, a.dy) : Offset(a.dx, b.dy);
        path.lineTo(corner.dx, corner.dy);
      }
      path.lineTo(b.dx, b.dy);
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
    for (final t in trails) {
      final to = t.uci.substring(2, 4);
      // Two paths can end on one square: their stops sit side by side.
      final n = stops[to] = (stops[to] ?? 0) + 1, r = s * (t.badge == null ? .13 : .22);
      final c = at(to) + half - Offset((n - 1) * s * .34, (n - 1) * s * .34);
      canvas
        ..drawCircle(c, r + s * .03, Paint()..color = Colors.white)
        ..drawCircle(c, r, Paint()..color = t.color);
      if (t.badge != null) {
        final tp = TextPainter(
          text: TextSpan(text: t.badge, style: TextStyle(fontFamily: 'Gabarito', fontWeight: FontWeight.w800, fontSize: s * .3, height: 1, color: Colors.white)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_Trails o) => true;
}

/// Board and panel: stacked when tall, side by side when wide.
class BoardSplit extends StatelessWidget {
  const BoardSplit({super.key, required this.board, required this.panel, this.foot});
  final Widget board, panel;
  final Widget? foot;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final w = box.maxWidth, h = box.maxHeight;
    if (w > h * 1.05) {
      final side = min(h - 24, w - 16 * 3 - 300);
      final panelW = min(420.0, w - side - 48);
      return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: SizedBox.square(dimension: side, child: board)),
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
    final side = min(w, h * .6);
    return Column(children: [
      SizedBox(width: side, height: side, child: board),
      Expanded(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(max(12, (w - 620) / 2), 10, max(12, (w - 620) / 2), 12), child: panel)),
      if (foot != null) Padding(padding: EdgeInsets.fromLTRB(max(12, (w - 620) / 2), 4, max(12, (w - 620) / 2), 10), child: foot),
    ]);
  });
}
