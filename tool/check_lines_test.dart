// Is every move we teach sound? Stockfish checks the trained side's moves:
//   flutter test tool/check_lines_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/judge.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';

void main() {
  // Four engines side by side: the whole repertoire in about a minute.
  for (var part = 0; part < 4; part++) {
    test('lines, part $part', () async {
      final e = UciEngine(), bad = <String>[];
      for (var i = part; i < openings.length; i += 4) {
        final o = openings[i];
        for (final d in o.drills) {
          var p = Pos.start();
          for (final m in d.moves) {
            if (p.whiteToMove == o.white) {
              final best = (await e.analyse(p.fen, depth: 13)).first;
              final next = (await e.analyse(p.play(m).fen, depth: 12)).first;
              final drop = winChance(best.cp) - winChance(-next.cp);
              if (drop > 6) {
                bad.add('${o.name} / ${d.name}: ${p.san(m)} costs ${drop.toStringAsFixed(1)} (best ${p.san(best.move)})');
              }
            }
            p = p.play(m);
          }
        }
      }
      e.close();
      expect(bad, isEmpty, reason: bad.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 8)));
  }
}
