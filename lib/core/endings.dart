import 'repertoire.dart';

/// An ending to play out against best defence.
class Ending {
  const Ending(this.id, this.name, this.fen, this.idea, {this.white = true, this.win = true});
  final String id, name, fen, idea;
  final bool white;

  /// Win it, or hold the draw.
  final bool win;
  String get goal => win ? 'Win it' : 'Hold the draw';
}

/// Every one is checked with Stockfish (tool/check_endings_test.dart).
const endings = [
  Ending('queen', 'Mate with a queen', '8/8/8/4k3/8/8/8/3QK3 w - - 0 1',
      'The queen shuts the king in, your king walks up to help. Before each move, check that it still has a square: no square and no check is a draw.'),
  Ending('rooks', 'Mate with two rooks', '8/8/8/4k3/8/8/8/R3K2R w - - 0 1',
      'One rook guards a row, the other gives check on the next one. Row by row, to the edge.'),
  Ending('rook', 'Mate with a rook', '8/8/8/4k3/8/8/8/4K2R w - - 0 1',
      'The rook makes a box, your king makes it smaller. Mate comes at the edge, with the kings face to face.'),
  Ending('piece', 'A piece up', '4k3/pp3ppp/8/8/8/8/PP3PPP/2B1K3 w - - 0 1',
      'Bring the king to the middle, win a pawn with king and bishop together, then make a queen.'),
  Ending('pawn', 'King and pawn: win', '4k3/8/4K3/4P3/8/8/8/8 w - - 0 1',
      'Your king goes first and clears the way; the pawn follows.'),
  Ending('hold', 'King and pawn: hold', '8/4k3/8/4K3/4P3/8/8/8 w - - 0 1',
      'Stay in front of the pawn. When their king steps up, step up opposite it, with one square between you.', white: false, win: false),
  Ending('outside', 'The far pawn', '8/5pkp/6p1/8/P7/6P1/5PKP/8 w - - 0 1',
      'Your far pawn pulls their king away. While it’s gone, your king takes the others.'),
  Ending('lucena', 'Rook and pawn: win', '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1',
      'Your king is stuck in front of its pawn. Push theirs away with a check, then bring the rook to the fourth row to block the checks.'),
  Ending('philidor', 'Rook and pawn: hold', '4k3/R7/7r/3KP3/8/8/8/8 b - - 0 1',
      'Keep the rook on the sixth row until the pawn steps there. Then go to the far end and check from behind.', white: false, win: false),
  Ending('queenpawn', 'Queen against a pawn', '8/8/8/8/8/8/3pk3/K6Q w - - 0 1',
      'Check until their king has to stand in front of the pawn. Each time it does, your king comes a step closer.'),
];

/// Two or three to play out for an opening, by the endings it tends to give: a
/// rule of thumb, as the themes are.
List<Ending> endingsFor(Opening o) => [
  for (final t in o.endThemes) ...switch (t) { 'rookEndgame' => const ['lucena', 'philidor'], 'pawnEndgame' => const ['pawn', 'hold'], _ => const <String>[] },
].take(3).map((id) => endingById(id)!).toList();

Ending? endingById(String? id) {
  for (final e in endings) {
    if (e.id == id) return e;
  }
  return null;
}
