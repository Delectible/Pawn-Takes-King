import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:chess/chess.dart' as ch;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/book.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/ends.dart';
import 'package:pawn_takes_king/core/human.dart';
import 'package:pawn_takes_king/core/judge.dart';
import 'package:pawn_takes_king/core/puzzles.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/core/today.dart';
import 'package:pawn_takes_king/features/games/look_through.dart';
import 'package:pawn_takes_king/features/play/game.dart';
import 'package:pawn_takes_king/features/train/exercise_page.dart';
import 'package:pawn_takes_king/ui/look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

int perft(Pos p, int d) => d == 0 ? 1 : p.legal.fold(0, (a, m) => a + perft(p.play(m.uci), d - 1));
Line l(String pv, int cp, {int? mate}) => Line(cp: cp, mate: mate, pv: pv.split(' '), depth: 10);

String fenOf(Map<String, (String, bool)> men, {required bool white}) {
  final rows = [
    for (var r = 7; r >= 0; r--)
      [for (var f = 0; f < 8; f++) if (men[sq(f, r)] case (final p, final w)?) w ? p.toUpperCase() : p else '1'].join(),
  ];
  // Empty squares counted together: 11111 is refused, and the board is empty.
  final board = rows.join('/').replaceAllMapped(RegExp('1+'), (m) => '${m[0]!.length}');
  return '$board ${white ? 'w' : 'b'} - - 0 1';
}

