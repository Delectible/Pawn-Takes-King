import 'dart:math';

import 'ends.dart';
import 'engine.dart';
import 'rules.dart';

/// Chance of winning, 0 to 100, from centipawns (Lichess's published curve).
double winChance(int cp) => 50 + 50 * (2 / (1 + exp(-0.00368208 * cp.clamp(-2000, 2000))) - 1);

enum Verdict {
  best('Best move'),
  good('Good move'),
  slip('Slip'),
  mistake('Mistake'),
  blunder('Blunder');

  const Verdict(this.label);
  final String label;
  bool get isBad => index >= mistake.index;

  /// From the drop in winning chances the move cost.
  static Verdict of(double drop) => switch (drop) {
    < 2 => best,
    < 6 => good,
    < 12 => slip,
    < 22 => mistake,
    _ => blunder,
  };
}

String standing(int cp, int? mate) {
  if (mate != null) return mate > 0 ? 'Mate in $mate' : 'Mated in ${-mate}';
  return switch (cp) {
    > 500 => 'Winning',
    > 200 => 'Clearly better',
    > 60 => 'Better',
    >= -60 => 'Even',
    >= -200 => 'Worse',
    >= -500 => 'Clearly worse',
    _ => 'Losing',
  };
}

String score(int cp, int? mate) {
  if (mate != null) return mate > 0 ? 'M$mate' : '-M${-mate}';
  final t = (cp.abs() / 100).toStringAsFixed(1);
  return t == '0.0' ? t : '${cp > 0 ? '+' : '-'}$t';
}

/// A way forward worth showing: the engine's line, and what it's for.
class GamePath {
  GamePath(this.line, this.san, this.aim, this.why, this.plan, {this.trap = false});
  final Line line;

  /// The first move, as written.
  final String san;
  final Aim aim;

  /// One short sentence: only things checked on the board.
  final String why;

  /// Our next own moves on this path, as written.
  final List<String> plan;

  /// The one that only looks good ("One of these is a trap").
  final bool trap;

  /// The board a few moves on, and what's different there. Null when the line
  /// never gets calm or nothing much changes.
  ({Pos pos, List<String> facts})? endFrom(Pos from) => _end ??= switch (endOf(from, line.pv)) {
    final p? => (pos: p, facts: changes(from, p, you: from.whiteToMove).take(2).toList()),
    null => null,
  };
  ({Pos pos, List<String> facts})? _end;
}

enum Aim { mate, win, attack, trade, safety, develop, centre, push, improve }

/// Centipawns behind a winning chance: [winChance] backwards.
int cpOf(double chance) => (log(100 / chance.clamp(.1, 99.9) - 1) / -0.00368208).round();

/// What's wrong with a move: their answer [reply] to it, from the position
/// [after] the move, in which you're left with [chance]. Null when there's
/// too little to show.
({String san, String why})? punishment(Pos after, List<String> reply, double chance) {
  if (reply.isEmpty || !after.isLegal(reply.first)) return null;
  final e = explain(after, Line(cp: cpOf(100 - chance), pv: reply, depth: 0));
  var p = after, n = 0;
  for (final u in reply) {
    if (!p.isLegal(u)) break;
    p = p.play(u);
    n++;
  }
  if (e.aim != Aim.mate && n < 2) return null;
  final mated = p.isMate && p.whiteToMove != after.whiteToMove;
  return (san: e.san, why: mated && n > 1 ? 'It ends in checkmate.' : e.why);
}

/// What they'd do if it were their turn, when that's worth knowing: null
/// means nothing urgent. [now] is their winning chance as things stand.
GamePath? threatIn(Pos theirs, List<Line> lines, double now) {
  final best = lines.where((l) => l.pv.isNotEmpty && theirs.isLegal(l.move)).firstOrNull;
  if (best == null) return null;
  final e = explain(theirs, best);
  final gain = winChance(best.cp) - now;
  return e.aim == Aim.mate || gain >= 12 || (e.aim == Aim.win && gain >= 6) ? e : null;
}

