import 'dart:math';

import 'engine.dart';
import 'rules.dart';

/// How hard a move is to see for a person, 0 to 1: long slanting moves, knight
/// jumps, quiet moves and moves backwards get overlooked. Taking what just
/// took from you never is.
double hardToSee(Pos p, Mv m, {String? tookOn}) {
  if (m.captured != null && m.to == tookOn) return 0;
  final dx = (fileOf(m.to) - fileOf(m.from)).abs(), dy = rankOf(m.to) - rankOf(m.from), far = max(dx, dy.abs());
  var h = 0.0;
  if (m.piece == 'n') h += .35;
  if ((m.piece == 'b' || m.piece == 'q') && dx == dy.abs() && far >= 4) h += .4;
  if (m.captured == null && !p.play(m.uci).isCheck) h += .25;
  if (m.piece != 'p' && m.piece != 'k' && (p.whiteToMove ? dy < 0 : dy > 0)) h += .15;
  return min(h, 1);
}

/// A move as a person of some strength might choose it out of [found].
/// [looseness] (centipawns) is how much they give away; it goes into what
/// people miss: their own hard moves, and above all the other side's hard
/// answers. [last] is the move that led here.
String? pickLikePerson(Pos p, List<Line> found, double looseness, Random r, {Mv? last}) {
  final ok = [for (final l in found) if (p.isLegal(l.move)) l];
  if (ok.isEmpty) return null;
  final top = ok.first.cp, tookOn = last?.captured != null ? last!.to : null;
  // Taken from: take back, the best way there is, unless it clearly loses.
  if (tookOn != null) {
    final back = ok.where((l) => p.move(l.move)!.to == tookOn && top - l.cp < 150).firstOrNull;
    if (back != null && r.nextDouble() < .95) return back.move;
  }
  final weak = (looseness / 260).clamp(0.0, 1.0);
  double weight(Line l) {
    final m = p.move(l.move)!, cost = (top - l.cp).clamp(0, 5000).toDouble();
    // What it costs shows only in their answer: an easy one is seen.
    var feels = cost;
    if (cost > 0 && l.pv.length > 1) {
      final after = p.play(l.move), a = after.move(l.pv[1]);
      if (a != null) feels = cost * (1.3 - (.6 + .4 * weak) * hardToSee(after, a, tookOn: m.captured != null ? m.to : null));
    }
    return exp(-feels / looseness) * (1 - (.15 + .55 * weak) * hardToSee(p, m, tookOn: tookOn));
  }

  final w = [for (final l in ok) weight(l)];
  var roll = r.nextDouble() * w.fold(0.0, (a, b) => a + b);
  for (final (i, l) in ok.indexed) {
    if ((roll -= w[i]) <= 0) return l.move;
  }
  return ok.first.move;
}
