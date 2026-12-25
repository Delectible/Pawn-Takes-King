import 'package:flutter/services.dart';

import 'book.dart';
import 'repertoire.dart';
import 'rules.dart';
import 'store.dart';

/// A Lichess puzzle. [moves] starts with the other side's move.
class PackPuzzle {
  PackPuzzle(this.id, this.fen, this.moves, this.rating, this.phase, this.end, this.theme, this.openings);
  final String id, fen, end, theme;
  final List<String> moves, openings;
  final int rating;
  final Phase phase;
}

class Pack {
  Pack._();
  factory Pack.parse(String text) {
    final k = Pack._();
    text.split('\n').forEach(k._add);
    return k;
  }
  void _add(String l) {
    final p = l.split('|');
    if (p.length != 8) return;
    all.add(PackPuzzle(p[0], p[1], p[2].split(' '), int.parse(p[3]),
        const {'o': Phase.opening, 'm': Phase.middle, 'e': Phase.ending}[p[4]]!, p[5], p[6],
        p[7].isEmpty ? const [] : p[7].split(',')));
  }
  final all = <PackPuzzle>[];

  static Pack? _ready;
  static Future<Pack>? _it;
  static Future<Pack> load() async => _ready ?? await (_it ??= () async {
    try {
      final k = Pack._();
      await inSlices((await rootBundle.loadString('assets/data/puzzles.txt')).split('\n'), k._add);
      return _ready = k;
    } catch (_) {
      _it = null;
      rethrow;
    }
  }());

  /// [count] puzzles near your level, not seen lately, climbing gently.
  List<PackPuzzle> pick(Store s, {Opening? opening, Phase? phase, List<String>? themes, int count = 8}) {
    List<PackPuzzle> near(Iterable<PackPuzzle> from) {
      final list = from.where((p) => !s.seen.contains(p.id)).toList()
        ..sort((a, b) => (a.rating - s.rating).abs().compareTo((b.rating - s.rating).abs()));
      return list.take(count * 3).toList()..shuffle();
    }

    final pool = all.where((p) => (phase == null || p.phase == phase) && (themes == null || themes.contains(p.theme) || themes.contains(p.end)));
    if (opening != null) {
      final own = near(pool.where((p) => p.openings.contains(opening.id))).take(count).toList();
      // Few endings carry an opening's name: fill up with the kinds its
      // pawn structures tend to give.
      if (phase == Phase.ending && own.length < count) {
        final more = near(pool.where((p) => opening.endThemes.contains(p.end) && !own.contains(p)));
        own.addAll(more.take(count - own.length));
      }
      return own..sort((a, b) => a.rating.compareTo(b.rating));
    }
    return near(pool).take(count).toList()..sort((a, b) => a.rating.compareTo(b.rating));
  }
}

String themeWords(String t) {
  const words = {
    'mateIn1': 'Mate in one', 'mateIn2': 'Mate in two', 'mateIn3': 'Mate in three', 'backRankMate': 'Back-rank mate',
    'removeTheDefender': 'Remove the defender', 'attackingF2F7': 'Attack on f2 or f7', 'crushing': 'Winning blow',
    'advantage': 'Gain an advantage', 'equality': 'Save the game', 'intermezzo': 'In-between move',
  };
  if (words[t] case final w?) return w;
  final s = t.replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}');
  return s.isEmpty ? 'Tactic' : s[0].toUpperCase() + s.substring(1);
}
