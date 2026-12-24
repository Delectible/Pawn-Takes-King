import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/bring.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/net.dart' show NetFail;
import 'package:pawn_takes_king/core/pgn.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/features/games/look_through.dart';
import 'package:pawn_takes_king/features/play/game.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

String tags(String w, String b, String r, [String more = '']) => '[White "$w"]\n[Black "$b"]\n[Result "$r"]\n[UTCDate "2026.12.01"]\n[UTCTime "10:00:00"]\n$more\n';

/// What sites really export: clocks, side lines in side lines, marks,
/// another variant, one still going, one that can't be played.
final odd = '''
${tags('Me', 'Someone "X"'.replaceAll('"', r'\"'), '1-0', '[WhiteElo "1200"]\n[BlackElo "1240"]\n')}
1. e4 {[%clk 0:09:58] (not a line) 1-0} 1... e5 \$1 2. Nf3!? (2. f4 exf4 (2... d5 {a } 3. exd5) 3. Nf3) 2... Nc6 ; rest of the line 3. h4
3.Bc4 Bc5 4. 0-0 Nf6 5. d3 d6 6. a3 a6 1-0

${tags('other', 'ME', '0-1')}
1. d4 d5 2. c4 e6 3. Nc3 Nf6 4. Bg5 Be7 5. e3 O-O 6. Nf3 h6 0-1

${tags('Me', 'z', '1-0', '[Variant "Chess960"]\n')}1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O Nf6 5. d3 d6 6. a3 a6 1-0

${tags('Me', 'going', '*')}1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O Nf6 5. d3 d6 6. a3 a6 *

${tags('Me', 'broken', '1-0')}1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O Qxf2 5. d3 d6 6. a3 a6 1-0

${tags('Me', 'gone', '1-0')}1. e4 1-0

${tags('Me', 'cut off', '1-0')}1. e4 e5 2. Nf3 {never closed
''';

class CountingEngine extends FakeEngine {
  CountingEngine(super.known);
  int asked = 0, stops = 0;
  @override
  Future<List<Line>> analyse(String fen, {int ms = 800, int? depth, int lines = 1}) async {
    asked++;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    return super.analyse(fen, ms: ms, depth: depth, lines: lines);
  }

