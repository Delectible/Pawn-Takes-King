import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/book.dart';
import '../../core/engine.dart';
import '../../core/judge.dart';
import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';

/// How the computer plays. The weaker ones look at several moves and pick
/// loosely ([looseness], in centipawns); the rest use Stockfish's own limit.
class Level {
  const Level(this.name, this.about, {this.looseness, this.depth = 0, this.elo = 0});
  final String name, about;
  final double? looseness;
  final int depth, elo;
}

const levels = [
  Level('Beginner', 'Leaves pieces hanging', looseness: 260, depth: 4),
  Level('Casual', 'Misses tactics now and then', looseness: 110, depth: 6),
  Level('Improver', 'Few big mistakes', looseness: 45, depth: 8),
  Level('Club', 'Engine limited to about 1500', elo: 1500),
  Level('Strong club', 'Engine limited to about 1800', elo: 1800),
  Level('Expert', 'Engine limited to about 2100', elo: 2100),
  Level('Master', 'Engine limited to about 2500', elo: 2500),
];

/// One game against the computer, with the paths and a verdict on each of
/// your moves.
class Game extends ChangeNotifier {
  Game({
    required this.engine, required this.store, required this.white, required this.level, this.book, this.practise,
    Random? random, this.botPause = const Duration(milliseconds: 450),
  }) : _r = random ?? Random() {
    line = [Pos.start()];
  }

  final Engine engine;
  final Store store;
  final bool white;
  final int level;
  final Book? book;

  /// The computer steers for this opening while it can.
  final Opening? practise;
  final Random _r;
  final Duration botPause;

  late List<Pos> line;
  final List<String> moves = [];
  final List<MoveNote> notes = [];

  /// Move to accept as right in a puzzle, per ply (within a hair of the best).
  final Map<int, List<String>> _asGood = {};

  List<GamePath> paths = [];
  List<Line> _lines = [];
  bool thinking = false, engineLost = false;
  String? result, how, opening;
  MoveNote? lastNote;
  int _turn = 0;
  bool _gone = false;
  Future<void>? _analysis;

  Pos get pos => line.last;
  bool get over => result != null;
  bool get yourTurn => !over && pos.whiteToMove == white;

  void start() => _next();

  void resume(Json j) {
    for (final m in (j['m'] as String).split(' ').where((m) => m.isNotEmpty)) {
      if (!pos.isLegal(m)) break;
      _push(m);
    }
    notes.addAll([for (final n in j['n'] as List<dynamic>) MoveNote.of(n as Json)].where((n) => n.ply < moves.length));
    _asGood.addAll({for (final e in (j['g'] as Json).entries) int.parse(e.key): (e.value as List<dynamic>).cast<String>()});
    _next();
  }

  void _push(String m) {
    moves.add(m);
    line.add(pos.play(m));
    opening = book?.nameOf(pos) ?? opening;
  }

  /// [judging]: your move is on the board but has no verdict yet. Even a won
  /// game is kept to carry on until then: carrying on records it.
  void _save({bool judging = false}) => store.saveCurrent(over && !judging
      ? null
      : {
          'm': moves.join(' '), 'w': white, 'l': level, 'o': practise?.id, 'n': [for (final n in notes) n.json],
          'g': {for (final e in _asGood.entries) '${e.key}': e.value},
        });

  void _tell() {
    if (!_gone) notifyListeners();
  }

  void _next() {
    _turn++;
    paths = [];
    _lines = [];
    _checkOver();
    _save();
    if (!over) _analysis = yourTurn ? _findPaths(_turn) : _botMove(_turn);
    _tell();
  }

  Future<void> _findPaths(int turn) async {
    thinking = true;
    try {
      final found = await engine.analyse(pos.fen, ms: 900, lines: 6);
      if (turn != _turn || _gone) return;
      engineLost = false;
      _lines = found;
      paths = pickPaths(pos, found);
    } catch (e) {
      debugPrint('engine: $e');
      if (turn == _turn) engineLost = true;
    }
    thinking = false;
    _tell();
  }

  Future<void> play(String uci) async {
    if (!yourTurn || !pos.isLegal(uci)) return;
    final before = pos, ply = moves.length, turn = ++_turn;
    var lines = _lines;
    final shown = store.showPaths ? paths : const <GamePath>[];
    final searching = _lines.isEmpty && thinking;
    lastNote = null;
    paths = [];
    _push(uci);
    _checkOver(record: false);
    _save(judging: true);
    thinking = true;
    _tell();
    if (searching) engine.stop();
    try {
      if (lines.isEmpty) lines = await engine.analyse(before.fen, ms: 500, lines: 4);
      if (lines.isNotEmpty && turn == _turn && !_gone) {
        final hit = lines.where((l) => l.move == uci).firstOrNull;
        final int cp;
        if (hit != null) {
          cp = hit.cp;
        } else if (pos.isMate) {
          cp = 10000;
        } else if (over) {
          cp = 0;
        } else {
          final reply = await engine.analyse(pos.fen, ms: 400);
          cp = reply.isEmpty ? lines.first.cp : -reply.first.cp;
        }
        if (turn != _turn || _gone) return;
        final i = shown.indexWhere((p) => p.line.move == uci);
        // A different search can score a move a touch above the "best".
        final best = max(winChance(lines.first.cp), winChance(cp));
        lastNote = MoveNote(
          ply: ply, before: best, after: winChance(cp), best: lines.first.move, pv: lines.first.pv,
          path: i < 0 ? null : 'ABC'[i],
        );
        notes.add(lastNote!);
        _asGood[ply] = [for (final l in lines) if (best - winChance(l.cp) <= 4) l.move];
      }
    } catch (e) {
      debugPrint('engine: $e');
      if (turn == _turn) engineLost = true;
    }
    if (turn != _turn || _gone) return;
    thinking = false;
    if (over) {
      _record();
      _save();
      _tell();
    } else {
      _next();
    }
  }

