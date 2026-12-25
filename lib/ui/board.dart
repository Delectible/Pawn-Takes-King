import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../core/rules.dart';
import '../core/sound.dart' if (dart.library.js_interop) '../core/sound_web.dart';
import '../core/store.dart';
import 'art.dart';
import 'chance_bar.dart';
import 'look.dart';
import 'paper.dart';
import 'sprites.dart';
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
  String? _dropped;
  List<Mv> _promo = [];
  Offset? _down;

  /// Where the finger holds the dragged piece. Only that piece follows it:
  /// nothing else is built or drawn again.
  final _drag = ValueNotifier<Offset?>(null);

  /// A piece picked up hovers: [_rise] lifts it and [_bob] keeps it gently
  /// going up and down. Let go, [_sink] sets it down from [_start], where it
  /// was.
  late final _rise = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final _sink = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _letGo = null);
    });
  _Piece? _held, _letGo;
  double _start = 0;

  /// How high, in squares.
  double get _high => Curves.easeOutCubic.transform(_rise.value) * (.13 + .035 * sin(2 * pi * _bob.value));
  double get _low => _start * (1 - Curves.easeInOut.transform(_sink.value));

  String? _selected;
  String? get _sel => _selected;
  set _sel(String? s) {
    if (s == _selected) return;
    _selected = s;
    if (_held != null) {
      _start = _high;
      _letGo = _held;
      _held = null;
      _bob.stop();
      _sink.value = 0;
      _still ? _sink.value = 1 : _sink.forward().ignore();
    }
    if (s == null) return;
    _held = _pieces.where((p) => p.square == s).firstOrNull;
    if (_held == _letGo) _letGo = null;
    _bob.value = 0;
    if (_still) {
      _rise.value = 1;
      return;
    }
    _rise.forward(from: 0).ignore();
    _bob.repeat().ignore();
  }

  // --- Keys: arrows go over the squares, Enter picks up and sets down, Escape
  // lets go, and a move can be typed as it's written (Nf3, e4, O-O).

  final _focus = FocusNode();
  String? _cursor;
  String _typed = '';

  static final _arrows = {
    LogicalKeyboardKey.arrowLeft: (-1, 0), LogicalKeyboardKey.arrowRight: (1, 0),
    LogicalKeyboardKey.arrowUp: (0, 1), LogicalKeyboardKey.arrowDown: (0, -1),
  };

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent || widget.onMove == null || _promo.isNotEmpty) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isAltPressed) return KeyEventResult.ignored;
    if (_arrows[e.logicalKey] case (final int x, final int y)?) {
      final k = widget.whiteBelow ? 1 : -1, c = _cursor;
      setState(() => _cursor = c == null
          ? _sel ?? (widget.whiteBelow ? 'e2' : 'd7')
          : sq((fileOf(c) + x * k).clamp(0, 7), (rankOf(c) + y * k).clamp(0, 7)));
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.space) {
      if (_cursor case final c?) _pick(c);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.escape && (_sel != null || _typed.isNotEmpty)) {
      setState(() => _sel = null);
      _typed = '';
      return KeyEventResult.handled;
    }
    if (e.character case final c? when RegExp(r'^[a-hA-H1-8KQRBNxO0=-]$').hasMatch(c)) {
      _type(c);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  static String _plain(String san) => san.replaceAll(RegExp('[+#x=]'), '').replaceAll('0', 'O');

  void _type(String c) {
    final all = {for (final m in widget.pos.legal) m.uci: _plain(widget.pos.san(m.uci))};
    var t = _typed + _plain(c);
    if (!all.values.any((s) => s.startsWith(t))) t = _plain(c);
    _typed = t;
    // Played as soon as it can only be one: O-O waits for a third O.
    final hit = all.entries.where((e) => e.value.startsWith(t)).toList();
    if (hit.length == 1 && hit.single.value == t) {
      _typed = '';
      _sel = null;
      widget.onMove!(hit.single.key);
    }
  }

  /// Picks up what's there, or puts down what's held.
  void _pick(String s) {
    if (widget.onMove == null || _promo.isNotEmpty) return;
    if (_sel case final from? when _from(from).any((m) => m.to == s)) return _try(from, s);
    final mine = widget.pos.at(s)?.$2 == widget.pos.whiteToMove;
    setState(() => _sel = mine && _sel != s ? s : null);
  }

  /// How high the piece now moving was when it set off.
  double _off = 0;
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
    _rise.dispose();
    _bob.dispose();
    _sink.dispose();
    _drag.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Heard as the piece lands. Not when a whole other position comes.
  void _sound(Pos old) {
    if (!Store.it.feel.value.sounds || widget.last == null || !old.isLegal(widget.last!) || old.play(widget.last!).key != widget.pos.key) return;
    final p = widget.pos, took = p.pieces.length < old.pieces.length;
    knock(p.isOver ? Knock.end : p.isCheck ? Knock.check : took ? Knock.take : Knock.move, after: _still || _dropped != null ? 0 : .2);
  }

  static String _ways(List<Trail> t) => [for (final x in t) '${x.uci}${x.badge}'].join();

  @override
  void didUpdateWidget(Board old) {
    super.didUpdateWidget(old);
    if (old.pos.fen != widget.pos.fen) {
      _match();
      _sel = _drag.value = _down = null;
      _off = 0;
      if (_letGo case final p?) {
        if (!_pieces.contains(p)) {
          _letGo = null;
        } else if (p.from != p.square) {
          // It goes on from the height it had.
          _off = _low;
          _letGo = null;
        }
      }
      _promo = [];
      _typed = '';
      _sound(old.pos);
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
      _sel = _drag.value = null;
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
      _cursor = null;
      _down = e.localPosition;
      _wasSelected = _sel == s;
      if (mine) _sel = s;
    });
  }

  void _pointerMove(PointerMoveEvent e) {
    if (_down == null || _sel == null || _square(_down!) != _sel) return;
    if (_drag.value == null && (e.localPosition - _down!).distance < 6) return;
    final first = _drag.value == null;
    _drag.value = e.localPosition;
    if (first) setState(() {});
  }

  void _pointerUp(PointerUpEvent e) {
    if (_down == null) return;
    final s = _square(e.localPosition), start = _square(_down!), dragged = _drag.value != null, sel = _sel;
    setState(() => _down = _drag.value = null);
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
      // Light enough to see the shadow of what hovers over it.
      if (_sel case final s?) s: inkColor.withValues(alpha: .26),
    };
    final sheet = PieceSheet.of(_s, MediaQuery.devicePixelRatioOf(context));
    final dragging = _drag.value == null ? null : _pieces.where((p) => p.square == _sel).firstOrNull;
    return Center(
      child: Semantics(
        container: true, explicitChildNodes: true,
        label: 'Chess board, ${widget.pos.whiteToMove ? 'White' : 'Black'} to move',
        child: Focus(
          focusNode: _focus,
          canRequestFocus: widget.onMove != null,
          autofocus: widget.onMove != null,
          onKeyEvent: _key,
          child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: (_) => setState(() => _down = _drag.value = null),
          child: SizedBox.square(
            dimension: side,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Squares(l, widget.whiteBelow, tints, last?.substring(0, 2))))),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _PiecesPainter(sheet, [for (final p in _pieces) if (p != dragging && p != _held && p != _letGo) p], _taken, _off, _at, _s, widget.pos, _slide, _mate)),
                ),
              ),
              if (_letGo case final p?)
                Positioned.fill(child: RepaintBoundary(child: IgnorePointer(child: CustomPaint(painter: _HoverPainter(sheet, p.type, p.white, _at(p.square) & Size.square(_s), () => _low, _sink))))),
              if (_held case final p? when dragging == null)
                Positioned.fill(child: RepaintBoundary(child: IgnorePointer(child: CustomPaint(painter: _HoverPainter(sheet, p.type, p.white, _at(p.square) & Size.square(_s), () => _high, Listenable.merge([_rise, _bob])))))),
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Trails(widget.trails, _at, _s, _draw)))),
              if (to.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _Dots([for (final s in to) (_at(s), widget.pos.at(s) != null)], _s, l.ink)),
                  ),
                ),
              if (dragging != null)
                Positioned.fill(
                  child: RepaintBoundary(child: IgnorePointer(child: CustomPaint(painter: _DragPainter(PieceSheet.of(_s * 1.3, MediaQuery.devicePixelRatioOf(context)), dragging.type, dragging.white, _s * 1.3, _drag)))),
                ),
              if (_cursor case final c? when widget.onMove != null)
                Positioned.fromRect(
                  rect: _at(c) & Size.square(_s),
                  child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: inkColor, width: 4)), child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2))))),
                ),
              // For screen readers: what stands where, and a tap on it.
              Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Spoken(widget.pos, _sel, to, _at, _s, widget.onMove == null ? null : _pick)))),
              if (_promo.isNotEmpty) _choosePromo(l),
            ]),
          ),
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

