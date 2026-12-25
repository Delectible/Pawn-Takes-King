import 'dart:math';

import 'repertoire.dart';
import 'rules.dart';
import 'store.dart';

enum Kind { puzzles, mine, lines, ends, clean }

/// One thing to do in a range, with a number to reach.
class ClimbStep {
  const ClimbStep(this.id, this.kind, this.need, this.title, this.why, {this.themes = const [], this.ends = const [], this.helps = ''});
  final String id, title, why;
  final Kind kind;
  final int need;

  /// Puzzle themes or kinds of ending; endings to play out.
  final List<String> themes, ends;

  /// The marks from your games it works on: see [marksOf].
  final String helps;
}

/// 200 points of rating, and what to work on there.
class Stage {
  const Stage(this.from, this.habit, this.steps);
  final int from;
  final String habit;
  final List<ClimbStep> steps;
  int get to => from == 0 ? 600 : from + 200;
  bool get last => from == stages.last.from;
  String get name => from == 0 ? 'Under 600' : last ? '$from and up' : '$from to $to';
}

ClimbStep _hang(int n) => ClimbStep('hang', Kind.puzzles, n, 'Take what’s free', 'Spot the piece nobody guards.', themes: const ['hangingPiece', 'removeTheDefender', 'trappedPiece'], helps: 'hc');
ClimbStep _mate(int k, int n) => ClimbStep('mate$k', Kind.puzzles, n, k == 3 ? 'Mate in three' : 'Mate in ${k == 1 ? 'one' : 'two'}', k == 1 ? 'Look at every check first.' : 'Start with the checks, then see where the king can go.', themes: k == 3 ? const ['mateIn3', 'exposedKing', 'kingsideAttack'] : ['mateIn$k'], helps: 'x');
ClimbStep _fork(int n) => ClimbStep('fork', Kind.puzzles, n, 'Forks', 'One piece, two targets.', themes: const ['fork'], helps: 'c');
ClimbStep _pins(int n) => ClimbStep('pins', Kind.puzzles, n, 'Pins and skewers', 'Two pieces on one line.', themes: const ['pin', 'skewer', 'discoveredAttack'], helps: 'c');
ClimbStep _lure(int n) => ClimbStep('lure', Kind.puzzles, n, 'Lure it away', 'Make the guard leave its post.', themes: const ['deflection', 'attraction', 'sacrifice', 'interference'], helps: 'c');
ClimbStep _defend(int n) => ClimbStep('defend', Kind.puzzles, n, 'Defend', 'Find the one move that holds.', themes: const ['defensiveMove'], helps: 'hm');
ClimbStep _quiet(int n) => ClimbStep('quiet', Kind.puzzles, n, 'Quiet moves', 'The strongest move isn’t always a check or a capture.', themes: const ['quietMove', 'intermezzo', 'zugzwang'], helps: 'm');
ClimbStep _rooks(int n) => ClimbStep('rookends', Kind.puzzles, n, 'Rook endings', 'Active rook, active king.', themes: const ['rookEndgame'], helps: 'e');
ClimbStep _pawns(int n) => ClimbStep('pawnends', Kind.puzzles, n, 'Pawn endings', 'Count the moves to the end of the board.', themes: const ['pawnEndgame', 'promotion', 'advancedPawn'], helps: 'e');
ClimbStep _mine(int n) => ClimbStep('mine', Kind.mine, n, 'Your own mistakes', 'Positions from your games. Find what you missed.', helps: 'omehxc');
ClimbStep _lines(int n) => ClimbStep('lines', Kind.lines, n, 'Know your openings', 'Lines you’ve played through without a miss.', helps: 'o');
ClimbStep _clean(int n) => ClimbStep('clean', Kind.clean, n, 'A game without a blunder', 'Finish it here, nothing taken back.', helps: 'h');
ClimbStep _ends(List<String> e) => ClimbStep('ends', Kind.ends, e.length, 'Endings to know', 'Play them out against best defence, without help.', ends: e, helps: 'e');

