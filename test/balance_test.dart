import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/balance.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/rules.dart';

void main() {
  List<String> kinds(String fen) => [for (final f in factsOf(Pos(fen), you: true)) '${f.kind}${f.white ? '+' : '-'}'];
  String text(String fen, String kind, {bool you = true}) => factsOf(Pos(fen), you: you).firstWhere((f) => f.kind == kind).text;

  test('nothing to say at the start', () => expect(factsOf(Pos.start(), you: true), isEmpty));

  test('material, once equal pieces are crossed off', () {
    const up = '4k3/pp6/8/8/8/8/PPPP4/1N2K3 w - - 0 30', swap = '3rk3/8/8/8/8/8/8/2B1KN2 w - - 0 30';
    expect(text(up, 'material'), 'You have a knight and two pawns more.');
    expect(text(up, 'material', you: false), 'They have a knight and two pawns more.');
    expect(text(swap, 'material'), 'You have a bishop and a knight for a rook.');
  });

  test('a king that can’t castle is stuck, one that can isn’t', () {
    expect(kinds('rnbq1bnr/ppppkppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQ - 2 3'), contains('middle+'));
    expect(kinds('rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2'), isNot(contains('middle+')));
    expect(kinds('4k3/8/8/8/8/8/8/3QK3 w - - 0 40'), isNot(contains('middle+')), reason: 'an ending');
  });

  test('a file is only open without pawns and rivals', () {
    expect(kinds('4k3/ppp2ppp/8/8/8/8/PPP2PPP/3RK3 w - - 0 30'), contains('file+'));
    expect(kinds('3rk3/ppp2ppp/8/8/8/8/PPP2PPP/3RK3 w - - 0 30'), isNot(contains('file+')));
    expect(kinds('4k3/pppp1ppp/8/8/8/8/PPP2PPP/3RK3 w - - 0 30'), isNot(contains('file+')));
  });

  test('a lone pawn is a target only when something aims at it', () {
    expect(kinds('4k3/pp3ppp/8/3p4/8/8/PPP2PPP/3RK3 w - - 0 30'), contains('alone+'));
    expect(kinds('4k3/pp3ppp/8/3p4/8/8/PPP2PPP/4KR2 w - - 0 30'), isNot(contains('alone+')));
    expect(kinds('4k3/ppp2ppp/8/3p4/8/8/PPP2PPP/3RK3 w - - 0 30'), isNot(contains('alone+')), reason: 'the c-pawn guards it');
  });

  test('what speaks for the better side comes first', () {
    const fen = 'r3k3/ppp2ppp/8/8/8/8/PPP2PPP/3RK1N1 w q - 0 30';
    expect(reasons(Pos(fen), 90, you: true).first.white, true);
    expect(reasons(Pos(fen), 90, you: false).every((f) => f.white), true, reason: 'black has nothing here');
  });

  group('where to look', () {
    final p = uciLine('e4 e5 Qh5 Nc6 Bc4 Nf6').fold(Pos.start(), (Pos p, m) => p.play(m));
    const mate = Line(cp: 10000, mate: 1, pv: ['h5f7'], depth: 9);

    test('your mate, and nothing for them', () {
      final i = Insight(p, true, 100, mate, const Line(cp: -900, pv: ['a7a6'], depth: 9));
      expect((i.attack!.title, i.attack!.text, i.attack!.moves.single), ('Attack', 'Qxf7#. Checkmate.', 'h5f7'));
      expect((i.defend, i.decides), (null, 'Qxf7#'));
      expect(i.facts, isEmpty, reason: 'mate is the reason, not more room');
    });
    test('the same mate, seen by the one who has to stop it', () {
      final q = p.otherSide, i = Insight(q, false, 40, const Line(cp: -80, pv: ['f6h5'], depth: 9), mate);
      expect(i.defend!.text, 'They threaten Qxf7#. Checkmate.');
      expect(i.attack!.text, startsWith('Nxh5.'));
    });
    test('their moves are told as theirs', () {
      final q = uciLine('e4 e5 Nf3 Nc6 Bb5 a6').fold(Pos.start(), (Pos p, m) => p.play(m));
      final i = Insight(q, false, 50, const Line(cp: 0, pv: ['b5c6', 'd7c6'], depth: 9), null);
      expect(i.defend!.text, contains('their bishop for your knight'));
    });
    test('a good move isn’t called a threat', () {
      final q = Pos.start().play('e2e4'), i = Insight(q, true, 53, const Line(cp: -30, pv: ['e7e5'], depth: 9), const Line(cp: 90, pv: ['g1f3'], depth: 9));
      expect((i.attack!.title, i.attack!.text), ('Your idea', 'You’d like to play Nf3. Brings out the knight to eye d4 and e5.'));
      expect(i.defend!.text, startsWith('They want e5.'));
    });
    test('a wing needs two moves into the other half', () {
      final s = Pos.start();
      expect(wingOf(s, uciLine('e4 e5 Qh5 Nc6 Bc4 Nf6 Qxf7')), 'kingside');
      expect(wingOf(s, uciLine('e4 e5 Nf3 Nc6 Bb5')), null);
    });
  });
}
