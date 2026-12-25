import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/puzzles.dart';
import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../ui/board.dart';
import '../../main.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../play/play_page.dart';
import '../play/why_page.dart';

/// One thing to solve or play through: a puzzle from your game, one from the
/// pack, or an opening line.
class Exercise {
  Exercise.mine(MyPuzzle p, {this.step})
    : mine = p, pack = null, drillKey = null,
      fen = p.fen, moves = [p.accept.first, ...?p.on], accept = p.accept, youStart = true,
      title = 'From your game',
      after = 'In the game you played ${Pos(p.fen).san(p.played)}.';
  Exercise.pack(PackPuzzle p, {this.step})
    : pack = p, mine = null, drillKey = null,
      fen = p.fen, moves = p.moves, accept = const [], youStart = false,
      title = '${p.phase.label} puzzle',
      after = '${themeWords(p.theme)}.';
  Exercise.drill(Opening o, Drill d)
    : step = null, drillKey = '${o.id}/${d.name}', mine = null, pack = null,
      fen = Pos.start().fen, moves = d.moves, accept = const [], youStart = o.white,
      title = '${o.name}: ${d.name}',
      after = d.idea;

  /// Rank of the pawn this one moves: your puzzles, or the opening's lines.
  int rank(Store s) => drillKey == null ? marchOf(s.solved).rank : s.rankOfOpening(openingById(drillKey!.split('/').first)!);

  /// The step of the plan it counts for.
  final String? step;
  final MyPuzzle? mine;
  final PackPuzzle? pack;
  final String? drillKey;
  final String fen, title, after;
  final List<String> moves, accept;
  final bool youStart;

  Area get area => mine != null ? Area.mistakes : drillKey != null ? Area.openings : Area.puzzles;
  bool get white => Pos(fen).whiteToMove == youStart;
  void record(Store s, {required bool right}) {
    if (mine case final p?) s.answered(p, right);
    if (pack case final p?) s.answeredPack(p.id, p.rating, right, p.phase);
    if (drillKey case final k?) s.drilled(k, right);
    if (step case final x? when right) s.stepDone(x);
  }
}

class ExercisePage extends StatefulWidget {
  const ExercisePage(this.items, {super.key, this.today = false});
  ExercisePage.mine(List<MyPuzzle> p, {super.key}) : today = false, items = [for (final x in p) Exercise.mine(x)];
  ExercisePage.pack(List<PackPuzzle> p, {super.key}) : today = false, items = [for (final x in p) Exercise.pack(x)];
  final List<Exercise> items;

