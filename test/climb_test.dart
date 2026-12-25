import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/bring.dart';
import 'package:pawn_takes_king/core/climb.dart';
import 'package:pawn_takes_king/core/endings.dart';
import 'package:pawn_takes_king/core/net.dart' show NetFail;
import 'package:pawn_takes_king/core/puzzles.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/features/games/look_through.dart';
import 'package:pawn_takes_king/features/play/game.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  var today = DateTime.utc(2026, 12, 24, 12);
  Future<Store> open([Map<String, Object>? had]) async {
    if (had != null) SharedPreferences.setMockInitialValues(had);
    return Store(await SharedPreferences.getInstance(), now: () => today);
  }

  setUp(() => today = DateTime.utc(2026, 12, 24, 12));

  // What Chess.com's public pages answer, newest game last.
  Json game(int day, int elo, {String kind = 'rapid', String end = 'Me won by resignation'}) => {
    'rules': 'chess', 'time_class': kind,
    'pgn': '[White "Me"]\n[Black "x"]\n[Result "1-0"]\n[UTCDate "2026.12.${'$day'.padLeft(2, '0')}"]\n[UTCTime "10:00:00"]\n[WhiteElo "$elo"]\n[BlackElo "800"]\n[Termination "$end"]\n\n1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O Nf6 5. d3 d6 6. a3 a${day.isEven ? 6 : 5} 1-0',
  };
  final stats = {
    'chess_rapid': {'last': {'rating': 772, 'date': DateTime.utc(2026, 12, 23, 9).millisecondsSinceEpoch ~/ 1000, 'rd': 40}, 'best': {'rating': 801, 'date': 1, 'game': ''}, 'record': {'win': 40, 'loss': 35, 'draw': 5}},
    'chess_blitz': {'last': {'rating': 610, 'date': 1}, 'record': {'win': 1, 'loss': 2, 'draw': 0}},
    'tactics': {'highest': {'rating': 1300, 'date': 1}, 'lowest': {'rating': 400, 'date': 1}},
  };
  late List<Json> theirs;
  late List<String> asked;
  Future<String> get(String u) async {
    asked.add(u.split('/pub/player/').last);
    if (u.endsWith('archives')) return jsonEncode({'archives': ['https://api.chess.com/pub/player/me/games/2026/12']});
    if (u.endsWith('stats')) return jsonEncode(stats);
    return jsonEncode({'games': theirs});
  }

  setUp(() {
    asked = [];
    theirs = [game(10, 700), game(12, 640, kind: 'blitz'), game(20, 740, end: 'Me won on time'), game(20 + 1, 752)];
  });

  test('rating and games come in together, then only what’s new', () async {
    final s = await open({});
    expect(await sync(s, 'Me', get), (found: 4, added: 4, left: 0));
    expect(asked, ['me/games/archives', 'me/games/2026/12', 'me/stats']);
    expect(s.climbing, 'Chess.com/rapid', reason: 'the pace played most');
    expect([for (final p in s.ratings) p.$2], [700, 740, 752, 772]);
    expect([s.site['best']['rapid'], s.site['record']['rapid'], s.site['puzzles']], [801, [40, 35, 5], 1300]);
    expect(s.brought.map((g) => g.onTime), [false, true, false, false]);
    expect((s.stage, stages[s.stage].name), (1, '600 to 800'));
    theirs.add(game(23, 772));
    expect((await sync(s, 'Me', get)).added, 1);
    // Published late, though played before the newest one.
    theirs.insert(4, game(22, 760)..['pgn'] = (game(22, 760)['pgn'] as String).replaceFirst('10:00:00', '20:00:00'));
    expect((await sync(s, 'Me', get)).added, 1);
    final again = await open();
    expect([again.ratings, again.stage, again.name], [s.ratings, 1, 'Me']);
    again.climbIn('Chess.com/blitz');
    expect((again.strength, again.stage), (640, 1));
  });

  test('games from before 0.4.0 learn their rating, and a silent stats page is no harm', () async {
    final s = await open({});
    await sync(s, 'Me', get);
    for (final g in s.brought) {
      g.yours = null;
    }
    expect((await sync(s, 'Me', (u) => u.endsWith('stats') ? throw const NetFail(503) : get(u))).added, 0);
    expect(s.brought.every((g) => g.yours != null), true);
    await expectLater(sync(s, 'Me', (_) => throw const NetFail(0)), throwsA(isA<NetFail>()));
    expect(s.brought.length, 4);
  });

  test('up at once, down only when it’s clear', () async {
    final s = await open({});
    void at(int r) {
      today = today.add(const Duration(days: 1));
      s.saveSite({'chess_rapid': {'last': {'rating': r, 'date': today.millisecondsSinceEpoch ~/ 1000}}});
    }

    at(790);
    expect((s.stage, s.stageSince), (1, 0));
    at(800);
    expect((s.stage, s.stageSince), (2, today.millisecondsSinceEpoch));
    at(760);
    expect(s.stage, 2);
    at(750);
    expect(s.stage, 1);
    s.saveSite({'chess_rapid': 'nonsense', 'chess_blitz': {'last': null}});
    expect(s.strength, 750);
    expect([for (final r in [100, 599, 600, 1399, 1400, 2700]) stages[stageAt(r)].from], [0, 0, 600, 1200, 1400, 2000]);
  });

  test('every range has a plan that can be done', () async {
    final pack = Pack.parse(await File('assets/data/puzzles.txt').readAsString());
    for (final g in stages) {
      expect({for (final x in g.steps) x.id}.length, g.steps.length);
      for (final x in g.steps) {
        if (x.kind == Kind.puzzles) {
          final n = pack.all.where((p) => x.themes.contains(p.theme) || x.themes.contains(p.end)).length;
          expect(n, greaterThan(x.need * 4), reason: '${g.name}, ${x.title}');
        }
        for (final e in x.ends) {
          expect(endingById(e), isNotNull, reason: e);
        }
      }
    }
  });

  test('steps count, a round starts over, and it all goes into the file', () async {
    final s = await open({})..tell(700);
    final g = stages[s.stage];
    for (var i = 0; i < 12; i++) {
      s.stepDone('mate1');
    }
    s.endingDone('queen');
    expect(doneIn(s, g, g.steps.first), 12);
    expect(shareOf(s, g), closeTo((1 + 1 / 3) / g.steps.length, .001));
    final file = s.backup(), t = await open({})..restore(file);
    expect([t.stage, t.plan], [s.stage, s.plan]);
    s.newRound(600);
    expect(s.plan, {'end/queen': 1});
  });

  test('an ending comes back after some days, sooner when it goes wrong', () async {
    var now = DateTime(2026, 5, 1, 12);
    SharedPreferences.setMockInitialValues({});
    final s = Store(await SharedPreferences.getInstance(), now: () => now);
    s.endingMissed('pawn');
    expect((s.endingKnown('pawn'), s.endingIsDue('pawn')), (false, false), reason: 'never known');
    s
      ..endingDone('pawn')
      ..endingDone('pawn');
    expect((s.endingKnown('pawn'), s.endingIsDue('pawn'), s.drillBox['end/pawn']), (true, false, 1), reason: 'twice in a row counts once');
    now = DateTime(2026, 5, 2, 13);
    expect(s.endingIsDue('pawn'), true);
    s.endingDone('pawn');
    now = DateTime(2026, 5, 4);
    expect(s.endingIsDue('pawn'), false);
    s.endingMissed('pawn');
    now = DateTime(2026, 5, 5, 1);
    expect(s.endingIsDue('pawn'), true);
    // Known from before 0.9.0: no day was kept, so it's time.
    s.plan['end/queen'] = 1;
    expect(s.endingIsDue('queen'), true);
  });

  test('every opening has endings to play out', () {
    for (final o in openings) {
      expect(endingsFor(o).length, inInclusiveRange(2, 3), reason: o.name);
    }
  });

  test('a trend is said only when it is more than luck', () {
    List<List<String>> games(int now, int then, [String m = 'mh']) => [
      for (final n in [now, then]) for (var i = 0; i < 20; i++) [for (var k = i; k < n; k += 20) m],
    ];
    expect(Weak.trendOf(games(5, 20)), [(true, 'Mistakes: 5, before that 20.'), (true, 'Pieces left to be taken: 5, before that 20.')]);
    expect(Weak.trendOf(games(20, 5, 'o')), [(false, 'Mistakes: 20, before that 5.')]);
    expect(Weak.trendOf(games(10, 14)), isEmpty);
    expect(Weak.trendOf(games(0, 0)), isEmpty);
    expect(Weak.trendOf(games(5, 20).take(39).toList()), isEmpty);
  });

  group('where you left your line', () {
    final yours = [openingById('italian')!, openingById('sicilian')!];
    ({Opening opening, Drill drill, int at, String move})? of(String san, {bool white = true}) => leftLine(uciLine(san), white, yours);

    test('you did, and it says what the line plays', () {
      final x = of('e4 e5 Nf3 Nc6 Bc4 Bc5 Ng5 Nh6')!;
      expect((x.opening.id, x.at, x.move), ('italian', 6, 'c2c3'));
      final y = of('e4 c5 Nf3 d6 d4 cxd4 Nxd4 e5 Nb5 a6', white: false)!;
      expect((y.opening.id, y.at, y.move), ('sicilian', 7, 'g8f6'));
    });
    test('quiet when they left it, when another line goes that way, too early, or never', () {
      expect(of('e4 e5 Nf3 Nc6 Bc4 h6 d3'), null);
      expect(of('e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 cxd4'), null);
      expect(of('e4 e5 d4 exd4'), null);
      expect(of('d4 d5 c4 e6 Nc3 Nf6'), null);
      expect(of(openingById('italian')!.drills.first.san), null);
    });
  });

  group('what can be told about a mistake', () {
    MoveNote note(int ply, String best, List<String> pv, List<String> reply) => MoveNote(ply: ply, before: 80, after: 30, best: best, pv: pv, reply: reply);
    Pos after(String san) => uciLine(san).fold(Pos.start(), (Pos p, m) => p.play(m));

    test('a missed mate', () {
      final p = after('e4 e5 Qh5 Nc6 Bc4 Nf6');
      expect(marksOf(p, note(6, 'h5f7', ['h5f7'], ['g7g6']), 'a2a3'), 'ox');
    });
    test('a piece left to be taken, but not a trade', () {
      final p = after('e4 e5');
      expect(marksOf(p, note(2, 'g1f3', ['g1f3'], ['b7a6', 'b1c3']), 'f1a6'), 'oh');
      // Bxc6 dxc6: a bishop for a knight.
      final q = after('e4 e5 Nf3 Nc6 Bb5 a6');
      expect(marksOf(q, note(6, 'b5a4', ['b5a4'], ['d7c6', 'e1g1']), 'b5c6'), 'o');
    });
    test('a piece there to be taken', () {
      final p = after('e4 d5 exd5 Bg4');
      expect(marksOf(p, note(4, 'd1g4', ['d1g4', 'g8f6', 'g4a4'], ['g4f5']), 'f2f3'), 'oc');
    });
    test('the ending is an ending', () {
      expect(marksOf(Pos('4k3/8/4K3/4P3/8/8/8/8 w - - 0 1'), note(0, 'e6d6', ['e6d6'], []), 'e6f6'), 'e');
    });
  });

  test('the next step follows your games, once there are enough', () async {
    final s = await open({})..tell(900);
    GameRecord g(int i, List<String> marks) => GameRecord(
      id: 'b$i', at: today.subtract(Duration(days: i)), white: true, level: 0, moves: [], result: 'lost', opening: null, notes: [], from: 'file', marks: marks, onTime: i < 3);
    expect(s.rating, 900);
    expect((await open({})..tell(1500)).rating, 1500);
    final range = stages[s.stage];
    s.bring([for (var i = 0; i < 9; i++) g(i, ['ex'])]);
    expect([nextStep(s, range, Weak(s))!.id, Weak(s).words], [range.steps.first.id, <String>[]]);
    s.bring([for (var i = 9; i < 14; i++) g(i, ['ex', 'mh'])]);
    final w = Weak(s);
    expect(w.words, ['14 times you had a mate and missed it.', '5 times your move left a piece to be taken.', '3 of your 14 losses were on time.', 'Most mistakes came in the ending: 14 of 19.']);
    final next = nextStep(s, range, w)!;
    expect((next.helps, w.reason(next)), ('x', 'In your last 14 games, you missed a mate 14 times.'));
  });

  test('games looked at before 0.4.0 get their marks without the engine', () async {
    final s = await open({});
    const m = 'e2e4 e7e5 d1h5 b8c6 f1c4 g8f6 h5h4 f8e7';
    s.bring([
      GameRecord(id: 'b1', at: today, white: true, level: 0, moves: m.split(' '), result: 'lost', opening: null, from: 'file',
          notes: [MoveNote(ply: 6, before: 100, after: 50, best: 'h5f7', pv: ['h5f7'], reply: ['f8e7', 'h4g3'])]),
    ]);
    final k = LookThrough(() => throw StateError('not needed'), s);
    expect((k.waiting, k.left), (true, 0));
    await k.run();
    expect([k.waiting, k.stuck, s.brought.single.marks], [false, false, ['ox']]);
  });

  group('endings', () {
    Future<Game> play(Store s, Ending x, FakeEngine e) async {
      final g = Game(engine: e, store: s, white: x.white, level: 3, botPause: Duration.zero, from: x.fen, ending: x)..start();
      await settle();
      return g;
    }

    test('won without help counts; with a move taken back it doesn’t', () async {
      const x = Ending('t', 'Test', '7k/8/6K1/8/8/8/8/R7 w - - 0 1', '');
      for (final help in [false, true]) {
        final s = await open({}), g = await play(s, x, FakeEngine({}));
        expect(g.help, Help.off);
        if (help) {
          await g.play('a1b1');
          await settle();
          g.takeBack();
          await settle();
        }
        await g.play('a1a8');
        expect((g.result, g.passed, g.helped, s.plan['end/t']), ('won', true, help, help ? null : 1));
        expect(s.games, isEmpty, reason: 'an exercise is no game of yours');
        expect(s.current, isNull);
        g.dispose();
      }
    });

    test('a draw is held after twenty moves', () async {
      final x = endingById('hold')!, s = await open({}), g = await play(s, x, FakeEngine({}));
      for (var i = 0; i < 40 && !g.over; i++) {
        // Shuffle within reach; the fake engine calls everything level.
        final l = g.pos.legal.map((m) => m.uci).toList();
        await g.play(l[i % l.length]);
        await settle();
      }
      expect((g.result, g.passed), ('drawn', true), reason: '${g.how} ${g.moves}');
      g.dispose();
    });

    test('carries on as an ending', () async {
      final x = endingById('rooks')!, s = await open({}), g = await play(s, x, FakeEngine({}));
      await g.play('a1a4');
      await settle();
      expect((s.current!['e'], s.current!['f']), ('rooks', x.fen));
      g.dispose();
    });
  });
}
