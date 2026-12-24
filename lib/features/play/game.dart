import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/book.dart';
import '../../core/endings.dart';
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
    required this.engine, required this.store, required this.white, required this.level, this.book, this.practise, this.from, this.ending,
    Random? random, this.botPause = const Duration(milliseconds: 450),
  }) : _r = random ?? Random() {
    line = [from == null ? Pos.start() : Pos(from!)];
  }

  final Engine engine;
  final Store store;
  final bool white;
  final int level;
  final Book? book;

  /// Played on from this position, not from the usual start.
  final String? from;

  /// Playing out an ending: no paths, best defence.
  final Ending? ending;
  Help get help => ending == null ? store.help : Help.off;

  /// The paths were shown or a move taken back: it doesn't count then.
  bool helped = false, passed = false;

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

  /// Mistakes taken back: they still become puzzles.
  final List<MyPuzzle> takenBack = [];

  /// "One of these is a trap": the one shown last, and how it went so far.
  GamePath? lastTrap;
  int trapsShown = 0, trapsSpotted = 0;

  /// What they want, once asked: null while not asked or still looking.
  GamePath? threat;
  bool threatAsked = false, threatKnown = false;

  /// "Guess first": your move while it's compared with the paths, and
  /// whether they're on show by now.
  String? guess;
  bool revealed = false;

  /// Guesses so far, and those that were as good as a path. [found] is what
  /// to say about the last one.
  int guesses = 0, guessedRight = 0;
  String? found;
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
    takenBack.addAll([for (final p in (j['t'] as List<dynamic>?) ?? const <dynamic>[]) MyPuzzle.of(p as Json)]);
    if (j['x'] case [final int a, final int b]) {
      trapsShown = a;
      trapsSpotted = b;
    }
    helped = j['h'] == true;
    if (j['y'] case [final int a, final int b]) {
      guesses = a;
      guessedRight = b;
    }
    _asGood.addAll({for (final e in (j['g'] as Json).entries) int.parse(e.key): (e.value as List<dynamic>).cast<String>()});
    _next();
  }

  void _push(String m) {
    moves.add(m);
    line.add(pos.play(m));
    if (from == null) opening = book?.nameOf(pos) ?? opening;
  }

  /// [judging]: your move is on the board but has no verdict yet. Even a won
  /// game is kept to carry on until then: carrying on records it.
  void _save({bool judging = false}) => store.saveCurrent(over && !judging
      ? null
      : {
          'm': moves.join(' '), 'w': white, 'l': level, 'o': practise?.id, 'n': [for (final n in notes) n.json],
          'g': {for (final e in _asGood.entries) '${e.key}': e.value},
          if (takenBack.isNotEmpty) 't': [for (final p in takenBack) p.json],
          if (from != null) 'f': from,
          if (ending != null) 'e': ending!.id,
          if (helped) 'h': true,
          if (guesses > 0) 'y': [guesses, guessedRight],
          if (trapsShown > 0) 'x': [trapsShown, trapsSpotted],
        });

  void _tell() {
    if (!_gone) notifyListeners();
  }

  void _next() {
    _turn++;
    paths = [];
    _lines = [];
    _clearThreat();
    guess = null;
    revealed = false;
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
      final good = pickPaths(pos, found);
      final trap = help == Help.trap && good.length > 1 ? await _findTrap(found) : null;
      if (turn != _turn || _gone) return;
      paths = trap == null ? good : ([...good.take(2), trap]..shuffle(_r));
    } catch (e) {
      debugPrint('engine: $e');
      if (turn == _turn) engineLost = true;
    }
    thinking = false;
    _tell();
  }

  /// Looks at every move for one that tempts, then makes sure it's bad.
  Future<GamePath?> _findTrap(List<Line> found) async {
    final at = pos, turn = _turn;
    final all = trapsIn(at, await engine.analyse(at.fen, ms: 500, lines: 40))..shuffle(_r);
    for (final t in all.take(2)) {
      if (turn != _turn || _gone) return null;
      final reply = await engine.analyse(at.play(t.line.move).fen, ms: 350);
      if (reply.isEmpty) continue;
      if (winChance(found.first.cp) - winChance(-reply.first.cp) >= 12) return t;
    }
    return null;
  }

  void _clearThreat() {
    threat = null;
    threatAsked = threatKnown = false;
  }

  /// "What do they want?": their best move if you passed.
  Future<void> askThreat() async {
    if (!yourTurn || threatAsked) return;
    threatAsked = true;
    final turn = _turn;
    _tell();
    try {
      if (!pos.isCheck) {
        final theirs = pos.otherSide;
        if (_lines.isEmpty) await _analysis;
        if (turn != _turn || _gone) return;
        final now = _lines.isEmpty ? 50.0 : 100 - winChance(_lines.first.cp);
        final found = theirs.legal.isEmpty ? const <Line>[] : await engine.analyse(theirs.fen, ms: 500);
        if (turn != _turn || _gone) return;
        threat = threatIn(theirs, found, now);
      }
      threatKnown = true;
    } catch (e) {
      debugPrint('engine: $e');
      if (turn == _turn) threatAsked = false;
    }
    _tell();
  }

  /// Your move while guessing first. As good as a path: it's played, and you
  /// hear so. If not, the paths appear and you choose: keep it or take one.
  Future<void> tryMove(String uci) async {
    if (!yourTurn || !pos.isLegal(uci) || guess != null && !revealed) return;
    if (help != Help.guess || revealed || engineLost) return play(uci);
    final turn = _turn;
    guess = uci;
    _tell();
    try {
      if (paths.isEmpty) await _analysis;
      if (turn != _turn || _gone) return;
      if (paths.isEmpty) return await play(uci);
      final i = paths.indexWhere((p) => p.line.move == uci), top = winChance(_lines.first.cp);
      var ok = i >= 0 || pos.play(uci).isMate;
      if (!ok) {
        final hit = _lines.where((l) => l.move == uci).firstOrNull, next = pos.play(uci);
        final double now;
        if (hit != null) {
          now = winChance(hit.cp);
        } else {
          final reply = next.isOver ? const <Line>[] : await engine.analyse(next.fen, ms: 350);
          if (turn != _turn || _gone) return;
          now = reply.isEmpty ? 50 : winChance(-reply.first.cp);
        }
        ok = top - now < 6;
      }
      guesses++;
      if (ok) {
        guessedRight++;
        await play(uci, said: i >= 0 ? 'You found path ${'ABC'[i]}. ' : 'As good as the paths. ');
        return;
      }
    } catch (e) {
      debugPrint('engine: $e');
      if (turn == _turn && !_gone) return play(uci);
    }
    if (turn != _turn || _gone) return;
    revealed = true;
    _save();
    _tell();
  }

  /// Shows the paths without a guess: this turn doesn't count.
  void reveal() {
    revealed = true;
    _tell();
  }

  Future<void> play(String uci, {String? said}) async {
    if (!yourTurn || !pos.isLegal(uci)) return;
    final before = pos, ply = moves.length, turn = ++_turn;
    var lines = _lines;
    final shown = help != Help.off ? paths : const <GamePath>[];
    final searching = thinking || (threatAsked && !threatKnown);
    lastNote = null;
    found = said;
    guess = null;
    lastTrap = shown.where((p) => p.trap).firstOrNull;
    if (lastTrap case final t?) {
      trapsShown++;
      if (t.line.move != uci) trapsSpotted++;
    }
    _clearThreat();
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
        var answer = const <String>[];
        if (hit != null) {
          cp = hit.cp;
          answer = hit.pv.skip(1).toList();
        } else if (pos.isMate) {
          cp = 10000;
        } else if (over) {
          cp = 0;
        } else {
          final reply = await engine.analyse(pos.fen, ms: 400);
          cp = reply.isEmpty ? lines.first.cp : -reply.first.cp;
          if (reply.isNotEmpty) answer = reply.first.pv;
        }
        if (turn != _turn || _gone) return;
        final i = shown.indexWhere((p) => p.line.move == uci);
        // A different search can score a move a touch above the "best".
        final best = max(winChance(lines.first.cp), winChance(cp));
        lastNote = MoveNote(
          ply: ply, before: best, after: winChance(cp), best: lines.first.move, pv: lines.first.pv,
          path: i < 0 ? null : 'ABC'[i], reply: answer,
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
    // Held long enough: nobody has to shuffle for fifty moves.
    if (!over && ending != null && !ending!.win && notes.length >= holdFor && (lastNote?.after ?? 0) >= 35) {
      _end('drawn', 'You held it for $holdFor moves');
    }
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

  static const holdFor = 20;

  Future<String?> _choose() async {
    if (ending != null) return (await engine.analyse(pos.fen, ms: 500)).firstOrNull?.move;
    final steer = [
      for (final d in practise?.drills ?? const <Drill>[])
        if (d.moves.length > moves.length && listEquals(d.moves.take(moves.length).toList(), moves)) d.moves[moves.length],
    ];
    if (steer.isNotEmpty) return steer[_r.nextInt(steer.length)];
    if (moves.length < 10 && from == null) {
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

  /// The help on your turn was changed: look at the position again.
  void lookAgain() {
    if (!yourTurn || moves.length != line.length - 1) return;
    engine.stop();
    _next();
  }

  /// Back to before your last move.
  void takeBack() {
    if (!canTakeBack) return;
    engine.stop();
    result = how = null;
    for (final p in [for (final n in notes) if (n.ply >= moves.length - (pos.whiteToMove == white ? 2 : 1)) ?_puzzle(n)]) {
      if (!takenBack.any((x) => x.fen == p.fen && x.played == p.played)) takenBack.add(p);
    }
    helped = true;
    lastTrap = null;
    found = null;
    do {
      moves.removeLast();
      line.removeLast();
    } while (pos.whiteToMove != white);
    notes.removeWhere((n) => n.ply >= moves.length);
    _asGood.removeWhere((k, _) => k >= moves.length);
    if (from == null) opening = line.map((p) => book?.nameOf(p)).nonNulls.lastOrNull;
    lastNote = null;
    _next();
  }

  bool get canTakeBack => !_recorded && line.take(line.length - 1).any((p) => p.whiteToMove == white);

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
    if (_recorded || (moves.length < 2 && ending == null)) return;
    _recorded = true;
    if (ending case final e?) {
      passed = result == (e.win ? 'won' : 'drawn');
      if (passed && !helped) store.endingDone(e.id);
      return;
    }
    // Long enough to mean something, and played as it stood.
    if (from == null && notes.length >= 12 && takenBack.isEmpty && !helped && !notes.any((n) => n.verdict == Verdict.blunder)) store.stepDone('clean');
    final id = '${store.now().millisecondsSinceEpoch}';
    final found = puzzlesFrom(id);
    newPuzzles = found.length;
    store.addGame(
      GameRecord(id: id, at: store.now(), white: white, level: level, moves: [...moves], result: result!, opening: opening, notes: [...notes], start: from),
      found,
    );
  }

  /// Your real mistakes, where something clearly better was there: those of
  /// the game, then those you took back.
  List<MyPuzzle> puzzlesFrom(String gameId) {
    final out = [for (final n in notes) ?_puzzle(n)];
    for (final p in takenBack) {
      if (!out.any((x) => x.fen == p.fen && x.played == p.played)) out.add(p);
    }
    return [
      for (final (i, p) in out.indexed)
        MyPuzzle(
          id: '$gameId-$i', fen: p.fen, accept: p.accept, pv: p.pv, played: p.played, phase: p.phase,
          opening: trainedFor(opening, white)?.id, due: store.now(), reply: p.reply, after: p.after,
        ),
    ];
  }

  MyPuzzle? _puzzle(MoveNote n) => puzzleFrom(n, line[n.ply], moves[n.ply], _asGood[n.ply] ?? [n.best], store.now());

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