  Future<void> _botMove(int turn) async {
    thinking = true;
    final pause = Future<void>.delayed(botPause);
    String? m;
    try {
      m = await _choose();
    } catch (e) {
      debugPrint('engine: $e');
      if (turn == _turn) engineLost = true;
    }
    await pause;
    if (turn != _turn || _gone) return;
    thinking = false;
    if (m == null || !pos.isLegal(m)) {
      engineLost = true;
      _tell();
      return;
    }
    engineLost = false;
    _push(m);
    _next();
  }

  Future<String?> _choose() async {
    final steer = [
      for (final d in practise?.drills ?? const <Drill>[])
        if (d.moves.length > moves.length && listEquals(d.moves.take(moves.length).toList(), moves)) d.moves[moves.length],
    ];
    if (steer.isNotEmpty) return steer[_r.nextInt(steer.length)];
    if (moves.length < 10) {
      final b = book?.reply(moves, _r);
      if (b != null && pos.isLegal(b)) return b;
    }
    final l = levels[level];
    if (l.looseness == null) return engine.moveAs(pos.fen, elo: l.elo);
    final found = await engine.analyse(pos.fen, depth: l.depth, lines: 12);
    return pickLoosely(found, l.looseness!, _r);
  }

  void retry() {
    if (!engineLost || over) return;
    engineLost = false;
    _next();
  }

  /// Back to before your last move.
  void takeBack() {
    if (!canTakeBack) return;
    engine.stop();
    result = how = null;
    do {
      moves.removeLast();
      line.removeLast();
    } while (pos.whiteToMove != white);
    notes.removeWhere((n) => n.ply >= moves.length);
    _asGood.removeWhere((k, _) => k >= moves.length);
    opening = line.map((p) => book?.nameOf(p)).nonNulls.lastOrNull;
    lastNote = null;
    _next();
  }

  bool get canTakeBack => !_recorded && moves.length > (white ? 0 : 1);

  void resign() {
    if (over) return;
    engine.stop();
    _turn++;
    thinking = false;
    _end('lost', 'You resigned');
    _record();
    _save();
    _tell();
  }

  void _end(String r, String h) {
    result = r;
    how = h;
  }

  void _checkOver({bool record = true}) {
    if (over) return;
    final p = pos;
    if (p.isMate) {
      _end(p.whiteToMove == white ? 'lost' : 'won', 'Checkmate');
    } else if (p.isStalemate) {
      _end('drawn', 'Stalemate');
    } else if (p.isDeadDraw) {
      _end('drawn', 'No way left to win');
    } else if (line.where((x) => x.key == p.key).length >= 3) {
      _end('drawn', 'Same position three times');
    }
    if (over && record) _record();
  }

  bool _recorded = false;
  int newPuzzles = 0;

  void _record() {
    if (_recorded || moves.length < 2) return;
    _recorded = true;
    final id = '${store.now().millisecondsSinceEpoch}';
    final found = puzzlesFrom(id);
    newPuzzles = found.length;
    store.addGame(
      GameRecord(id: id, at: store.now(), white: white, level: level, moves: [...moves], result: result!, opening: opening, notes: [...notes]),
      found,
    );
  }

  /// Your real mistakes, where something clearly better was there.
  List<MyPuzzle> puzzlesFrom(String gameId) {
    final out = <MyPuzzle>[];
    for (final n in notes) {
      final good = _asGood[n.ply] ?? [n.best];
      // Lost anyway, or nearly any move would do: nothing to learn from.
      if (n.drop < 12 || n.before < 20 || good.length > 3 || good.contains(moves[n.ply])) continue;
      final p = line[n.ply];
      out.add(MyPuzzle(
        id: '$gameId-${n.ply}', fen: p.fen, accept: good, pv: n.pv, played: moves[n.ply],
        phase: p.phaseAt(n.ply), opening: trainedFor(opening, white)?.id, due: store.now(),
      ));
    }
    return out;
  }

  @override
  void dispose() {
    _gone = true;
    engine.stop();
    super.dispose();
  }

  @visibleForTesting
  Future<void>? get busy => _analysis;
}

/// Better moves more often, worse ones the looser the player.
String? pickLoosely(List<Line> found, double looseness, Random r) {
  if (found.isEmpty) return null;
  final top = found.first.cp;
  final w = [for (final l in found) exp(-(top - l.cp).clamp(0, 5000) / looseness)];
  var roll = r.nextDouble() * w.fold(0.0, (a, b) => a + b);
  for (final (i, l) in found.indexed) {
    if ((roll -= w[i]) <= 0) return l.move;
  }
  return found.first.move;
}
