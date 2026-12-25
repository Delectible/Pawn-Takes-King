import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'art.dart';

/// How pages change: red sweeps over the page you're on, the pages swap
/// behind it, and the red moves on. Only one page is ever drawn, nothing is
/// clipped, and the red waits until the new page is painted, so building it
/// can't make the swipe skip. (Learnt from Duel and the hub, 2026-12-25.)
class SwipeRoute<T> extends PageRouteBuilder<T> {
  SwipeRoute(Widget page)
    : super(
        pageBuilder: (_, _, _) => page,
        transitionDuration: over,
        reverseTransitionDuration: over + off,
      );

  // The controller itself: the animation handed in says "complete" for a
  // moment at the start, while Flutter looks for heroes.
  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => _Swipe(t: controller!, child: child);

  /// The red coming over, and moving on.
  static const over = Duration(milliseconds: 150), off = Duration(milliseconds: 210);

  static Completer<void>? _moving;

  /// When nothing moves: heavy work waits for this.
  static Future<void> get done async {
    while (_moving != null) {
      await _moving!.future;
    }
  }

  static void _start() => _moving ??= Completer();
  static void _end() {
    _moving?.complete();
    _moving = null;
  }

  /// Going back, the page underneath stays out of it until the red covers all.
  @override
  bool didPop(T? result) {
    final gone = super.didPop(result), a = controller;
    if (a != null && a.value > _Swipe.half && overlayEntries.isNotEmpty) {
      final page = overlayEntries.first..opaque = true;
      void free() {
        if (a.value > _Swipe.half) return;
        a.removeListener(free);
        page.opaque = false;
      }

      a.addListener(free);
    }
    return gone;
  }
}

class _Swipe extends StatefulWidget {
  const _Swipe({required this.t, required this.child});
  final Animation<double> t;
  final Widget child;

  /// Where on the way back the red covers everything.
  static const half = .5;
  @override
  State<_Swipe> createState() => _SwipeState();
}

class _SwipeState extends State<_Swipe> with SingleTickerProviderStateMixin {
  late final _off = AnimationController(vsync: this, duration: SwipeRoute.off);

  /// The new page is in the tree. It stays out until the red covers all.
  bool _in = false;
  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    SwipeRoute._start();
    widget.t.addStatusListener(_status);
    _off.addStatusListener((s) {
      if (s == AnimationStatus.completed) SwipeRoute._end();
    });
    if (widget.t.isCompleted) _swap();
  }

  void _status(AnimationStatus s) {
    if (s == AnimationStatus.completed) _swap();
    if (s == AnimationStatus.reverse) SwipeRoute._start();
    if (s == AnimationStatus.dismissed) SwipeRoute._end();
  }

  Future<void> _swap() async {
    if (_in) return;
    setState(() => _in = true);
    // One frame builds and paints it, the next shows it's done.
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
    if (mounted) _off.forward().ignore();
  }

  @override
  void dispose() {
    widget.t.removeStatusListener(_status);
    _off.dispose();
    SwipeRoute._end();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_still) {
      // No red at all: the page is simply there.
      if (!_in) _in = true;
      return _Now(done: SwipeRoute._end, child: widget.child);
    }
    return AnimatedBuilder(
      animation: Listenable.merge([widget.t, _off]),
      child: widget.child,
      builder: (context, child) {
        final t = widget.t.value, back = widget.t.status == AnimationStatus.reverse || widget.t.status == AnimationStatus.dismissed;
        // How far each edge of the red has come, 0 to 1.
        final (double tail, double front) = !_in
            ? (0, Curves.easeIn.transform(t))
            : !back
            ? (Curves.easeOut.transform(_off.value), 1)
            : t > _Swipe.half
            ? (Curves.easeOut.transform((t - _Swipe.half) / (1 - _Swipe.half)), 1)
            : (0, Curves.easeIn.transform(t / _Swipe.half));
        return Stack(fit: StackFit.passthrough, children: [
          if (_in) Offstage(offstage: back && t <= _Swipe.half, child: child),
          if (front > tail) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Red(tail, front)))),
        ]);
      },
    );
  }
}

class _Now extends StatefulWidget {
  const _Now({required this.done, required this.child});
  final VoidCallback done;
  final Widget child;
  @override
  State<_Now> createState() => _NowState();
}

class _NowState extends State<_Now> {
  @override
  void initState() {
    super.initState();
    widget.done();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The red between two edges, both on the diagonal a pawn takes on.
class _Red extends CustomPainter {
  _Red(this.tail, this.front);
  final double tail, front;

  @override
  void paint(Canvas canvas, Size s) {
    final slant = s.height * .5;
    // Top and bottom of an edge that has come [f] of the way.
    double low(double f) => -slant + (s.width + slant) * f;
    final a = low(tail), b = low(front);
    canvas.drawPath(
      Path()..addPolygon([Offset(a + slant, 0), Offset(b + slant, 0), Offset(b, s.height), Offset(a, s.height)], true),
      Paint()..color = redColor,
    );
  }

  @override
  bool shouldRepaint(_Red o) => o.tail != tail || o.front != front;
}