/// A move that looks good and costs a lot: a capture, a check, an attack or a
/// natural move that loses between 12 and 60 points of winning chance. Its
/// reason has to be true and may not promise material. Simply giving a piece
/// away fools nobody, so what's wrong is never the very next capture.
List<GamePath> trapsIn(Pos pos, List<Line> lines) {
  final ok = [for (final l in lines) if (l.pv.length > 1 && pos.isLegal(l.move)) l];
  if (ok.isEmpty) return [];
  final best = winChance(ok.first.cp), out = <GamePath>[];
  for (final l in ok) {
    final cost = best - winChance(l.cp), m = pos.move(l.move)!;
    if (cost < 12 || cost > 60) continue;
    final taken = l.pv[1].substring(2, 4) == m.to;
    if (taken && worth[m.piece]! > (worth[m.captured] ?? 0)) continue;
    final e = explain(pos, l);
    if (!const {Aim.attack, Aim.trade, Aim.develop, Aim.centre, Aim.safety}.contains(e.aim)) continue;
    // Said as "your rook for the pawn", it gives itself away.
    if (e.why.startsWith('Trades') && worth[m.piece]! > worth[m.captured]! + 1) continue;
    out.add(GamePath(e.line, e.san, e.aim, e.why, e.plan, trap: true));
  }
  return out;
}

/// Two or three paths out of the engine's [lines]: always the best one, then
/// others nearly as good (never more than [slack] points of winning chance
/// behind), picking moves with different aims before more of the same.
List<GamePath> pickPaths(Pos pos, List<Line> lines, {int most = 3, double slack = 9}) {
  final ok = [for (final l in lines) if (l.pv.isNotEmpty && pos.isLegal(l.move)) l];
  if (ok.isEmpty) return [];
  final best = winChance(ok.first.cp);
  final all = [
    for (final l in ok)
      if (best - winChance(l.cp) <= slack) explain(pos, l),
  ];
  final out = [all.removeAt(0)];
  // Another piece or another aim is worth a couple of points of chance.
  double worthShowing(GamePath p) =>
      winChance(p.line.cp) +
      (out.any((o) => o.line.move.substring(0, 2) == p.line.move.substring(0, 2)) ? 0 : 2.5) +
      (out.any((o) => o.aim == p.aim) ? 0 : 1.5) +
      // Ending up somewhere else counts a little too.
      (_leads(p, pos).isEmpty || out.any((o) => _leads(o, pos) == _leads(p, pos)) ? 0 : 1);
  while (out.length < most && all.isNotEmpty) {
    final next = all.reduce((a, b) => worthShowing(b) > worthShowing(a) ? b : a);
    out.add(next);
    all.remove(next);
  }
  return out..sort((a, b) => b.line.cp.compareTo(a.line.cp));
}

String _leads(GamePath p, Pos from) => p.endFrom(from)?.facts.firstOrNull ?? '';

