// Do the reasons we give go with who is really better? Positions from real
// games, one move before a mistake; for each kind of reason, how often the
// side it speaks for has the better chances when the pieces are equal:
//   flutter test tool/check_reasons_test.dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/balance.dart';
import 'package:pawn_takes_king/core/engine.dart';
import 'package:pawn_takes_king/core/judge.dart';
import 'package:pawn_takes_king/core/puzzles.dart';
import 'package:pawn_takes_king/core/rules.dart';

void main() {
  final got = <String, List<double>>{};
  test('reasons', () async {
    final all = Pack.parse(await File('assets/data/puzzles.txt').readAsString()).all;
    final end = DateTime.now().add(const Duration(seconds: 55));
    // Three engines side by side.
    await Future.wait([for (var part = 0; part < 3; part++) () async {
      final e = UciEngine();
      for (var i = part; i < all.length && DateTime.now().isBefore(end); i += 3) {
        final p = Pos(all[(i * 1009) % all.length].fen);
        final facts = factsOf(p, you: true);
        final net = p.material(white: true) - p.material(white: false);
        final l = (await e.analyse(p.fen, depth: 11)).first;
        final white = p.whiteToMove ? winChance(l.cp) : 100 - winChance(l.cp);
        // One fact of a kind for one side only.
        for (final k in {for (final f in facts) f.kind}) {
          final of = facts.where((f) => f.kind == k).toList();
          if (of.any((f) => f.white != of.first.white) || net != 0 && k != 'material') continue;
          (got[k] ??= []).add(of.first.white ? white : 100 - white);
        }
      }
      e.close();
    }()]);
    final bad = <String>[];
    for (final MapEntry(key: k, value: v) in got.entries) {
      final mean = v.reduce((a, b) => a + b) / v.length, better = v.where((x) => x > 50).length * 100 ~/ v.length;
      // ignore: avoid_print
      print('${k.padRight(9)} ${'${v.length}'.padLeft(5)} positions, mean chance ${mean.toStringAsFixed(1)}, better side $better%');
      if (v.length >= 40 && mean < 53) bad.add(k);
    }
    expect(bad, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