/// Draws nothing: names the squares for a screen reader, when there is one.
class _Spoken extends CustomPainter {
  _Spoken(this.pos, this.sel, this.to, this.at, this.s, this.onPick);
  final Pos pos;
  final String? sel;
  final Set<String> to;
  final Offset Function(String) at;
  final double s;
  final ValueChanged<String>? onPick;
  @override
  void paint(Canvas canvas, Size size) {}

  @override
  SemanticsBuilderCallback get semanticsBuilder => (_) => [
    for (var r = 7; r >= 0; r--)
      for (var f = 0; f < 8; f++)
        if (sq(f, r) case final n)
          CustomPainterSemantics(
            rect: at(n) & Size.square(s),
            properties: SemanticsProperties(
              label: '$n${switch (pos.at(n)) { (final t, final w) => ', ${w ? 'white' : 'black'} ${pieceName[t]}', null => '' }}${to.contains(n) ? ', can go here' : ''}',
              selected: n == sel ? true : null, button: onPick != null, textDirection: TextDirection.ltr,
              onTap: onPick == null ? null : () => onPick!(n),
            ),
          ),
  ];

  @override
  bool shouldRepaint(_Spoken o) => false;
  @override
  bool shouldRebuildSemantics(_Spoken o) => o.pos != pos || o.sel != sel || o.s != s || (o.onPick == null) != (onPick == null) || o.at('a1') != at('a1');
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
    // The same kind of thing together (squares, tints, letters): the browser
    // then draws each kind in one go.
    final s = size.width / 8, p = Paint(), dark = Path(), words = <(String, Offset)>[];
    canvas.drawRect(Offset.zero & size, p..color = l.light);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        if ((x + y).isOdd) dark.addRect(Rect.fromLTWH(x * s, y * s, s, s));
      }
    }
    canvas.drawPath(dark, p..color = l.dark);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final name = whiteBelow ? sq(x, 7 - y) : sq(7 - x, y);
        final r = Rect.fromLTWH(x * s, y * s, s, s);
        if (tints[name] case final t?) {
          name == left && t.a < .21
              ? canvas.drawPath(Path()..addPolygon([r.topRight, r.bottomRight, r.bottomLeft], true), p..color = t)
              : canvas.drawRect(r, p..color = t);
        }
        if (x == 0) words.add((name[1], Offset(r.left + s * .05, r.top + s * .03)));
        if (y == 7) words.add((name[0], Offset(r.right - min(s * .17, 11), r.bottom - min(s * .27, 19))));
      }
    }
    if (s < 24) return; // Too small to read.
    final style = TextStyle(fontFamily: 'Gabarito', fontWeight: FontWeight.w600, fontSize: (s * .2).clamp(9, 14), color: inkColor.withValues(alpha: .7));
    for (final (t, at) in words) {
      (TextPainter(text: TextSpan(text: t, style: style), textDirection: TextDirection.ltr)..layout()).paint(canvas, at);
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
  bool shouldRepaint(_Dots o) => o.s != s || o.ink != ink || !listEquals(o.at, at);
}