GamePath explain(Pos pos, Line line) {
  final white = pos.whiteToMove, m = pos.move(line.move)!, after = pos.play(line.move);
  final san = pos.san(line.move);
  final plan = <String>[], own = <Mv>[];
  var p = pos, quiet = pos, shownPlies = 0;
  for (var i = 0; i < line.pv.length && i < 10; i++) {
    final u = line.pv[i], mv = p.move(u);
    if (mv == null) break;
    if (i.isEven && plan.length < 4) {
      plan.add(p.san(u));
      own.add(mv);
    }
    p = p.play(u);
    // A count in the middle of an exchange would lie: settle after replies.
    if (mv.captured == null && !p.isCheck) (quiet, shownPlies) = (p, i + 1);
  }
  int lead(Pos x) => x.material(white: white) - x.material(white: !white);
  // Material the score doesn't back up is on loan (a gambit, a line cut
  // short): don't call it won.
  final backed = line.cp >= 60 * lead(quiet);
  final gain = shownPlies > 0 && backed ? lead(quiet) - lead(pos) : 0;

  GamePath as(Aim a, String why) => GamePath(line, san, a, why, plan);
  if (after.isMate) return as(Aim.mate, 'Checkmate.');
  if ((line.mate ?? 0) > 0) {
    return as(Aim.mate, 'Forces mate in ${line.mate}.');
  }
  final piece = pieceName[m.piece]!;
  if (m.promo != null) return as(Aim.win, 'Makes a new ${pieceName[m.promo]}.');
  if (gain >= 1) {
    final what = switch (gain) { 1 => 'a pawn', 2 => 'two pawns’ worth', 3 || 4 => 'a piece or its worth', _ => 'a lot of material' };
    return as(Aim.win, m.captured != null && gain <= 1
        ? 'Takes the ${pieceName[m.captured]} on ${m.to} and comes out $what ahead.'
        : 'Leads to winning $what.');
  }
  if (m.captured != null) {
    final back = after.legal.any((r) => r.to == m.to);
    return as(Aim.trade, back
        ? 'Trades on ${m.to}: your $piece for the ${pieceName[m.captured]}.'
        : 'Takes the ${pieceName[m.captured]} on ${m.to}.');
  }
  if (m.piece == 'k' && (fileOf(m.from) - fileOf(m.to)).abs() == 2) {
    return as(Aim.safety, 'Castles: the king gets safe and the rook joins in.');
  }
  if (after.isCheck) return as(Aim.attack, 'Checks the king, so they must answer it.');
  final hit = _threat(after, m.to, white);
  if (hit != null) return as(Aim.attack, 'Attacks the ${pieceName[hit.$1]} on ${hit.$2}.');

  final home = white ? 0 : 7, soonCastles = own.skip(1).take(2).any((o) => o.piece == 'k' && (fileOf(o.from) - fileOf(o.to)).abs() == 2);
  if ((m.piece == 'n' || m.piece == 'b') && rankOf(m.from) == home) {
    final eyes = [for (final c in const ['d4', 'e4', 'd5', 'e5']) if (after.attackers(c, byWhite: white).contains(m.to)) c];
    return as(Aim.develop, 'Brings out the $piece${eyes.isEmpty ? '' : ' to eye ${eyes.join(' and ')}'}${soonCastles ? ', then castles' : ''}.');
  }
  if (m.piece == 'p') {
    if (const {'d4', 'e4', 'd5', 'e5'}.contains(m.to)) return as(Aim.centre, 'Takes space in the centre.');
    if (const {'c4', 'f4', 'c5', 'f5'}.contains(m.to) && pos.phaseAt(99) != Phase.ending) {
      return as(Aim.centre, 'Fights for the centre from the side.');
    }
    if (passed(after, m.to, white)) return as(Aim.push, 'Pushes a passed pawn towards queening.');
    if (rankOf(m.to) != (white ? 2 : 5)) return as(Aim.push, 'Gains space with the ${m.to[0]}-pawn.');
    final f = fileOf(m.to), r = rankOf(m.to) + (white ? 1 : -1);
    return as(Aim.improve, 'A quiet pawn move: guards ${[if (f > 0) sq(f - 1, r), if (f < 7) sq(f + 1, r)].join(' and ')}.');
  }
  if (m.piece == 'r') {
    final own = [for (var r = 0; r < 8; r++) sq(fileOf(m.to), r)].any((s) => after.at(s)?.$1 == 'p');
    if (!own) return as(Aim.improve, 'Puts the rook on the open ${m.to[0]}-file.');
  }
  if (m.piece == 'k' && pos.phaseAt(99) == Phase.ending) {
    return as(Aim.improve, 'Walks the king into the game.');
  }
  // Nothing sharper is true: say where it goes and what comes next.
  return as(Aim.improve, 'Moves the $piece to ${m.to}${plan.length > 1 ? ', with ${plan[1]} next' : ''}.');
}

/// Something worth more than the attacker, or left unguarded.
(String, String)? _threat(Pos after, String from, bool white) {
  final me = after.at(from)!.$1;
  // The piece that moved must itself be safe, or it isn't a threat.
  if (after.attackers(from, byWhite: !white).isNotEmpty && after.attackers(from, byWhite: white).isEmpty) return null;
  // Pinned to its own king, it couldn't take: ask the rules, not the shape.
  final takes = {for (final m in after.otherSide.legal) if (m.from == from && m.captured != null) m.to};
  (String, String)? best;
  for (final e in after.pieces.entries) {
    if (e.value.$2 == white || e.value.$1 == 'k' || e.value.$1 == 'p') continue;
    if (!takes.contains(e.key)) continue;
    final loose = after.attackers(e.key, byWhite: !white).isEmpty;
    if (!loose && worth[e.value.$1]! <= worth[me]!) continue;
    if (best == null || worth[e.value.$1]! > worth[best.$1]!) best = (e.value.$1, e.key);
  }
  return best;
}

/// No pawn in front of it or beside its way can stop it.
bool passed(Pos p, String square, bool white) {
  for (var r = rankOf(square) + (white ? 1 : -1); r >= 0 && r < 8; r += white ? 1 : -1) {
    for (var f = fileOf(square) - 1; f <= fileOf(square) + 1; f++) {
      if (f < 0 || f > 7) continue;
      final x = p.at(sq(f, r));
      if (x != null && x.$1 == 'p' && x.$2 != white) return false;
    }
  }
  return true;
}