  @override
  void stop() => stops++;
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 24);
  Future<Store> fresh([Map<String, Object> had = const {}]) async {
    SharedPreferences.setMockInitialValues(had);
    return Store(await SharedPreferences.getInstance(), now: () => day);
  }

  test('odd files: comments, side lines and clocks go; what can’t be used is left out', () {
    final g = readPgn(odd).toList();
    expect(g.length, 7);
    expect(g.first.sans.join(' '), 'e4 e5 Nf3!? Nc6 Bc4 Bc5 0-0 Nf6 d3 d6 a3 a6');
    expect(g.first.black, 'Someone "X"');
    expect(playersIn(g).first, 'Me');
    final mine = [for (final x in g) ?bringIn(x, 'me', from: 'file')];
    expect([for (final m in mine) (m.white, m.result, m.moves.length)], [(true, 'won', 12), (false, 'won', 12)]);
    expect(mine.first.theirs, 1240);
    expect(mine.first.moves[6], 'e1g1');
    expect(mine.first.at.toUtc(), DateTime.utc(2026, 12, 1, 10));
    expect(readPgn('').isEmpty && readPgn('hello, no games').every((x) => x.moves == null), true);
    expect(readPgn('{').isEmpty && readPgn('(').isEmpty && readPgn('[Event').isEmpty, true);
  });

  test('moves are read the way people write them', () {
    final p = Pos('r3k2r/1P6/8/8/8/8/8/R3K2R w KQkq - 0 1');
    expect([for (final s in ['O-O', '0-0-0', 'O-O+', 'b8=Q', 'bxa8=N+', 'bxa8N', 'b8', 'Rb1', 'Ra1b1', 'nonsense']) p.uciOfSan(s)],
        ['e1g1', 'e1c1', 'e1g1', 'b7b8q', 'b7a8n', 'b7a8n', null, 'a1b1', 'a1b1', null]);
    // Two knights could go: it has to say which.
    final two = Pos('4k3/8/8/8/8/5N2/8/1N2K3 w - - 0 1');
    expect((two.uciOfSan('Nd2'), two.uciOfSan('Nbd2'), two.uciOfSan('Nfd2')), (null, 'b1d2', 'f3d2'));
    expect((two.number, two.ply), ('1.', 0));
  });

  test('brought in: kept once, in room of their own, and saved to a file', () async {
    final s = await fresh();
    final mine = [for (final x in readPgn(odd)) ?bringIn(x, 'Me', from: 'file')];
    expect((s.bring(mine), s.bring(mine)), (2, 0));
    s.lookedAt(s.brought.first, [], []);
    final t = Store(await SharedPreferences.getInstance(), now: () => day);
    expect([for (final g in t.brought) (g.from, g.looked)], unorderedEquals([('file', true), ('file', false)]));
    expect(t.games, isEmpty);
    final file = s.backup(), u = await fresh();
    expect(u.restore(file).games, 2);
    expect(u.brought.where((g) => g.looked).length, 1);
    expect(u.restore(file), (games: 0, puzzles: 0));
    // Three hundred newest, and games played here untouched.
    final many = [for (var i = 0; i < 350; i++) GameRecord(id: 'b$i', at: day.subtract(Duration(days: i)), white: true, level: 0, moves: ['e2e4'], result: 'won', opening: null, notes: [], from: 'file', looked: false)];
    expect(u.bring(many), lessThanOrEqualTo(300));
    expect((u.brought.length, u.brought.first.id), (300, 'b0'));
  });

  test('Chess.com: newest month first, one at a time, only rapid and blitz', () async {
    const root = 'https://api.chess.com/pub/player/me/games';
    final asked = <String>[];
    var open = 0;
    Json game(String kind, [String rules = 'chess']) => {'rules': rules, 'time_class': kind, 'pgn': '${tags('Me', 'x', '1-0')}1. e4 e5 1-0'};
    Future<String> get(String u) async {
      expect(++open, 1);
      asked.add(u);
      await Future<void>.delayed(Duration.zero);
      open--;
      if (u.endsWith('archives')) return jsonEncode({'archives': ['$root/2026/10', '$root/2026/11', '$root/2026/12']});
      return jsonEncode({'games': [game('blitz'), game('bullet'), game('rapid'), game('rapid', 'chess960')]});
    }

    expect((await fromChessCom(' Me ', get, want: 3)).length, 3);
    expect(asked, ['$root/archives', '$root/2026/12', '$root/2026/11']);
    await expectLater(fromChessCom('no/../where', get), throwsA(isA<NetFail>()));
  });

  group('the look through', () {
    // 1.e4 e5 2.Qh5 Nc6 3.Bc4 Nf6 4.Qh4: mate in one missed.
    const m = 'e2e4 e7e5 d1h5 b8c6 f1c4 g8f6 h5h4 f8e7';
    GameRecord g(int i) => GameRecord(id: 'b$i', at: day.subtract(Duration(days: i)), white: true, level: 0, moves: m.split(' '), result: 'lost', opening: 'Italian Game', notes: [], from: 'file', looked: false);
    late String before, after;
    setUp(() {
      final p = g(0).positions;
      (before, after) = (p[6].fen, p[7].fen);
    });
    CountingEngine engine() => CountingEngine({
      before: const [Line(cp: 9999, mate: 1, pv: ['h5f7'], depth: 12), Line(cp: 0, pv: ['h5f3'], depth: 12)],
      after: const [Line(cp: 0, pv: ['f8e7', 'h4g3'], depth: 12)],
    });

    test('finds the mistake, makes a puzzle, and goes on where it stopped', () async {
      final s = await fresh(), e = engine();
      s.bring([g(0), g(1)]);
      final k = LookThrough(() => e, s);
      await k.run();
      expect((k.left, k.running, s.mine.length), (0, false, 2));
      final n = s.brought.first.notes.single;
      expect((n.ply, n.best, n.reply.first, n.verdict.isBad), (6, 'h5f7', 'f8e7', true));
      expect((s.mine.first.fen, s.mine.first.accept.single, s.mine.first.opening), (before, 'h5f7', 'italian'));
      final again = LookThrough(() => e, Store(await SharedPreferences.getInstance(), now: () => day)), was = e.asked;
      await again.run();
      expect(e.asked, was, reason: 'nothing is looked at twice');
    });

    test('a game being played goes first', () async {
      final s = await fresh(), e = engine();
      s.bring([g(0)]);
      final k = LookThrough(() => e, s)..hold();
      final done = k.run();
      await settle();
      expect((e.asked, k.left), (0, 1));
      k.release();
      await Future<void>.delayed(Duration.zero);
      k.hold();
      expect(e.stops, 1);
      await settle();
      final n = e.asked;
      await settle();
      expect(e.asked, n);
      k.pause(true);
      k.release();
      await settle();
      expect((e.asked, k.left), (n, 1), reason: 'still paused');
      k.pause(false);
      await done;
      expect((k.left, s.mine.length), (0, 1));
    });

    test('a lost engine loses no game', () async {
      final s = await fresh(), e = engine()..broken = true;
      s.bring([g(0)]);
      final k = LookThrough(() => e, s);
      await k.run();
      expect((k.stuck, k.left, s.mine.length), (true, 1, 0));
      e.broken = false;
      await k.run();
      expect((k.stuck, k.left, s.mine.length), (false, 0, 1));
    });
  });

  test('ten puzzles a day from old games, never pushing out the others', () async {
    final s = await fresh();
    MyPuzzle p(int i) => MyPuzzle(id: '', fen: Pos.start().fen, accept: ['e2e4'], pv: ['e2e4'], played: 'a2a3', phase: Phase.opening, due: day);
    GameRecord g(int i) => GameRecord(id: 'b$i', at: day, white: true, level: 0, moves: [], result: 'won', opening: null, notes: [], from: 'file', looked: false);
    s.addGame(g(0), [for (var i = 0; i < 5; i++) MyPuzzle(id: 'x-$i', fen: Pos.start().fen, accept: ['e2e4'], pv: ['e2e4'], played: 'a2a3', phase: Phase.opening, due: day)]);
    for (var i = 0; i < 40; i++) {
      s.lookedAt(g(i), [], [for (var k = 0; k < 9; k++) p(k)]);
    }
    expect(s.mine.length, 305);
    expect(s.due.length, 15);
  });

  group('guess first', () {
    final start = Pos.start().fen;
    Future<Game> game(Store s, FakeEngine e, {String? from}) async {
      final g = Game(engine: e, store: s, white: true, level: 3, botPause: Duration.zero, from: from)..start();
      await settle();
      return g;
    }

    test('new players start with it; everyone else keeps what they had', () async {
      final s = await fresh();
      expect(s.help, Help.guess);
      s.saveCurrent({'m': 'e2e4'});
      expect(Store(await SharedPreferences.getInstance()).help, Help.guess);
      final old = await fresh({'current': jsonEncode({'m': 'e2e4', 'w': true, 'l': 1, 'n': <Json>[], 'g': <String, dynamic>{}})});
      expect(old.help, Help.paths, reason: 'played before 0.3.0, nothing chosen');
    });

    test('a path is found, a poor move waits for a second thought', () async {
      final s = await fresh();
      final e = FakeEngine({
        start: const [Line(cp: 40, pv: ['e2e4', 'e7e5'], depth: 12), Line(cp: 35, pv: ['d2d4', 'd7d5'], depth: 12)],
        Pos.start().play('g2g4').fen: const [Line(cp: 150, pv: ['d7d5'], depth: 12)],
      });
      final g = await game(s, e);
      await g.tryMove('g2g4');
      expect((g.revealed, g.guess, g.moves.length, g.guesses, g.guessedRight), (true, 'g2g4', 0, 1, 0));
      await g.tryMove('e2e4');
      await settle();
      expect((g.guesses, g.guessedRight, g.moves.first, g.revealed), (1, 0, 'e2e4', false), reason: 'taking a path shown isn’t finding it');
      g.dispose();
      final h = await game(await fresh(), e);
      await h.tryMove('d2d4');
      expect((h.guesses, h.guessedRight), (1, 1));
      expect(h.found, startsWith('You found path'));
      h.dispose();
      final k = await game(await fresh(), e);
      k.reveal();
      await k.tryMove('d2d4');
      expect(k.guesses, 0);
      k.dispose();
    });

    test('played on from a position: saved, carried on, and no opening of yours', () async {
      final s = await fresh(), fen = Pos.start().play('e2e4').play('e7e5').play('g1f3').fen;
      final g = await game(s, FakeEngine({}), from: fen);
      expect(g.moves.length, 1, reason: 'the other side was to move');
      expect(g.canTakeBack, false);
      await g.play(g.pos.legal.first.uci);
      await settle();
      expect((g.canTakeBack, s.current!['f']), (true, fen));
      final saved = s.current!, h = Game(engine: FakeEngine({}), store: s, white: true, level: 3, botPause: Duration.zero, from: saved['f'] as String)..resume(saved);
      await settle();
      expect(h.moves, g.moves);
      expect(h.pos.fen, g.pos.fen);
      h.resign();
      final r = Store(await SharedPreferences.getInstance()).games.first;
      expect((r.start, r.trained, r.positions.last.fen), (fen, null, h.pos.fen));
      g.dispose();
      h.dispose();
    });
  });
}