void main() {
  test('positions are read as the chess package reads them', () {
    final pack = Pack.parse(File('assets/data/puzzles.txt').readAsStringSync()), all = <String>{Pos.start().fen};
    for (var i = 0; i < pack.all.length; i += 40) {
      var p = Pos(pack.all[i].fen);
      for (final m in pack.all[i].moves) {
        all.add((p = p.play(m)).fen);
        all.add(p.otherSide.fen);
      }
    }
    expect(all.length, greaterThan(500));
    // And ones that aren't right.
    all.addAll([
      '', 'x', '8/8/8/8/8/8/8/8 w - - 0 1', 'kk6/8/8/8/8/8/8/K7 w - - 0 1', 'kK6/8/8/8/8/8/8/8 w - - 0 1', 'k7/8/8/8/8/8/8/K6P w - - 0 1',
      'k7/8/8/8/8/8/8/K6 w - - 0 1', 'k7/8/8/8/8/8/8/K34 w - - 0 1', 'k7/8/8/8/8/8/8/K7 w QK - 0 1', 'k7/8/8/8/8/8/8/K7 w - e4 0 1',
      'k7/8/8/8/8/8/8/K7 w - - 0 0', 'k7/R7/8/8/8/8/8/K7 w - - 0 1', 'k7/8/8/8/8/8/8/K7 w - - -1 1', 'k7/8/8/8/8/8/8/K7  w - - 0 1',
    ]);
    List<Object?> look(ch.Chess c) => [
      c.generate_fen(), c.turn, c.half_moves, c.move_number, c.ep_square, c.kings[ch.Color.WHITE], c.kings[ch.Color.BLACK],
      for (final m in c.generate_moves()) '${m.fromAlgebraic}${m.toAlgebraic}${m.promotion?.name}${m.flags}',
    ];
    for (final f in all) {
      expect(look(readFen(f)), look(ch.Chess.fromFEN(f)), reason: f);
    }
  });

  test('a game played along gives the same positions as move by move', () {
    // Castling both sides, en passant and a promotion.
    final m = 'e2e4 a7a6 e4e5 d7d5 e5d6 b8c6 g1f3 c8g4 f1e2 d8d7 e1g1 e8c8 d6c7 g4f3 c7d8q'.split(' ');
    var p = Pos.start();
    final slow = [p.fen, for (final u in m) (p = p.play(u)).fen];
    expect([for (final x in Pos.line(Pos.start(), m)) x.fen], slow);
    expect(() => Pos.line(Pos.start(), ['e2e5']), throwsArgumentError);
  });

  test('the rules count every move', () {
    expect(perft(Pos.start(), 3), 8902);
    const busy = 'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1';
    expect(perft(Pos(busy), 2), 2039);
    expect(perft(Pos('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1'), 3), 2812);
  });

  test('every line taught is legal, and every id is its own', () {
    for (final o in openings) {
      for (final d in o.drills) {
        expect(d.moves.length, greaterThan(8), reason: d.name);
      }
    }
    expect({for (final o in openings) o.id}.length, openings.length);
    expect({for (final o in openings) for (final d in o.drills) '${o.id}/${d.name}'}.length, openings.fold(0, (a, o) => a + o.drills.length));
  });

  test('puzzles: legal to the last move, and every opening has some', () {
    final pack = Pack.parse(File('assets/data/puzzles.txt').readAsStringSync());
    expect(pack.all.length, greaterThan(3000));
    for (var i = 0; i < pack.all.length; i += 25) {
      final p = pack.all[i];
      expect(() => p.moves.fold(Pos(p.fen), (Pos x, m) => x.play(m)), returnsNormally, reason: p.id);
      expect(p.moves.length.isEven, true);
    }
    for (final o in openings) {
      for (final ph in [Phase.opening, Phase.middle]) {
        final own = pack.all.where((p) => p.openings.contains(o.id) && p.phase == ph).toList();
        expect(own.length, greaterThan(20), reason: '${o.id} $ph');
        // Solved from the side you play it from.
        for (final p in own) {
          expect(p.fen.split(' ')[1] == 'b', o.white, reason: '${o.id} ${p.id}');
        }
      }
    }
  });

  test('openings get their names, and the computer varies its replies', () {
    final b = Book.parse(File('assets/data/openings.txt').readAsStringSync());
    final p = uciLine('e4 c5').fold(Pos.start(), (Pos a, m) => a.play(m));
    expect(b.nameOf(p), 'Sicilian Defense');
    expect(trainedFor('Sicilian Defense: Najdorf Variation', false)!.id, 'sicilian');
    expect(trainedFor('Sicilian Defense', true), null);
    final r = Random(1), seen = {for (var i = 0; i < 60; i++) b.reply(['e2e4'], r)};
    expect(seen.length, greaterThan(3));
    expect(seen, isNot(contains(null)));
  });

  test('engine lines are read, bounds left out', () {
    final (k, x) = parseInfo('info depth 12 seldepth 18 multipv 2 score cp 31 nodes 9 nps 9 time 5 pv e2e4 e7e5')!;
    expect((k, x.cp, x.depth, x.pv.join(' ')), (2, 31, 12, 'e2e4 e7e5'));
    expect(parseInfo('info depth 5 multipv 1 score mate -3 pv a2a3')!.$2.cp, -9997);
    expect(parseInfo('info depth 5 score cp 3 lowerbound pv a2a3'), null);
  });

  group('paths', () {
    test('two or three, near the best, with different aims first', () {
      final p = Pos.start();
      final got = pickPaths(p, [l('e2e4 e7e5', 35), l('d2d4 d7d5', 33), l('g1f3 d7d5', 30), l('c2c4 e7e5', 25), l('g2g4 d7d5', -140)]);
      expect(got.length, 3);
      expect(got.first.san, 'e4');
      expect(got.map((g) => g.san), contains('Nf3'));
      expect(got.map((g) => g.san), isNot(contains('g4')));
    });

    test('one good move means one path', () {
      expect(pickPaths(Pos.start(), [l('e2e4', 300), l('d2d4', 0)]).length, 1);
    });

    test('says only what is on the board', () {
      String why(String fen, String pv, {int? mate, int cp = 30}) => explain(Pos(fen), l(pv, cp, mate: mate)).why;
      expect(why('6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1', 'a1a8', mate: 1), 'Checkmate.');
      // An undefended knight: a real win of a piece, once things settle.
      expect(why('4k3/8/8/3n4/8/8/8/3RK3 w - - 0 1', 'd1d5 e8e7 e1e2', cp: 600), contains('Leads to winning'));
      // The same knight guarded by a pawn: a rook for a knight isn't a win.
      expect(why('4k3/8/4p3/3n4/8/8/8/3RK3 w - - 0 1', 'd1d5 e6d5 e1e2'), contains('Trades on d5'));
      expect(why('r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 0 1', 'f1c4 f8c5 e1g1'), 'Brings out the bishop to eye d5, then castles.');
      expect(why(Pos.start().fen, 'e2e3 d7d5'), 'A quiet pawn move: guards d4 and f4.');
      // A pawn up for now, but the score says even: not "won".
      expect(why('rnbqkbnr/ppp1pppp/8/8/2pP4/8/PP2PPPP/RNBQKBNR w KQkq - 0 3', 'e2e4 b7b5'), isNot(contains('Leads to winning')));
      expect(why('rnbqkbnr/ppp1pppp/8/3p4/2P5/8/PP1PPPPP/RNBQKBNR w KQkq - 0 2', 'c4d5 g8f6 g1f3'), isNot(contains('ahead')));
      expect(why('4k3/8/8/8/1q6/8/8/R3K1N1 w - - 0 1', 'e1f1'), isNot(contains('Attacks')));
    });
  });

  test('an attack is only named when the piece could really be taken', () {
    String why(String fen, String pv) => explain(Pos(fen), l(pv, 30)).why;
    // The knight on e4 points at the queen, but it shields its own king.
    expect(why('k3r3/8/3q4/8/8/2NP4/8/4K3 w - - 0 1', 'c3e4 a8a7'), isNot(contains('Attacks')));
    // The same without the pin, and for Black.
    expect(why('k7/7r/3q4/8/8/2NP4/8/K7 w - - 0 1', 'c3e4 a8a7'), 'Attacks the queen on d6.');
    expect(why('4k3/8/2np4/8/8/3Q4/8/K3R3 b - - 0 1', 'c6e5 a1a2'), isNot(contains('Attacks')));
    // Pinned along the line it attacks on: it can take.
    expect(why('4q2k/8/8/8/8/8/R7/4K3 w - - 0 1', 'a2e2 h8h7'), 'Attacks the queen on e8.');

    // Many real positions. Checked another way than the app does it: take the
    // piece by hand and look whether our own king is hit.
    final pack = Pack.parse(File('assets/data/puzzles.txt').readAsStringSync());
    final says = RegExp(r'^Attacks the (\w+) on (\w\d)\.$');
    var positions = 0, attacks = 0;
    final wrong = <String>[];
    for (var i = 0; i < pack.all.length && positions < 1000; i += 4, positions++) {
      final x = pack.all[i], pos = Pos(x.fen).play(x.moves.first), white = pos.whiteToMove;
      for (final m in pos.legal) {
        final hit = says.firstMatch(explain(pos, l(m.uci, 0)).why);
        if (hit == null) continue;
        attacks++;
        final to = hit[2]!, men = {...pos.play(m.uci).pieces};
        final named = pieceName[men[to]?.$1] == hit[1] && men[to]!.$2 != white;
        men[to] = men.remove(m.to)!;
        final after = Pos(fenOf(men, white: !white));
        final king = men.entries.firstWhere((e) => e.value == ('k', white)).key;
        if (!named || after.attackers(king, byWhite: !white).isNotEmpty) wrong.add('${pos.fen} ${m.uci} ${hit[0]}');
      }
    }
    printOnFailure('$positions positions, $attacks attacks named, ${wrong.length} false');
    expect((positions, attacks > 1000), (1000, true));
    expect(wrong, isEmpty);
  });

  test('scores read plainly', () {
    expect([score(3, null), score(-4, null), score(31, null), score(-150, null), score(9998, 2)], ['0.0', '0.0', '+0.3', '-1.5', 'M2']);
  });

  test('a loose player strays, a tight one does not', () {
    final lines = [l('e2e4', 40), l('d2d4', 30), l('g2g4', -120), l('f2f3', -160)];
    int odd(double loose) {
      final r = Random(3);
      return [for (var i = 0; i < 400; i++) pickLikePerson(Pos.start(), lines, loose, r)].where((m) => m == 'g2g4' || m == 'f2f3').length;
    }
    expect(odd(260), greaterThan(100));
    expect(odd(45), lessThan(30));
  });

  group('a game', () {
    late Store s;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = Store(await SharedPreferences.getInstance());
    });

    Future<Game> begin(FakeEngine e) async {
      final g = Game(engine: e, store: s, white: true, level: 1, random: Random(1), botPause: Duration.zero)..start();
      await settle();
      return g;
    }

    test('a blunder is marked and becomes a puzzle; a good move does not', () async {
      final e = FakeEngine({
        Pos.start().fen: [l('e2e4 e7e5', 40), l('g1f3 d7d5', 35), l('g2g4 e7e5', -500)],
      });
      final g = await begin(e);
      expect(g.paths.length, 2);
      await g.play('g2g4');
      await settle();
      expect(g.lastNote!.verdict, Verdict.blunder);
      expect(g.yourTurn, true);
      g.resign();
      expect(s.games.single.result, 'lost');
      final p = s.mine.single;
      expect((p.fen, p.played, p.accept.join(' ')), (Pos.start().fen, 'g2g4', 'e2e4 g1f3'));
      g.dispose();

      final h = await begin(e);
      await h.play('e2e4');
      await settle();
      expect((h.lastNote!.verdict, h.lastNote!.path), (Verdict.best, 'A'));
      h.resign();
      expect(s.mine.length, 1);
      h.dispose();
    });

    test('taking a move back forgets it, and a game can be carried on', () async {
      final g = await begin(FakeEngine({}));
      await g.play('e2e4');
      await settle();
      expect(g.moves.length, 2);
      final saved = jsonDecode(jsonEncode(s.current)) as Json;
      g.takeBack();
      await settle();
      expect((g.moves.length, g.notes.length, g.yourTurn), (0, 0, true));
      g.dispose();
      final h = Game(engine: FakeEngine({}), store: s, white: true, level: 1, botPause: Duration.zero)..resume(saved);
      await settle();
      expect((h.moves.length, h.notes.length, h.yourTurn), (2, 1, true));
      h.dispose();
    });

    test('a mistake taken back still becomes a puzzle, once', () async {
      final e = FakeEngine({Pos.start().fen: [l('e2e4 e7e5', 40), l('g1f3 d7d5', 35), l('g2g4 e7e5 f2f3 d8h4', -500)]});
      var g = await begin(e);
      for (var i = 0; i < 2; i++) {
        await g.play('g2g4');
        await settle();
        g.takeBack();
        await settle();
      }
      expect((g.takenBack.length, g.notes.length, s.mine.length), (1, 0, 0));
      // It lives through closing the app.
      final saved = jsonDecode(jsonEncode(s.current)) as Json;
      g.dispose();
      g = Game(engine: e, store: s, white: true, level: 1, botPause: Duration.zero)..resume(saved);
      await settle();
      await g.play('e2e4');
      await settle();
      g.resign();
      final p = s.mine.single;
      expect((p.played, p.accept.first, p.reply.join(' ')), ('g2g4', 'e2e4', 'e7e5 f2f3 d8h4'));
      expect(s.games.single.notes.single.verdict, Verdict.best);
      g.dispose();
    });

    test('one of these is a trap: shown, counted, and never in a normal game', () async {
      final start = uciLine('e4 d5').fold(Pos.start(), (Pos a, m) => a.play(m));
      final lines = [l('e4d5 d8d5', 40), l('b1c3 d5e4', 30), l('f1b5 c7c6 b5a4 b7b5', -250), l('h2h4 d5e4', -200)];
      final traps = trapsIn(start, lines);
      expect(traps.map((t) => t.san), ['Bb5+']);
      expect(pickPaths(start, lines).any((p) => p.trap), false);
      // Mate and won material are never promised by one.
      expect(traps.single.why, 'Checks the king, so they must answer it.');

      s.help = Help.trap;
      final e = FakeEngine({start.fen: lines, start.play('f1b5').fen: [l('c7c6 b5a4 b7b5', 250)]});
      final g = Game(engine: e, store: s, white: true, level: 1, random: Random(2), botPause: Duration.zero)
        ..resume({'m': 'e2e4 d7d5', 'n': <dynamic>[], 'g': <String, dynamic>{}});
      await settle();
      expect((g.pos.fen.split(' ').first, g.paths.length, g.paths.where((p) => p.trap).length), (start.fen.split(' ').first, 3, 1));
      await g.play('f1b5');
      await settle();
      expect((g.lastTrap!.san, g.trapsShown, g.trapsSpotted, g.lastNote!.verdict), ('Bb5+', 1, 0, Verdict.blunder));
      g.dispose();
    });

    test('what do they want: only when it matters', () async {
      // Scholar's mate is on its way: Black to move sees Qxf7.
      const f = 'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3';
      final theirs = Pos(f).otherSide;
      expect(threatIn(theirs, [l('h5f7', 9999, mate: 1)], 50)!.why, 'Checkmate.');
      expect(threatIn(theirs, [l('g1f3 g8f6', 40)], 50), null);
      expect(threatIn(theirs, [], 50), null);
      final g = await begin(FakeEngine({}));
      await g.askThreat();
      expect((g.threatKnown, g.threat), (true, null));
      await g.play('e2e4');
      await settle();
      expect(g.threatAsked, false);
      g.dispose();
    });

    test('mate ends it and clears the game to carry on', () async {
      final g = Game(engine: FakeEngine({}), store: s, white: true, level: 1, botPause: Duration.zero)
        ..resume({'m': uciLine('e4 e5 Bc4 Nc6 Qh5 Nf6').join(' '), 'n': <dynamic>[], 'g': <String, dynamic>{}});
      await settle();
      await g.play('h5f7');
      await settle();
      expect((g.result, g.how, s.current, s.games.length), ('won', 'Checkmate', null, 1));
      g.dispose();
    });

    test('closing the app right after a move keeps the move', () async {
      final e = FakeEngine({});
      final g = await begin(e);
      // Not one of the engine's moves, so it takes a moment to judge.
      unawaited(g.play('g1f3'));
      // Closed at once, before the verdict.
      final saved = jsonDecode(jsonEncode(s.current)) as Json;
      g.dispose();
      await settle();
      expect((saved['m'], s.current!['m']), ('g1f3', 'g1f3'));
      final h = Game(engine: e, store: s, white: true, level: 1, random: Random(1), botPause: Duration.zero)..resume(saved);
      await settle();
      expect((h.moves.first, h.moves.length, h.yourTurn), ('g1f3', 2, true));
      h.dispose();
    });

    test('closing the app right after mate keeps the won game, once', () async {
      final e = FakeEngine({});
      Game carryOn(Json j) => Game(engine: e, store: s, white: true, level: 1, botPause: Duration.zero)..resume(j);
      final g = carryOn({'m': uciLine('e4 e5 Bc4 Nc6 Qh5 Nf6').join(' '), 'n': <dynamic>[], 'g': <String, dynamic>{}});
      // Mate before the paths were there, so it is still being judged.
      unawaited(g.play('h5f7'));
      final saved = s.current;
      g.dispose();
      await settle();
      expect((saved!['m'] as String).endsWith('h5f7'), true);
      final h = carryOn(jsonDecode(jsonEncode(saved)) as Json);
      await settle();
      expect((h.result, h.how, s.current, s.games.length, s.games.single.result), ('won', 'Checkmate', null, 1, 'won'));
      h.dispose();
    });

    test('a lost engine says so and can be tried again', () async {
      final e = FakeEngine({})..broken = true;
      final g = await begin(e);
      expect(g.engineLost, true);
      e.broken = false;
      g.retry();
      await settle();
      expect((g.engineLost, g.paths.isNotEmpty), (false, true));
      g.dispose();
    });
  });

  test('what you miss comes back sooner, and a damaged list spares the rest', () async {
    var now = DateTime(2026, 12, 22);
    SharedPreferences.setMockInitialValues({'games': '[{"broken":1}]'});
    final prefs = await SharedPreferences.getInstance();
    final s = Store(prefs, now: () => now);
    expect(s.games, isEmpty);
    expect(prefs.getString('games.bad'), isNotNull);
    MyPuzzle p(String id) => MyPuzzle(id: id, fen: Pos.start().fen, accept: ['e2e4'], pv: ['e2e4'], played: 'g2g4', phase: Phase.opening, due: now);
    final a = p('a'), b = p('b');
    s
      ..addGame(GameRecord(id: '1', at: now, white: true, level: 1, moves: ['g2g4'], result: 'lost', opening: 'Italian Game', notes: []), [a, b])
      ..answered(a, true)
      ..answered(a, true)
      ..answered(b, false);
    now = now.add(const Duration(days: 1));
    expect(s.due.map((x) => x.id), ['b']);
    expect(s.yours.map((o) => o.id), ['italian']);
    final again = Store(prefs, now: () => now);
    expect((again.mine.length, again.games.length, again.tried), (2, 1, 3));
  });

  test('why a move was bad: their answer, in words that hold', () {
    final after = Pos('rnbqkbnr/pppp1ppp/8/4p3/6P1/5P2/PPPPP2P/RNBQKBNR b KQkq - 0 2');
    expect(punishment(after, ['d8h4'], 0), (san: 'Qh4#', why: 'Checkmate.'));
    expect(punishment(after, ['b8c6'], 40), null, reason: 'one quiet move shows nothing');
    expect(punishment(after, ['a1a1'], 40), null);
    for (final cp in [-600, -90, 0, 35, 800]) {
      expect(cpOf(winChance(cp)), closeTo(cp, 1));
    }
  });

  test('saved to a file and back: nothing lost, twice changes nothing', () async {
    final now = DateTime(2026, 12, 24);
    Future<Store> fresh() async {
      SharedPreferences.setMockInitialValues({});
      return Store(await SharedPreferences.getInstance(), now: () => now);
    }

    MyPuzzle p(String id) => MyPuzzle(id: id, fen: Pos.start().fen, accept: ['e2e4'], pv: ['e2e4'], played: 'g2g4', phase: Phase.opening, due: now);
    GameRecord g(String id, int day) => GameRecord(id: id, at: DateTime(2026, 12, day), white: true, level: 1, moves: ['e2e4'], result: 'won', opening: null, notes: []);
    final a = await fresh()
      ..addGame(g('1', 1), [p('1-0'), p('1-1')])
      ..picked = {'italian'};
    a
      ..answered(a.mine.first, true)
      ..drilled('italian/x', true);
    final file = a.backup();
    final b = await fresh()
      ..addGame(g('2', 2), [p('2-0')])
      ..addGame(g('1', 1), [p('1-0')])
      ..picked = {'ruy'}
      ..saveYou();
    expect(b.restore(file), (games: 0, puzzles: 1));
    expect((b.games.map((x) => x.id).join(), b.mine.length), ('21', 3));
    expect(b.picked, {'italian', 'ruy'});
    expect((b.mine.firstWhere((x) => x.id == '1-0').box, b.drillBox['italian/x'], b.solved), (1, 1, 1));
    final once = b.backup();
    expect(b.restore(file), (games: 0, puzzles: 0));
    expect(b.backup(), once);
    for (final bad in ['', '{}', 'x', '{"app":"pawn-takes-king"}', file.replaceAll('e2e4', 'e2e5')]) {
      expect(() => b.restore(bad), throwsFormatException, reason: bad);
    }
    expect(b.backup(), once);
  });

  test('saves from before 0.2.0 still open', () async {
    SharedPreferences.setMockInitialValues({
      'you': '{"picked":[],"box":{},"due":{},"rating":1000,"solved":7,"tried":9,"seen":[],"paths":false,"level":2}',
      'mine': '[{"id":"1-6","f":"${Pos.start().fen}","a":["e2e4"],"v":["e2e4"],"x":"g2g4","h":"opening","o":null,"b":0,"d":0}]',
      'games': '[{"id":"1","at":0,"w":true,"l":1,"m":"g2g4","r":"lost","o":null,"n":[{"p":0,"b":55,"a":20,"m":"e2e4","v":["e2e4"]}]}]',
    });
    final s = Store(await SharedPreferences.getInstance());
    expect((s.help, s.showPaths), (Help.off, false));
    expect([...s.mine.single.reply, ...s.games.single.notes.single.reply], isEmpty);
    expect(marchOf(s.solved), (rank: 3, crowns: 1));
    expect((marchOf(0), marchOf(6)), ((rank: 2, crowns: 0), (rank: 8, crowns: 1)));
  });

  test('the real Stockfish, as shipped, finds the paths', () async {
    final e = UciEngine();
    addTearDown(e.close);
    final p = uciLine('e4 e5 Nf3 Nc6').fold(Pos.start(), (Pos a, m) => a.play(m));
    final paths = pickPaths(p, await e.analyse(p.fen, ms: 500, lines: 6));
    expect(paths.length, inInclusiveRange(2, 3));
    expect(paths.map((x) => x.san).toSet().intersection({'Bb5', 'Bc4', 'd4', 'Nc3'}), isNotEmpty);
    final mate = await e.analyse('6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1', ms: 200);
    expect((mate.first.mate, mate.first.move), (1, 'a1a8'));
    expect(p.isLegal((await e.moveAs(p.fen, elo: 1500, ms: 100))!), true);
    // Stopped early, it still answers.
    final slow = e.analyse(p.fen, ms: 8000);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final w = Stopwatch()..start();
    e.stop();
    expect(await slow, isNotEmpty);
    expect(w.elapsedMilliseconds, lessThan(2000));
  }, skip: Process.runSync('which', ['node']).exitCode != 0 ? 'needs Node' : false);

  group('what is kept about you', () {
    GameRecord g(String id, String from) => GameRecord(id: id, at: DateTime(2026), white: true, level: 0, moves: const ['e2e4', 'e7e5'], result: 'won', opening: null, notes: [], from: from, yours: 1200, pace: 'rapid', looked: false);
    MyPuzzle z(String id) => MyPuzzle(id: id, fen: Pos.start().fen, accept: const ['e2e4'], pv: const ['e2e4'], played: 'a2a3', phase: Phase.opening, due: DateTime(2026));

    test('disconnecting forgets the name, ratings, games and puzzles from there, and only those', () async {
      SharedPreferences.setMockInitialValues({'you.bad': 'secret-name'});
      final p = await SharedPreferences.getInstance(), s = Store(p);
      s
        ..name = 'secret-name'
        ..saveSite({'chess_rapid': {'last': {'rating': 1200, 'date': 1}, 'best': {'rating': 1300}}})
        ..bring([g('b1-1', 'Chess.com'), g('b1-11', 'file')])
        ..addGame(g('5', ''), [z('5-0')]);
      s.lookedAt(s.brought.firstWhere((x) => x.id == 'b1-1'), [], [z('x')]);
      s.lookedAt(s.brought.firstWhere((x) => x.id == 'b1-11'), [], [z('x')]);
      final gone = s.brought.firstWhere((x) => x.from == 'Chess.com');
      s.forgetSite();
      // The engine was still busy with one of them.
      s.lookedAt(gone, [], [z('x')]);
      final all = [for (final k in p.getKeys()) p.getString(k)].join();
      expect(all.contains('secret-name') || all.contains('Chess.com'), false);
      expect(s.site, isEmpty);
      expect([for (final x in s.mine) x.id], ['5-0', 'b1-11-0']);
      expect(s.brought.single.id, 'b1-11');
      expect(s.games.single.id, '5');
    });

    test('deleting everything leaves nothing, and nothing is written after it', () async {
      SharedPreferences.setMockInitialValues({});
      final p = await SharedPreferences.getInstance(), s = Store(p)..name = 'me';
      s.saveYou();
      await s.eraseAll();
      s
        ..saveYou()
        ..addGame(g('5', ''), []);
      expect(p.getKeys(), isEmpty);
    });

    test('days trained and the phase missed most', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 3, 27, 23, 50);
      final s = Store(await SharedPreferences.getInstance(), now: () => now);
      expect((s.trainedToday, s.weakest), (false, null));
      for (var i = 0; i < 12; i++) {
        s
          ..answeredPack('e$i', 900, i.isEven, Phase.ending)
          ..answeredPack('o$i', 900, true, Phase.opening);
      }
      expect((s.trainedToday, s.weakest), (true, Phase.ending));
      now = now.add(const Duration(minutes: 20));
      expect((s.trainedToday, s.daysThisWeek), (false, 1));
      s.drilled('italian/x', true);
      expect(s.daysThisWeek, 2);
      final again = Store(await SharedPreferences.getInstance(), now: () => now);
      expect((again.daysThisWeek, again.weakest), (2, Phase.ending));
      now = now.add(const Duration(days: 8));
      expect(s.daysThisWeek, 0);
      expect(Today(s).words, '10 puzzles, mostly endings.');
    });
  });

  test('the paths stand out on every board', () {
    double lum(Color c) => c.computeLuminance();
    for (final b in Look.boards) {
      for (final sq in [b.$2, b.$3, b.$4, b.$5]) {
        for (final p in Look.paths) {
          final a = lum(sq), z = lum(p), on = (max(a, z) + .05) / (min(a, z) + .05), rim = 1.05 / (a + .05);
          // The colour itself, or its white rim, against the square.
          expect(max(on, rim), greaterThan(2.4), reason: '${b.$1} $sq $p');
        }
      }
    }
  });

  group('where a path ends', () {
    List<String> said(Map<String, (String, bool)> a, Map<String, (String, bool)> b, {bool you = true}) =>
        changes(Pos(fenOf(a, white: true)), Pos(fenOf(b, white: true)), you: you);
    const kings = {'g1': ('k', true), 'g8': ('k', false)};
    // Each fact once where it's true, once where it isn't.
    test('queens off', () {
      final both = {...kings, 'd1': ('q', true), 'd8': ('q', false)};
      expect(said(both, kings), contains('The queens are off.'));
      expect(said(both, {...kings, 'd1': ('q', true)}), isNot(contains('The queens are off.')));
      expect(said(kings, kings), isEmpty);
    });
    test('a passed pawn', () {
      final a = {...kings, 'd4': ('p', true), 'e7': ('p', false)};
      expect(said(a, {...kings, 'd5': ('p', true)}), contains('You have a passed pawn on d5.'));
      expect(said(a, {...kings, 'd5': ('p', true)}, you: false), contains('They have a passed pawn on d5.'));
      expect(said(a, {...kings, 'd5': ('p', true), 'e7': ('p', false)}).join(), isNot(contains('passed')));
      // Passed before, only further on now.
      expect(said({...kings, 'd4': ('p', true)}, {...kings, 'd6': ('p', true)}).join(), isNot(contains('passed')));
    });
    test('castled', () {
      final a = Pos('r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1');
      expect(changes(a, a.play('e1g1'), you: true), contains('Your king has castled.'));
      expect(changes(a, a.play('e1c1'), you: false), contains('Their king has castled.'));
      final walked = ['e1f1', 'e8d8', 'f1g1', 'd8e8'].fold(a, (p, m) => p.play(m));
      expect(changes(a, walked, you: true).join(), isNot(contains('castled')));
    });
    test('pawns in front of the king', () {
      final q = {...kings, 'd1': ('q', true), 'd8': ('q', false), 'a2': ('p', true), 'a7': ('p', false)};
      final a = {...q, 'g7': ('p', false), 'h7': ('p', false), 'g2': ('p', true)};
      expect(said(a, {...q, 'g2': ('p', true)}), contains('Their king has no pawns in front of it.'));
      expect(said(a, {...q, 'g2': ('p', true), 'h6': ('p', false)}).join(), isNot(contains('in front')));
    });
    test('two pawns on a file, and an open one', () {
      final r = {...kings, 'a1': ('r', true)};
      final a = {...r, 'c2': ('p', true), 'd2': ('p', true), 'c7': ('p', false), 'd7': ('p', false)};
      final b = {...r, 'c2': ('p', true), 'c3': ('p', true), 'c7': ('p', false)};
      expect(said(a, b), containsAll(['You have two pawns on the c-file.', 'The d-file is open.']));
      expect(said(a, a), isEmpty);
      expect(said({...a}..remove('a1'), {...b}..remove('a1')).join(), isNot(contains('open')), reason: 'no rook to use it');
    });
    test('pieces traded', () {
      final a = {...kings, 'c3': ('n', true), 'c6': ('n', false)};
      expect(said(a, kings), contains('Each side has one piece fewer.'));
      expect(said(a, {...kings, 'c3': ('n', true)}).join(), isNot(contains('fewer')));
    });
    test('never in the middle of an exchange', () {
      final p = ['e2e4', 'e7e5', 'g1f3', 'b8c6'].fold(Pos.start(), (p, m) => p.play(m));
      final end = endOf(p, ['d2d4', 'e5d4', 'f3d4', 'c6d4', 'd1d4', 'd7d6', 'b1c3', 'g8f6'])!;
      expect(end.at('d6'), ('p', false));
      expect(end.at('c3'), ('n', true), reason: 'the last calm one with a move after it');
      expect(endOf(p, ['d2d4', 'e5d4', 'f3d4', 'c6d4']), null);
    });
  });

  test('a person takes back, and overlooks a quiet knight jump more than a hanging queen', () {
    final p = ['e2e4', 'd7d5', 'e4d5'].fold(Pos.start(), (p, m) => p.play(m));
    final before = ['e2e4', 'd7d5'].fold(Pos.start(), (p, m) => p.play(m));
    final r = Random(1), lines = [l('g8f6', 0), l('d8d5', -40), l('c7c6', -60)];
    final back = [for (var i = 0; i < 200; i++) pickLikePerson(p, lines, 110, r, last: before.move('e4d5'))].where((m) => m == 'd8d5').length;
    expect(back, greaterThan(180));
    // Two ways to lose a queen: to a pawn next to it, or to a fork far off.
    final q = Pos('4k3/8/8/4p3/8/8/3Q4/4K2n w - - 0 1');
    expect(hardToSee(q.otherSide, q.otherSide.move('e5e4')!), lessThan(hardToSee(q.otherSide, q.otherSide.move('h1f2')!)));
  });

  test('a puzzle goes on while only one move will do, and old ones still open', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance(), s = Store(p);
    final x = MyPuzzle(id: 'a', fen: Pos.start().fen, accept: const ['e2e4'], pv: const ['e2e4'], played: 'a2a3', phase: Phase.opening, due: s.now());
    final two = MyPuzzle(id: 'b', fen: Pos.start().fen, accept: const ['e2e4', 'd2d4'], pv: const ['e2e4'], played: 'a2a3', phase: Phase.opening, due: s.now());
    expect(MyPuzzle.of(x.json).on, null);
    s.mine = [x, two];
    final at1 = Pos.start().play('e2e4'), at2 = at1.play('e7e5'), at3 = at2.play('g1f3'), at4 = at3.play('b8c6');
    final e = FakeEngine({at1.fen: [l('e7e5', 0)], at2.fen: [l('g1f3', 200), l('a2a3', 0)], at3.fen: [l('b8c6', 0)], at4.fen: [l('f1b5', 40), l('f1c4', 30)]});
    final k = LookThrough(() => e, s);
    expect(k.waiting, true);
    await k.run();
    expect(x.on, ['e7e5', 'g1f3']);
    expect(two.on, isEmpty);
    expect(k.waiting, false);
    expect(Store(p).mine.isEmpty || Store(p).mine.first.on!.length == 2, true);
    expect(Exercise.mine(x).moves, ['e2e4', 'e7e5', 'g1f3']);
  });
}
