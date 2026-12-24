import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/judge.dart';
import '../../core/rules.dart';
import '../../ui/board.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';

/// "Show me why": your move, then what punishes it, played out on the board.
class WhyPage extends StatefulWidget {
  const WhyPage({super.key, required this.from, required this.played, required this.reply, required this.chance});
  final Pos from;
  final String played;
  final List<String> reply;

  /// Your winning chance after the move.
  final double chance;

  /// Whether there's enough to show.
  static bool can(Pos from, String played, List<String> reply, double chance) =>
      reply.isNotEmpty && from.isLegal(played) && punishment(from.play(played), reply, chance) != null;

  @override
  State<WhyPage> createState() => _WhyPageState();
}

class _WhyPageState extends State<WhyPage> {
  late final List<Pos> _line = [widget.from];
  late final List<String> _moves = [];
  late final ({String san, String why}) _p;
  int _at = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    for (final m in [widget.played, ...widget.reply.take(5)]) {
      if (!_line.last.isLegal(m)) break;
      _moves.add(m);
      _line.add(_line.last.play(m));
    }
    _p = punishment(_line[1], widget.reply, widget.chance)!;
    _run(const Duration(milliseconds: 600));
  }

  void _run(Duration first) {
    _t?.cancel();
    _t = Timer(first, () {
      setState(() => _at++);
      if (_at < _moves.length) _run(const Duration(milliseconds: 1050));
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look, white = widget.from.whiteToMove;
    final played = widget.from.san(widget.played);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48, titleSpacing: 0,
        title: Text('Why not $played?', style: t.titleMedium),
      ),
      body: SafeArea(
        child: BoardSplit(
          board: Board(
            pos: _line[_at], whiteBelow: white, last: _at == 0 ? null : _moves[_at - 1],
            trails: [if (_at < _moves.length) Trail(_moves[_at], _at.isEven ? Look.red : inkTrail, weight: .8)],
          ),
          panel: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Guide(mood: _at > 1 ? Mood.worried : Mood.thinking, beat: _at > 1, size: 60),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('They answer ${_p.san}.', style: t.titleLarge!.copyWith(color: l.bad)),
                const SizedBox(height: 6),
                Text(_p.why, style: t.bodyLarge),
                const SizedBox(height: 10),
                Text(_sans(), style: t.bodyMedium!.copyWith(color: l.soft)),
              ]),
            ),
          ]),
          foot: Row(children: [
            Expanded(
              child: Btn('Play it again', _at < _moves.length ? null : () {
                setState(() => _at = 0);
                _run(const Duration(milliseconds: 500));
              }, quiet: true),
            ),
            const SizedBox(width: 8),
            Expanded(child: Btn('Back', () => Navigator.pop(context))),
          ]),
        ),
      ),
    );
  }

  String _sans() => [for (final (i, m) in _moves.indexed) _line[i].san(m)].join('  ');
}
