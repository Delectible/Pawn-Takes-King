import 'dart:math';

import 'package:flutter/material.dart';

import '../../ui/look.dart';

/// Your rating over time: one line, the next range as a mark to reach. Drag
/// or hover for a day.
class RatingChart extends StatefulWidget {
  const RatingChart(this.points, {super.key, this.goal, this.height = 170});
  final List<(int, int)> points;
  final int? goal;
  final double height;
  @override
  State<RatingChart> createState() => _RatingChartState();
}

class _RatingChartState extends State<RatingChart> {
  int? _at;

  void _touch(double x, double w) {
    final p = widget.points, m = _Map(p, widget.goal, Size(w, widget.height));
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if ((m.x(p[i].$1) - x).abs() < (m.x(p[best].$1) - x).abs()) best = i;
    }
    setState(() => _at = best);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final w = box.maxWidth, p = widget.points;
    final painter = _ChartPainter(p, widget.goal, _at, context.look, context.type.bodySmall!, context.type.titleMedium!);
    return Semantics(
      label: 'Your rating, from ${p.first.$2} on ${dayOf(p.first.$1)} to ${p.last.$2} on ${dayOf(p.last.$1)}',
      child: MouseRegion(
        onHover: (e) => _touch(e.localPosition.dx, w),
        onExit: (_) => setState(() => _at = null),
        child: GestureDetector(
          onTapDown: (d) => _touch(d.localPosition.dx, w),
          onHorizontalDragUpdate: (d) => _touch(d.localPosition.dx, w),
          child: CustomPaint(size: Size(w, widget.height), painter: painter),
        ),
      ),
    );
  });
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String dayOf(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day} ${_months[d.month - 1]}${d.year == DateTime.now().year ? '' : ' ${d.year}'}';
}

class _Map {
  _Map(this.p, int? goal, this.size) {
    var a = p.first.$2, b = a;
    for (final x in p) {
      a = min(a, x.$2);
      b = max(b, x.$2);
    }
    // The goal belongs in the picture when it's within reach of the line.
    if (goal != null && goal - b <= max(150, b - a)) b = max(b, goal);
    low = ((a - 15) / 50).floor() * 50;
    high = ((b + 15) / 50).ceil() * 50;
  }
  final List<(int, int)> p;
  final Size size;
  late final int low, high;
  static const left = 40.0, right = 12.0, top = 24.0, bottom = 24.0;
  double x(int t) {
    final a = p.first.$1, b = p.last.$1, w = size.width - left - right;
    return a == b ? left + w : left + w * (t - a) / (b - a);
  }

  double y(int r) => size.height - bottom - (size.height - top - bottom) * (r - low) / (high - low);
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.p, this.goal, this.at, this.l, this.small, this.strong);
  final List<(int, int)> p;
  final int? goal, at;
  final Look l;
  final TextStyle small, strong;

  @override
  void paint(Canvas canvas, Size size) {
    final m = _Map(p, goal, size);
    TextPainter words(String s, TextStyle t) => TextPainter(text: TextSpan(text: s, style: t), textDirection: TextDirection.ltr)..layout();
    void put(String s, TextStyle t, Offset o, {double ax = 0}) {
      final w = words(s, t);
      final double x = (o.dx - w.width * ax).clamp(0.0, max(0.0, size.width - w.width));
      w.paint(canvas, Offset(x, o.dy - w.height / 2));
    }

    final span = m.high - m.low, every = span <= 150 ? 50 : span <= 400 ? 100 : span <= 1000 ? 200 : 500;
    final grid = Paint()..color = l.line..strokeWidth = 1;
    for (int r = (m.low / every).ceil() * every; r <= m.high; r += every) {
      if (r == goal) continue;
      canvas.drawLine(Offset(_Map.left, m.y(r)), Offset(size.width - _Map.right, m.y(r)), grid);
      put('$r', small, Offset(_Map.left - 8, m.y(r)), ax: 1);
    }
    if (goal case final g? when g >= m.low && g <= m.high) {
      final dash = Paint()..color = l.ink..strokeWidth = 1.5;
      for (double x = _Map.left; x < size.width - _Map.right; x += 9) {
        canvas.drawLine(Offset(x, m.y(g)), Offset(min(x + 5, size.width - _Map.right), m.y(g)), dash);
      }
      put('$g', small.copyWith(color: l.ink, fontWeight: FontWeight.w600), Offset(_Map.left - 8, m.y(g)), ax: 1);
    }
    put(dayOf(p.first.$1), small, Offset(_Map.left, size.height - 9));
    if (p.length > 1) put(dayOf(p.last.$1), small, Offset(size.width - _Map.right, size.height - 9), ax: 1);

    final line = Path()..moveTo(m.x(p.first.$1), m.y(p.first.$2));
    for (final x in p.skip(1)) {
      line.lineTo(m.x(x.$1), m.y(x.$2));
    }
    canvas.drawPath(line, Paint()..color = Look.red..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    final on = p[at ?? p.length - 1], o = Offset(m.x(on.$1), m.y(on.$2));
    if (at != null) canvas.drawLine(Offset(o.dx, _Map.top), Offset(o.dx, size.height - _Map.bottom), Paint()..color = l.soft..strokeWidth = 1);
    canvas
      ..drawCircle(o, 7, Paint()..color = l.card)
      ..drawCircle(o, 5, Paint()..color = Look.red);
    if (at != null) put('${on.$2}, ${dayOf(on.$1)}', strong, Offset(o.dx, 9), ax: .5);
  }

  @override
  bool shouldRepaint(_ChartPainter o) => o.p != p || o.at != at || o.l != l || o.goal != goal;
}
