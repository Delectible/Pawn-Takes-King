// How strong are the levels next to each other? Quick games between two ways
// of choosing a move, from common openings, both colours:
//   LEVELS="0 1" SECONDS=100 flutter test tool/calibrate_test.dart
// "0 1": Casual's share of the points against Beginner. "1p 1": the way of
// choosing up to 0.6 (p for plain) against today's, at one level. "2150" is
// Improver with looseness 150; MS is how long Club and up think. Engines
// beating engines isn't strength against people: it only shows the steps.
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/human.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/features/play/game.dart';

final r = Random(int.parse(Platform.environment['SEED'] ?? '7'));

String plain(List<Line> found, double looseness) {
  final w = [for (final l in found) exp(-(found.first.cp - l.cp).clamp(0, 5000) / looseness)];
  var roll = r.nextDouble() * w.fold(0.0, (a, b) => a + b);
  for (final (i, l) in found.indexed) {
    if ((roll -= w[i]) <= 0) return l.move;
  }
  return found.first.move;
}

Future<String?> move(Engine e, String who, Pos p, Mv? last) async {
  final l = levels[int.parse(who[0])];
  if (l.looseness == null) return e.moveAs(p.fen, elo: l.elo, ms: int.parse(Platform.environment['MS'] ?? '60'));
  final found = await e.analyse(p.fen, depth: l.depth, lines: 12), loose = who.length > 2 ? double.parse(who.substring(1)) : l.looseness!;
  return who.endsWith('p') ? plain(found, l.looseness!) : pickLikePerson(p, found, loose, r, last: last);
}

void main() {
  final who = Platform.environment['LEVELS']!.split(' '), limit = Duration(seconds: int.parse(Platform.environment['SECONDS'] ?? '100'));
  test('$who', () async {
    final end = DateTime.now().add(limit), lines = [for (final o in openings) for (final d in o.drills) d.moves];
    final e = UciEngine(), scores = <double>[];
    while (DateTime.now().isBefore(end)) {
      final line = lines[(scores.length ~/ 2 * 7) % lines.length].take(6).toList(), first = scores.length.isEven;
      var p = Pos.start();
      Mv? last;
      final seen = <String, int>{};
      for (final m in line) {
        (last, p) = (p.move(m), p.play(m));
      }
      double? white;
      for (var i = 0; i < 160 && white == null; i++) {
        final m = await move(e, who[p.whiteToMove == first ? 0 : 1], p, last);
        if (m == null) break;
        (last, p) = (p.move(m), p.play(m));
        if (p.isMate) {
          white = p.whiteToMove ? 0 : 1;
        } else if (p.isOver || (seen[p.key] = (seen[p.key] ?? 0) + 1) > 2) {
          white = .5;
        } else if (i > 60 && i.isEven) {
          // Long decided: no need to see the mate.
          final d = p.material(white: true) - p.material(white: false);
          if (d.abs() >= 12) white = d > 0 ? 1 : 0;
        }
      }
      scores.add(first ? 1 - (white ?? .5) : white ?? .5);
    }
    e.close();
    final n = scores.length, s = scores.fold(0.0, (a, b) => a + b) / n;
    // ignore: avoid_print
    print('RESULT ${who[1]} against ${who[0]}: ${(s * 100).round()}% of $n games, give or take ${(100 * sqrt(s * (1 - s) / n)).round()}');
  }, timeout: const Timeout(Duration(minutes: 15)));
}
