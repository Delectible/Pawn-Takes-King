// Is every ending taught what we say it is? Stockfish looks at each start:
//   flutter test tool/check_endings_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/endings.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/rules.dart';

void main() => test('endings', () async {
  final e = UciEngine(), bad = <String>[];
  for (final x in endings) {
    final p = Pos(x.fen), l = (await e.analyse(x.fen, ms: 4000)).first;
    final cp = p.whiteToMove == x.white ? l.cp : -l.cp;
    // ignore: avoid_print
    print('${x.id.padRight(10)} $cp ${l.mate ?? ''} depth ${l.depth} ${p.san(l.move)}');
    if (x.win ? cp < 400 : cp < -90) bad.add('${x.id}: $cp');
  }
  e.close();
  expect(bad, isEmpty);
}, timeout: const Timeout(Duration(minutes: 2)));
