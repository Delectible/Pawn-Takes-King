import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/climb.dart';
import '../../core/engine.dart';
import '../../core/judge.dart';
import '../../core/rules.dart';
import '../../core/store.dart';

/// Goes over the games you brought in, newest first, and makes puzzles of
/// the mistakes. A running game always goes first: see [hold].
class LookThrough extends ChangeNotifier {
  LookThrough(this._engine, this.store);
  final Engine Function() _engine;
  final Store store;
  static LookThrough? it;

  int _held = 0;
  bool running = false, stuck = false, paused = false;
  bool _gone = false;
  Completer<void>? _free;

  int get left => store.brought.where((g) => !g.looked).length;

  /// Someone needs the engine now.
  void hold() {
    if (_held++ == 0 && running) _engine().stop();
  }

  void release() {
    if (--_held == 0) _wake();
  }

  void pause(bool p) {
    paused = p;
    if (p && running) _engine().stop();
    if (!p) _wake();
    notifyListeners();
  }

  bool get _wait => _held > 0 || paused;
  void _wake() {
    if (_wait) return;
    _free?.complete();
    _free = null;
  }

  /// Looks at a position; a search cut short by a game is done again.
  Future<List<Line>> _ask(Pos p, {int? depth, int ms = 800, int lines = 1}) async {
    while (true) {
      while (_wait && !_gone) {
        await (_free ??= Completer()).future;
      }
      if (_gone) return const [];
      final w = Stopwatch()..start();
      final out = await _engine().analyse(p.fen, depth: depth, ms: ms, lines: lines);
      if (_wait) continue;
      // It rests as long as it worked. Flat out for minutes, a phone gets
      // hot and everything on it slows down.
      final rest = w.elapsedMilliseconds;
      if (rest > 3) await Future<void>.delayed(Duration(milliseconds: rest));
      return out;
    }
  }

  Future<void> run() async {
    if (running) return;
    running = true;
    stuck = false;
    notifyListeners();
    try {
      while (!_gone) {
        final g = store.brought.where((g) => !g.looked).firstOrNull;
        if (g == null) {
          // Looked at before 0.4.0: only the marks are missing.
          final old = store.brought.where((g) => g.marks == null).firstOrNull;
          if (old == null) {
            final p = _short;
            if (p == null) break;
            final on = await _further(p);
            if (_gone) return;
            store.goesOn(p, on);
            continue;
          }
          store.marked(old, _marks(old, old.notes, old.positions));
          await Future<void>.delayed(const Duration(milliseconds: 20));
          continue;
        }
        final (notes, puzzles) = await _look(g);
        if (_gone) return;
        final at = g.positions;
        store.lookedAt(g, notes, puzzles, _marks(g, notes, at));
        notifyListeners();
      }
    } catch (e) {
      debugPrint('look through: $e');
      stuck = true;
    }
    running = false;
    if (!_gone) notifyListeners();
  }

  static List<String> _marks(GameRecord g, List<MoveNote> notes, List<Pos> at) =>
      [for (final n in notes) if (n.verdict.isBad) marksOf(at[n.ply], n, g.moves[n.ply])];

  /// Something to do: games to look at, or to mark.
  bool get waiting => _short != null || store.brought.any((g) => !g.looked || g.marks == null);

  /// A puzzle coming up soon, not yet followed past its first move.
  MyPuzzle? get _short {
    final soon = store.now().add(const Duration(days: 2));
    return store.mine.where((p) => p.on == null && p.due.isBefore(soon)).firstOrNull;
  }

  /// How [p] goes on while only one move will do for you: two moves more at
  /// the most.
  Future<List<String>> _further(MyPuzzle p) async {
    final on = <String>[];
    if (p.accept.length != 1) return on;
    var x = Pos(p.fen).play(p.accept.first);
    while (on.length < 4 && !x.isOver) {
      final reply = (await _ask(x, depth: 14)).firstOrNull;
      if (_gone || reply == null) break;
      final y = x.play(reply.move);
      if (y.isOver || y.legal.length < 2) break;
      final own = await _ask(y, depth: 14, lines: 2);
      if (_gone || own.length < 2) break;
      final best = winChance(own[0].cp);
      if (best < 30 || best - winChance(own[1].cp) < 12) break;
      on.addAll([reply.move, own[0].move]);
      x = y.play(own[0].move);
    }
    return on;
  }

  /// The chances of whoever is to move.
  Future<(double, Line?)> _chance(Pos p) async {
    if (p.legal.isEmpty) return (p.isCheck ? 0.0 : 50.0, null);
    final l = (await _ask(p, depth: 12)).firstOrNull;
    return (l == null ? 50.0 : winChance(l.cp), l);
  }

  Future<(List<MoveNote>, List<MyPuzzle>)> _look(GameRecord g) async {
    final line = g.positions, notes = <MoveNote>[], puzzles = <MyPuzzle>[];
    for (var i = 0; i < g.moves.length; i++) {
      if (line[i].whiteToMove != g.white) continue;
      final (before, best) = await _chance(line[i]);
      final after = 100 - (await _chance(line[i + 1])).$1;
      if (_gone || best == null) return (notes, puzzles);
      if (before - after < 6 || best.move == g.moves[i]) continue;
      var note = MoveNote(ply: i, before: before, after: after, best: best.move, pv: best.pv);
      if (note.verdict.isBad) {
        // It seems a mistake: look properly before saying so.
        final slow = await _ask(line[i], ms: 700, lines: 4), next = line[i + 1];
        final reply = next.legal.isEmpty ? const <Line>[] : await _ask(next, ms: 500);
        if (_gone || slow.isEmpty) return (notes, puzzles);
        final now = next.isMate ? 100.0 : reply.isEmpty ? 50.0 : 100 - winChance(reply.first.cp);
        final top = max(winChance(slow.first.cp), now);
        note = MoveNote(ply: i, before: top, after: now, best: slow.first.move, pv: slow.first.pv, reply: reply.firstOrNull?.pv ?? const []);
        if (note.drop < 6 || note.best == g.moves[i]) continue;
        final good = [for (final l in slow) if (top - winChance(l.cp) <= 4) l.move];
        if (puzzleFrom(note, line[i], g.moves[i], good, store.now()) case final p?) puzzles.add(p);
      }
      notes.add(note);
    }
    return (notes, puzzles);
  }

  @override
  void dispose() {
    _gone = true;
    _free?.complete();
    _free = null;
    super.dispose();
  }
}
