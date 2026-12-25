import 'engine.dart';
import 'judge.dart';
import 'rules.dart';

/// Something on the board that favours one side: counted, never guessed. Only
/// kinds that go with better chances: tool/check_reasons_test.dart.
class Fact {
  const Fact(this.kind, this.white, this.text, this.weight, [this.squares = const {}]);
  final String kind, text;

  /// The side it's good for.
  final bool white;

  /// How much it tends to matter, to choose what's said first.
  final double weight;

  /// Where to look.
  final Set<String> squares;
}

const _many = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight'];
String _count(String p, int n) => n == 1 ? 'a ${pieceName[p]}' : '${_many[n]} ${pieceName[p]}s';
String _join(List<String> w) => w.length < 2 ? w.join() : '${w.take(w.length - 1).join(', ')} and ${w.last}';

/// What each side has going for it, told to the player of [you] (white or not).
List<Fact> factsOf(Pos p, {required bool you}) {
  final out = <Fact>[], ending = p.phaseAt(99) == Phase.ending;
  String who(bool w) => w == you ? 'You' : 'They';
  String whose(bool w) => w == you ? 'your' : 'their';
  String cap(String s) => s[0].toUpperCase() + s.substring(1);
  Iterable<String> has(String t, bool w) => p.pieces.entries.where((e) => e.value == (t, w)).map((e) => e.key);

  // Pieces, once equal ones are crossed off.
  final up = {for (final t in const ['q', 'r', 'b', 'n', 'p']) t: has(t, true).length - has(t, false).length};
  final net = p.material(white: true) - p.material(white: false);
  if (net != 0) {
    final w = net > 0, s = w ? 1 : -1;
    final more = [for (final e in up.entries) if (e.value * s > 0) _count(e.key, e.value.abs())];
    final less = [for (final e in up.entries) if (e.value * s < 0) _count(e.key, e.value.abs())];
    out.add(Fact('material', w, less.isEmpty ? '${who(w)} have ${_join(more)} more.' : '${who(w)} have ${_join(more)} for ${_join(less)}.', 1 + net.abs() * 1.0));
  }

  for (final w in const [true, false]) {
    final o = !w;

    // Kings, while the queens are on.
    final king = has('k', o).first, kf = fileOf(king), kr = rankOf(king);
    if (!ending && has('q', w).isNotEmpty) {
      final rights = p.fen.split(' ')[2], castle = rights.contains(o ? RegExp('[KQ]') : RegExp('[kq]'));
      if (kf >= 3 && kf <= 4 && !castle) out.add(Fact('middle', w, '${cap(whose(o))} king is stuck in the middle: it can’t castle any more.', 1.1, {king}));
      final ring = [for (final s in squares) if (s != king && (fileOf(s) - kf).abs() <= 1 && (rankOf(s) - kr).abs() <= 1) s];
      final aim = {for (final s in ring) for (final a in p.attackers(s, byWhite: w)) if (!const {'p', 'k'}.contains(p.at(a)!.$1)) a};
      if (aim.length >= 3) out.add(Fact('aim', w, '${cap(_many[aim.length.clamp(0, 8)])} of ${whose(w)} pieces reach the squares around ${whose(o)} king.', .4 + aim.length * .25, {king, ...aim}));
    }

    // Knights and bishops still at home.
    if (p.phaseAt(p.ply) == Phase.opening || p.ply < 30) {
      Set<String> sleepers(bool c) => {
        for (final (t, s) in const [('n', 'b'), ('b', 'c'), ('b', 'f'), ('n', 'g')]) if (p.at('$s${c ? 1 : 8}') == (t, c)) '$s${c ? 1 : 8}',
      };
      final mine = sleepers(w), theirs = sleepers(o), d = theirs.length - mine.length;
      if (d >= 2) {
        out.add(Fact('out', w, '${cap(whose(o))} knights and bishops are slower: ${_many[theirs.length]} still at home, ${mine.isEmpty ? 'none' : _many[mine.length]} of ${whose(w)}s.', .35 + d * .25, theirs));
      }
    }

    // Rooks with a file to themselves.
    for (var f = 0; f < 8; f++) {
      final on = {for (var r = 0; r < 8; r++) if (p.at(sq(f, r)) case final x?) sq(f, r): x};
      final r = on.entries.where((e) => e.value == ('r', w)).map((e) => e.key);
      if (r.isEmpty || on.values.any((x) => x.$1 == 'p' || x.$2 == o && 'rq'.contains(x.$1))) continue;
      out.add(Fact('file', w, '${who(w)} have the open ${'abcdefgh'[f]}-file.', .5, {for (var r = 0; r < 8; r++) sq(f, r)}));
      break;
    }

    // Pawns nobody can guard with a pawn, in reach of a rook.
    final alone = has('p', o).where((s) {
      final f = fileOf(s);
      return !passed(p, s, o) && !has('p', o).any((x) => (fileOf(x) - f).abs() == 1) && !has('p', w).any((x) => fileOf(x) == f) && p.attackers(s, byWhite: w).isNotEmpty;
    });
    if (alone.isNotEmpty) out.add(Fact('alone', w, '${cap(whose(o))} pawn on ${alone.first} is a target: no other pawn can guard it.', .45, {alone.first}));

    // Room to move.
    if (!p.isCheck) {
      final a = (p.whiteToMove == w ? p : p.otherSide).legal.length, b = (p.whiteToMove == o ? p : p.otherSide).legal.length;
      if (!ending && a - b >= 12 && a >= b * 1.5) out.add(Fact('room', w, '${who(w)} have more room: $a possible moves, ${w == you ? 'they' : 'you'} have $b.', .3 + (a - b) * .03));
    }
  }
  return out..sort((a, b) => b.weight.compareTo(a.weight));
}