/// All the pieces on one sheet. A move lifts, slides and lands; what's taken
/// goes over, away from the piece that takes it.
class _PiecesPainter extends CustomPainter {
  _PiecesPainter(this.sheet, this.pieces, this.taken, this.off, this.at, this.s, this.pos, this.t, this.mate)
    : _corner = at('a1'), super(repaint: Listenable.merge([t, mate]));
  final PieceSheet sheet;

  /// Those standing or moving here: not the one in your hand.
  final List<_Piece> pieces;
  final _Piece? taken;

  /// How high the one that moves set off, in squares.
  final double off;
  final Offset _corner;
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
      if (p.type == 'k' && p.white == lost) {
        fallen = p;
      } else if (v < 1 && p.from != p.square) {
        moving.add(p);
      } else {
        sheet.draw(canvas, p.type, p.white, at(p.square) & full);
      }
    }
    if (taken case final x? when v < 1) {
      final by = moving.where((p) => p.square == x.square).firstOrNull;
      final fall = Curves.easeIn.transform(((v - .4) / .6).clamp(0, 1)), way = by != null && at(by.from).dx > at(x.square).dx ? -1.0 : 1.0;
      final foot = at(x.square) + Offset(s * (.5 + .28 * way), s * .91);
      canvas
        ..save()
        ..translate(foot.dx + way * s * .35 * fall, foot.dy + s * .12 * fall)
        ..rotate(way * 1.5 * fall)
        ..translate(-foot.dx, -foot.dy);
      sheet.draw(canvas, x.type, x.white, at(x.square) & full, alpha: 1 - Curves.easeIn.transform(((v - .75) / .25).clamp(0, 1)));
      canvas.restore();
    }
    for (final p in moving) {
      final a = at(p.from), o = Offset.lerp(a, at(p.square), go)!, lift = max(sin(pi * go) * s * .12, off * s * (1 - go));
      final land = .07 * sin(pi * ((v - .55) / .3).clamp(0, 1));
      canvas
        ..save()
        ..translate(o.dx + s / 2 - lift * .6, o.dy + s * .91 - lift)
        ..scale((1 + land) * (1 + lift / s * .8), (1 - land) * (1 + lift / s * .8))
        ..translate(-s / 2, -s * .91);
      sheet.draw(canvas, p.type, p.white, Offset.zero & full);
      canvas.restore();
    }
    if (fallen != null) drawToppled(canvas, fallen.white, at(fallen.square) & full, Curves.easeIn.transform(((mate.value - .25) / .6).clamp(0, 1)));
  }

  @override
  bool shouldRepaint(_PiecesPainter o) =>
      o.sheet != sheet || o.s != s || o.pos.fen != pos.fen || o.taken != taken || o.off != off || o._corner != _corner || !listEquals(o.pieces, pieces);
}

