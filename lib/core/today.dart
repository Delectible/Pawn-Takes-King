import 'puzzles.dart';
import 'repertoire.dart';
import 'rules.dart';
import 'store.dart';

/// Today's training: what's due first, then puzzles from the phase you miss
/// most. About ten things.
class Today {
  Today(this.s) {
    mistakes = s.due.take(5).toList();
    lines = [
      for (final o in s.yours)
        for (final d in o.drills)
          if (s.drillIsDue('${o.id}/${d.name}')) (o, d),
    ].take(2).toList();
    puzzles = 10 - mistakes.length - lines.length;
  }
  final Store s;
  late final List<MyPuzzle> mistakes;
  late final List<(Opening, Drill)> lines;
  late final int puzzles;

  List<PackPuzzle> pick(Pack p) {
    final w = s.weakest;
    if (w == null) return p.pick(s, count: puzzles);
    // Mostly the weak phase, and some of everything.
    final own = p.pick(s, phase: w, count: (puzzles * .6).ceil());
    final rest = p.pick(s, count: puzzles).where((x) => !own.contains(x)).take(puzzles - own.length);
    return [...own, ...rest];
  }

  /// "3 of your mistakes, 2 opening lines and 5 puzzles, mostly endings".
  String get words {
    final p = [
      if (mistakes.isNotEmpty) mistakes.length == 1 ? '1 of your mistakes' : '${mistakes.length} of your mistakes',
      if (lines.isNotEmpty) lines.length == 1 ? '1 opening line' : '${lines.length} opening lines',
      '$puzzles puzzles',
    ];
    final w = switch (s.weakest) { Phase.opening => ', mostly openings', Phase.middle => ', mostly middlegames', Phase.ending => ', mostly endings', null => '' };
    return '${p.length == 1 ? p.first : '${p.take(p.length - 1).join(', ')} and ${p.last}'}$w.';
  }
}