/// What to say for a winning [chance] of the player of [you]: what speaks for
/// the side that's better first, then the best of the other's.
List<Fact> reasons(Pos p, double chance, {required bool you}) {
  final all = factsOf(p, you: you);
  final mine = all.where((f) => f.white == you), theirs = all.where((f) => f.white != you);
  if (chance > 44 && chance < 56) return [...mine.take(2), ...theirs.take(2)];
  return chance >= 56 ? [...mine.take(3), ...theirs.take(1)] : [...theirs.take(3), ...mine.take(1)];
}

/// Where [line] plays: the side of the board, when at least two of the mover's
/// next moves go to the other half there.
String? wingOf(Pos p, List<String> line) {
  final w = p.whiteToMove, n = <String, int>{};
  var x = p;
  for (final (i, m) in line.take(7).indexed) {
    if (!x.isLegal(m)) break;
    final to = m.substring(2, 4), f = fileOf(to);
    if (i.isEven && (w ? rankOf(to) >= 4 : rankOf(to) <= 3)) {
      final k = f <= 2 ? 'queenside' : f >= 5 ? 'kingside' : 'centre';
      n[k] = (n[k] ?? 0) + 1;
    }
    x = x.play(m);
  }
  return n.entries.where((e) => e.value >= 2).fold<MapEntry<String, int>?>(null, (a, e) => a == null || e.value > a.value ? e : a)?.key;
}

/// Somewhere to act: what to do there, and the moves to draw.
class Spot {
  const Spot(this.title, this.text, this.moves);
  final String title, text;
  final List<String> moves;
}

/// What the engine saw in one position, for the player of [you].
class Insight {
  Insight(this.pos, this.you, this.chance, this.best, this.other);
  final Pos pos;
  final bool you;

  /// Your winning chance.
  final double chance;

  /// Best play for the side to move, and for the other if it could move now.
  final Line? best, other;

  bool get _yours => pos.whiteToMove == you;
  late final GamePath? _now = best == null || !pos.isLegal(best!.move) ? null : explain(pos, best!);

  /// The next move, when it mates or wins something for the side that's
  /// better: that decides more than anything that stands on the board.
  late final String? decides = _now != null && const {Aim.mate, Aim.win}.contains(_now.aim) && (_yours ? chance >= 56 : chance <= 44) ? _now.san : null;

  /// Next to a mate, room and open files are no reason.
  late final List<Fact> facts = decides != null && _now!.aim == Aim.mate ? const [] : reasons(pos, chance, you: you);

  late final GamePath? _threat = other == null ? null : threatIn(pos.otherSide, [other!], _yours ? 100 - chance : chance);

  late final Spot? attack = _yours ? _best : _threatened;
  late final Spot? defend = _yours ? _threatened : _best;

  static const _acts = {Aim.mate, Aim.win, Aim.attack};
  List<String> _own(Pos p, Line l) {
    var x = p;
    final out = <String>[];
    for (final (i, m) in l.pv.take(3).indexed) {
      if (!x.isLegal(m)) break;
      if (i.isEven) out.add(m);
      x = x.play(m);
    }
    return out;
  }

  Spot? get _best {
    final e = _now;
    if (e == null) return null;
    final wing = wingOf(pos, best!.pv), acts = wing != null || _acts.contains(e.aim);
    final where = wing == null ? '' : wing == 'centre' ? ' in the centre' : ' on the $wing';
    if (_yours) return Spot(acts ? 'Attack$where' : 'Your best move', '${e.san}. ${e.why}', _own(pos, best!));
    // Said of us in [explain]: turned round when it's their move.
    final why = e.why
        .replaceFirstMapped(RegExp(r': your (\w+) for the '), (m) => ': their ${m[1]} for your ')
        .replaceFirst('Checks the king, so they must answer it.', 'Checks your king.');
    return Spot(acts ? 'Defend$where' : 'Their best move', 'They want ${e.san}. $why', _own(pos, best!));
  }

  Spot? get _threatened {
    // Without a threat there's still something you'd like to do.
    final p = pos.otherSide;
    final e = _threat ?? (!_yours && other != null && p.isLegal(other!.move) ? explain(p, other!) : null);
    if (e == null) return null;
    if (_threat == null || !_acts.contains(e.aim)) {
      return Spot(_yours ? 'Their idea' : 'Your idea', '${_yours ? 'They’d' : 'You’d'} like to play ${e.san}. ${e.why}', _own(p, e.line));
    }
    final wing = wingOf(p, e.line.pv);
    final where = wing == null ? '' : wing == 'centre' ? ' in the centre' : ' on the $wing';
    return Spot('${_yours ? 'Defend' : 'Attack'}$where', '${_yours ? 'They threaten' : 'You threaten'} ${e.san}. ${e.why}', _own(p, e.line));
  }
}