/// What tends to decide games in each range is a rule of thumb: what your own
/// games show comes first (see [nextStep]).
final stages = [
  Stage(0, 'Before you let go of a piece: can they take it?', [_hang(6), _mate(1, 12), _clean(2), _ends(const ['queen', 'rooks']), _lines(2)]),
  Stage(600, 'Every move, look at all checks and captures: yours, then theirs.', [_mate(1, 12), _hang(8), _fork(8), _mine(8), _clean(3), _ends(const ['queen', 'rooks', 'rook'])]),
  Stage(800, 'After their move, ask what it wants before you think about yours.', [_fork(12), _pins(8), _mate(2, 8), _mine(10), _ends(const ['rook', 'piece', 'pawn']), _lines(3), _clean(3)]),
  Stage(1000, 'When you see a good move, look for a better one.', [_pins(12), _mate(2, 12), _mine(10), _ends(const ['piece', 'pawn', 'hold']), _pawns(8), _lines(4), _clean(3)]),
  Stage(1200, 'Think a line through to its last capture, then count the pieces.', [_lure(10), _defend(8), _mine(12), _pawns(8), _rooks(8), _ends(const ['hold', 'outside']), _lines(6)]),
  Stage(1400, 'No threats on either side? Improve your worst piece.', [_mate(3, 10), _lure(12), _defend(10), _mine(12), _rooks(10), _ends(const ['outside', 'lucena', 'philidor']), _lines(6)]),
  Stage(1600, 'Before a trade, picture the ending it gives.', [_quiet(10), _defend(12), _mine(12), _rooks(12), _ends(const ['lucena', 'philidor', 'queenpawn']), _lines(8)]),
  Stage(1800, 'Look for their best answer as hard as for your own move.', [_quiet(12), _lure(14), _defend(14), _mine(15), _rooks(12), _pawns(12), _lines(10)]),
  Stage(2000, 'Your own mistakes teach you most now. Go over every loss.', [_quiet(14), _mate(3, 14), _defend(14), _mine(20), _rooks(14), _pawns(14), _lines(12)]),
];

int stageAt(int elo) => stages.lastIndexWhere((s) => elo >= s.from).clamp(0, stages.length - 1);

int doneIn(Store s, Stage g, ClimbStep x) => switch (x.kind) {
  Kind.lines => s.yours.expand((o) => o.drills.map((d) => '${o.id}/${d.name}')).where((k) => (s.drillBox[k] ?? 0) > 0).length,
  Kind.ends => x.ends.where((e) => (s.plan['end/$e'] ?? 0) > 0).length,
  _ => s.plan['${g.from}/${x.id}'] ?? 0,
};

/// How much of a range's plan is done, 0 to 1.
double shareOf(Store s, Stage g) => g.steps.fold(0.0, (a, x) => a + min(1, doneIn(s, g, x) / x.need)) / g.steps.length;

/// What to do next: the unfinished step that works on what your games show
/// most, or simply the first.
ClimbStep? nextStep(Store s, Stage g, Weak w) {
  final open = g.steps.where((x) => doneIn(s, g, x) < x.need).toList();
  if (open.isEmpty) return null;
  if (w.games < Weak.enough) return open.first;
  // Your own mistakes touch every mark: they'd always win on the sum.
  double pull(ClimbStep x) => x.helps.isEmpty ? 0 : x.helps.split('').fold(0.0, (a, m) => a + (w.marks[m] ?? 0)) / x.helps.length;
  return open.reduce((a, b) => pull(b) > pull(a) ? b : a);
}

/// What can be told for sure about a mistake. One letter for the phase (o, m,
/// e), then x: a mate was there, h: it left a piece to be taken, c: a piece
/// was there to be taken.
String marksOf(Pos p, MoveNote n, String played) {
  final out = StringBuffer(switch (p.phaseAt(p.ply)) { Phase.opening => 'o', Phase.middle => 'm', Phase.ending => 'e' });
  final you = p.whiteToMove;
  int ahead(Pos x) => x.material(white: you) - x.material(white: !you);
  // Material after the first capture, the answer and the next capture.
  (Pos, int) run(Pos from, List<String> line, int most) {
    var x = from, k = 0;
    for (final m in line.take(most)) {
      if (!x.isLegal(m)) break;
      x = x.play(m);
      k++;
    }
    return (x, k);
  }

  final (end, _) = run(p, n.pv, 8);
  if (end.isMate && end.whiteToMove != you) out.write('x');
  if (p.isLegal(played) && n.reply.isNotEmpty) {
    final after = p.play(played), r = after.move(n.reply.first);
    if (r != null && (worth[r.captured] ?? 0) >= 3 && ahead(p) - ahead(run(after, n.reply, 3).$1) >= 2) out.write('h');
  }
  final b = p.move(n.best);
  if (b != null && (worth[b.captured] ?? 0) >= 3 && ahead(run(p, n.pv, 3).$1) - ahead(p) >= 2) out.write('c');
  return out.toString();
}