  /// Today's training: a mix.
  final bool today;
  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage> {
  int _i = 0, _ply = 0, _right = 0;
  late Pos _pos;
  String? _last, _wrong, _say;
  bool _missed = false, _done = false, _finished = false;
  int _hint = 0;
  Timer? _t;

  Exercise get _x => widget.items[_i];
  bool get _yours => !_done && _ply < _x.moves.length && _ply.isEven == _x.youStart;

  @override
  void initState() {
    super.initState();
    if (widget.items.isEmpty) {
      _pos = Pos.start();
      _finished = true;
    } else {
      _set();
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _set() {
    _pos = Pos(_x.fen);
    _ply = _hint = 0;
    _last = _wrong = _say = null;
    _missed = _done = false;
    if (!_x.youStart) _reply(const Duration(milliseconds: 700));
  }

  void _reply(Duration after) {
    _t?.cancel();
    _t = Timer(after, () => setState(() => _go(_x.moves[_ply])));
  }

  void _go(String m) {
    _pos = _pos.play(m);
    _last = m;
    _ply++;
    _hint = 0;
    if (_ply >= _x.moves.length) _finish();
  }

  void _finish() {
    _done = true;
    if (!_missed) _right++;
    _x.record(Store.it, right: !_missed);
  }

  void _move(String m) {
    if (!_yours) return;
    final want = _x.moves[_ply], next = _pos.play(m);
    final ok = m == want || (_ply == 0 && _x.accept.contains(m)) || (_x.drillKey == null && next.isMate);
    setState(() {
      _wrong = null;
      if (!ok) {
        _missed = true;
        _wrong = m;
        _say = _x.drillKey != null
            ? 'Playable or not, this line goes ${_pos.san(want)}.'
            : _ply == 0 && m == _x.mine?.played
            ? '${_pos.san(m)} is what you played in the game. Look for something better.'
            : '${_pos.san(m)} isn’t it. Try again.';
        if (_x.drillKey != null) _hint = 2;
        return;
      }
      _say = null;
      final mates = next.isMate;
      _go(m);
      if (_done) return;
      if (mates) {
        _finish();
      } else {
        _reply(const Duration(milliseconds: 450));
      }
    });
  }

  void _next() => setState(() {
    if (_i + 1 >= widget.items.length) {
      _finished = true;
    } else {
      _i++;
      _set();
    }
  });

  void _showHint() => setState(() {
    _missed = true;
    _hint++;
  });

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look;
    if (_finished) return _summary(context);
    final want = _yours ? _x.moves[_ply] : null;
    final prompt = _x.drillKey != null ? 'Play the next move of the line' : _ply > (_x.youStart ? 0 : 1) ? 'Right. And now?' : '${_x.white ? 'White' : 'Black'} to move. Find the best move';
    return Scaffold(
      appBar: areaBar(context, _x.area, _x.title, actions: [
        Padding(padding: const EdgeInsets.only(right: 16), child: Text('${_i + 1} of ${widget.items.length}', style: t.titleMedium!.copyWith(color: const Color(0xFFFFF7E9)))),
      ]),
      body: SafeArea(
        child: BoardSplit(
          board: Board(
            pos: _pos, whiteBelow: _x.white, last: _last, onMove: _yours ? _move : null,
            marks: {
              if (_wrong != null) _wrong!.substring(2, 4): l.bad.withValues(alpha: .45),
              if (_hint == 1 && want != null) want.substring(0, 2): Look.paths[0].withValues(alpha: .5),
            },
            trails: [if (_hint >= 2 && want != null) Trail(want, Look.paths[0])],
          ),
          panel: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Guide(mood: _done ? _missed ? Mood.calm : Mood.proud : _wrong != null ? Mood.worried : Mood.thinking, beat: '$_i $_done $_wrong', size: 58),
              const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_done) ...[
              Text(_missed ? 'Got there' : _x.drillKey != null ? 'Line learnt' : 'Solved', style: t.titleLarge!.copyWith(color: _missed ? l.words[1] : l.good)),
              const SizedBox(height: 6),
              Text(_x.after, style: t.bodyLarge),
              if (_x.mine case final p? when p.pv.length > 1 && (p.on ?? const []).isEmpty) ...[
                const SizedBox(height: 6),
                Text('It could go on: ${_sans(p).join(' ')}', style: t.bodyMedium),
              ],
              if (_x.pack case final p?) ...[
                const SizedBox(height: 6),
                Text('Puzzle rated ${p.rating}. You’re at ${Store.it.rating}.', style: t.bodySmall),
              ],
              const SizedBox(height: 6),
              Text(_missed ? 'This one comes back tomorrow.' : _x.pack == null ? 'It comes back later, to make sure it sticks.' : '', style: t.bodySmall),
            ] else ...[
              Text(prompt, style: t.titleLarge),
              if (_say != null) ...[const SizedBox(height: 8), Text(_say!, style: t.bodyLarge!.copyWith(color: _x.drillKey == null ? l.bad : l.ink))],
            ],
              ])),
            ]),
            if (_x.mine case final p? when _done && WhyPage.can(Pos(p.fen), p.played, p.reply, p.after)) ...[
              const SizedBox(height: 10),
              Btn('Why ${Pos(p.fen).san(p.played)} was bad', () => Navigator.push(context, page<void>(WhyPage(from: Pos(p.fen), played: p.played, reply: p.reply, chance: p.after))), quiet: true),
            ],
            if (_done && !_from.isOver) ...[
              const SizedBox(height: 10),
              Btn('Play on from here', () => playOn(context, _from.fen, white: _x.white), quiet: true),
            ],
            const SizedBox(height: 16),
            March(_x.rank(Store.it), height: 88),
          ]),
          foot: _done
              ? Btn(_i + 1 < widget.items.length ? 'Next' : 'Finish', _next, wide: true, color: Look.red)
              : Btn(_hint == 0 ? 'Give me a hint' : 'Show the move', _yours && _hint < 2 ? _showHint : null, quiet: true, wide: true),
        ),
      ),
    );
  }

  /// Where playing on starts: a puzzle before its answer, a line at its end.
  Pos get _from => _x.mine == null ? _pos : Pos(_x.fen);

  List<String> _sans(MyPuzzle p) {
    var x = Pos(p.fen);
    final out = <String>[];
    for (final m in p.pv.take(6)) {
      if (!x.isLegal(m)) break;
      out.add(x.san(m));
      x = x.play(m);
    }
    return out;
  }

  Widget _summary(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: Colors.transparent),
    body: PageColumn(width: 480, children: [
      Align(alignment: Alignment.centerLeft, child: Guide(mood: _right > 0 ? Mood.proud : Mood.calm, beat: _finished, size: 120)),
      const SizedBox(height: 8),
      Text(widget.items.isEmpty ? 'Nothing here yet' : '$_right of ${widget.items.length} right first time', style: context.type.headlineLarge),
      const SizedBox(height: 8),
      Text(
        widget.items.isEmpty ? 'You’ve seen every puzzle of this kind. Try another.' : _right == widget.items.length ? 'Not one missed.' : 'The ones you missed come up again when it’s time.',
        style: context.type.bodyLarge,
      ),
      const SizedBox(height: 20),
      Btn(widget.items.any((x) => x.step != null) ? 'Back to your climb' : 'Back to training', () => Navigator.pop(context), wide: true),
    ]),
  );
}
