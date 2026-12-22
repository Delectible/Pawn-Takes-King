// Builds assets/data/openings.txt from the lichess-org/chess-openings TSVs:
//   OPENINGS_DIR=/path/to/tsvs flutter test tool/build_book_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/rules.dart';

void main() {
  test('build the openings list', () {
    final dir = Platform.environment['OPENINGS_DIR']!, out = <String>[];
    for (final f in 'abcde'.split('')) {
      for (final l in File('$dir/$f.tsv').readAsLinesSync().skip(1)) {
        final p = l.split('\t');
        final san = p[2].replaceAll(RegExp(r'\d+\.+\s*'), '');
        final moves = uciLine(san);
        final end = moves.fold(Pos.start(), (a, m) => a.play(m));
        out.add('${end.key}|${p[1]}|${moves.join(' ')}');
      }
    }
    File('assets/data/openings.txt').writeAsStringSync(out.join('\n'));
    expect(out.length, greaterThan(3000));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