/// What your last games from elsewhere show. Games played here count apart:
/// the paths help you there.
class Weak {
  Weak(Store s) {
    final all = s.brought.where((g) => g.looked && g.marks != null).take(60).toList();
    trend = trendOf([for (final g in all) g.marks!]);
    for (final g in all) {
      games++;
      if (g.result == 'lost') {
        lost++;
        if (g.onTime) lostOnTime++;
      }
      for (final m in g.marks!) {
        for (final c in m.split('')) {
          marks[c] = (marks[c] ?? 0) + 1;
        }
        mistakes++;
      }
    }
  }
  static const enough = 10;
  int games = 0, lost = 0, lostOnTime = 0, mistakes = 0;
  final marks = <String, int>{};

  /// What changed, better or worse, from the 20 games before to the last 20.
  late final List<(bool, String)> trend;

  /// [marks] by game, newest first. Only a change too big to be luck is said:
  /// twice what chance alone would swing.
  static List<(bool, String)> trendOf(List<List<String>> marks) {
    if (marks.length < 40) return const [];
    int count(int from, bool Function(String) f) => marks.skip(from).take(20).expand((m) => m).where(f).length;
    return [
      for (final (what, f) in <(String, bool Function(String))>[
        ('Mistakes', (_) => true),
        ('Pieces left to be taken', (m) => m.contains('h')),
        ('Missed mates', (m) => m.contains('x')),
        ('Pieces you could have won', (m) => m.contains('c')),
      ])
        if ((count(0, f), count(20, f)) case (final now, final then) when (now - then) * (now - then) >= 4 * (now + then) && now != then)
          (now < then, '$what: $now, before that $then.'),
    ];
  }

  /// Why [x] comes first: the thing it works on that happened most.
  String? reason(ClimbStep x) {
    if (games < enough) return null;
    final top = x.helps.split('').where((m) => (marks[m] ?? 0) > 1).fold<String?>(null, (a, m) => a == null || marks[m]! > marks[a]! ? m : a);
    return switch (top) {
      'h' => 'In your last $games games, your move left a piece to be taken ${marks['h']} times.',
      'x' => 'In your last $games games, you missed a mate ${marks['x']} times.',
      'c' => 'In your last $games games, you could win a piece ${marks['c']} times and didn’t.',
      'o' || 'm' || 'e' => '${marks[top]} of your last $mistakes mistakes came in ${top == 'o' ? 'the opening' : top == 'm' ? 'the middlegame' : 'the ending'}.',
      _ => null,
    };
  }

  /// Plain sentences, what happened most often first.
  List<String> get words {
    if (games < enough) return const [];
    String n(int k) => k == 1 ? 'Once' : k == 2 ? 'Twice' : '$k times';
    final all = <(int, String)>[
      if (marks['h'] case final k?) (k, '${n(k)} your move left a piece to be taken.'),
      if (marks['x'] case final k?) (k, '${n(k)} you had a mate and missed it.'),
      if (marks['c'] case final k?) (k, '${n(k)} you could win a piece and didn’t.'),
      if (lostOnTime > 0) (lostOnTime, '$lostOnTime of your $lost losses ${lostOnTime == 1 ? 'was' : 'were'} on time.'),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final where = [('o', 'the opening'), ('m', 'the middlegame'), ('e', 'the ending')]..sort((a, b) => (marks[b.$1] ?? 0).compareTo(marks[a.$1] ?? 0));
    return [
      for (final a in all) a.$2,
      if (mistakes > 0) 'Most mistakes came in ${where.first.$2}: ${marks[where.first.$1]} of $mistakes.',
    ];
  }
}

/// The opening you score worst with, among those you've played often.
Opening? hardest(Store s) {
  Opening? out;
  var low = .4;
  for (final o in openings) {
    final n = s.playedCount(o);
    if (n < 8) continue;
    final r = s.wonWith(o) / n;
    if (r < low) {
      low = r;
      out = o;
    }
  }
  return out;
}