/// A piece in the air over its square: it grows a little as it rises, and its
/// shadow stays on the board, slides away from under it and gets fainter.
class _HoverPainter extends CustomPainter {
  _HoverPainter(this.sheet, this.type, this.white, this.box, this.high, Listenable t) : super(repaint: t);
  final PieceSheet sheet;
  final String type;
  final bool white;
  final Rect box;
  final double Function() high;

  @override
  void paint(Canvas canvas, Size size) {
    final h = high(), s = box.width, big = 1 + h * .55;
    sheet.draw(canvas, type, white, box.shift(Offset(h * s * .62, h * s * .3)), cut: Cut.shadow, alpha: (1 - h).clamp(0, 1));
    // Bigger around its foot, so it rises straight up.
    sheet.draw(canvas, type, white, Rect.fromLTWH(box.left - s * (big - 1) / 2, box.top - s * .91 * (big - 1) - h * s, s * big, s * big), cut: Cut.bare);
  }

  @override
  bool shouldRepaint(_HoverPainter o) => o.sheet != sheet || o.type != type || o.white != white || o.box != box;
}

/// The piece under the finger.
class _DragPainter extends CustomPainter {
  _DragPainter(this.sheet, this.type, this.white, this.size, this.at) : super(repaint: at);
  final PieceSheet sheet;
  final String type;
  final bool white;
  final double size;
  final ValueNotifier<Offset?> at;

  @override
  void paint(Canvas canvas, Size _) {
    final o = at.value;
    if (o != null) sheet.draw(canvas, type, white, Rect.fromLTWH(o.dx - size * .5, o.dy - size * .615, size, size));
  }

  @override
  bool shouldRepaint(_DragPainter o) => o.sheet != sheet || o.type != type || o.white != white || o.size != size;
}

/// Paths look like walking routes: a rounded line with a pale edge, a small
/// start mark and a lettered stop. Knights walk their corner.
class _Trails extends CustomPainter {
  _Trails(this.trails, this.at, this.s, this.t) : _corner = at('a1'), super(repaint: t);
  final List<Trail> trails;
  final Offset Function(String) at;
  final Offset _corner;
  late final _what = [for (final t in trails) (t.uci, t.color, t.badge, t.weight)];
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
  bool shouldRepaint(_Trails o) => o.s != s || o._corner != _corner || !listEquals(o._what, _what);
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
