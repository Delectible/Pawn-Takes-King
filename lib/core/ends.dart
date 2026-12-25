import 'judge.dart';
import 'rules.dart';

/// Where a line has gone after a few moves, or null if it never gets calm: in
/// the middle of an exchange, what's counted would be wrong.
Pos? endOf(Pos from, List<String> pv) {
  Pos? end;
  var p = from;
  for (var i = 0; i < pv.length && i < 8; i++) {
    final m = p.move(pv[i]);
    if (m == null) return end;
    p = p.play(pv[i]);
    if (p.isOver) return end;
    // Calm: nothing just taken, no check, and nothing taken next.
    if (i < 2 || m.captured != null || m.promo != null || p.isCheck || i + 1 >= pv.length) continue;
    final next = p.move(pv[i + 1]);
    if (next != null && next.captured == null && next.promo == null) end = p;
  }
  return end;
}

/// What is different at the end, counted on both boards and told to the
/// player of [you]. The one that changes a plan most comes first.
List<String> changes(Pos a, Pos b, {required bool you}) {
  Iterable<String> has(Pos p, String t, bool w) => p.pieces.entries.where((e) => e.value == (t, w)).map((e) => e.key);
  int n(Pos p, String t, bool w) => has(p, t, w).length;
  final out = <String>[];
  String whose(bool w) => w == you ? 'Your' : 'Their';

  bool queens(Pos p) => n(p, 'q', true) > 0 && n(p, 'q', false) > 0;
  final off = queens(a) && n(b, 'q', true) + n(b, 'q', false) == 0;
  if (off) out.add('The queens are off.');

  for (final w in [you, !you]) {
    // By file: a passed pawn that only walks on isn't new.
    final had = {for (final s in has(a, 'p', w)) if (passed(a, s, w)) s[0]};
    final now = has(b, 'p', w).where((s) => passed(b, s, w) && !had.contains(s[0]));
    if (now.isNotEmpty) out.add('${w == you ? 'You have' : 'They have'} a passed pawn on ${now.first}.');
  }

  for (final w in [you, !you]) {
    if (_castled(a, b, w)) out.add('${whose(w)} king has castled.');
  }

  if (queens(b)) {
    for (final w in [!you, you]) {
      if (_shield(b, w) == 0 && _shield(a, w) > 0) out.add('${whose(w)} king has no pawns in front of it.');
    }
  }

  for (final w in [!you, you]) {
    int on(Pos p, int f) => has(p, 'p', w).where((s) => fileOf(s) == f).length;
    for (var f = 0; f < 8; f++) {
      if (on(b, f) > 1 && on(a, f) < 2) {
        out.add('${w == you ? 'You have' : 'They have'} two pawns on the ${'abcdefgh'[f]}-file.');
        break;
      }
    }
  }

  bool open(Pos p, int f) => !p.pieces.entries.any((e) => e.value.$1 == 'p' && fileOf(e.key) == f);
  if (n(b, 'r', true) + n(b, 'r', false) > 0) {
    for (var f = 0; f < 8; f++) {
      if (open(b, f) && !open(a, f)) {
        out.add('The ${'abcdefgh'[f]}-file is open.');
        break;
      }
    }
  }

  int gone(bool w) => ['n', 'b', 'r'].fold(0, (s, t) => s + n(a, t, w) - n(b, t, w));
  if (gone(true) == gone(false) && gone(true) > 0) {
    out.add(gone(true) == 1 ? 'Each side has one piece fewer.' : 'Each side has ${const ['', '', 'two', 'three', 'four', 'five', 'six', 'seven'][gone(true)]} pieces fewer.');
  }
  return out;
}

/// The right to castle was there, and the king now stands where castling puts
/// it, with the rook beside it.
bool _castled(Pos a, Pos b, bool w) {
  final r = w ? 1 : 8, rights = a.fen.split(' ')[2];
  if (a.at('e$r') != ('k', w)) return false;
  return rights.contains(w ? 'K' : 'k') && b.at('g$r') == ('k', w) && b.at('f$r') == ('r', w) && b.at('h$r') != ('r', w) ||
      rights.contains(w ? 'Q' : 'q') && b.at('c$r') == ('k', w) && b.at('d$r') == ('r', w) && b.at('a$r') != ('r', w);
}

/// Own pawns on the king's file and the two beside it, one or two squares on.
int _shield(Pos p, bool w) {
  final k = p.pieces.entries.firstWhere((e) => e.value == ('k', w)).key, d = w ? 1 : -1;
  var n = 0;
  for (final dr in [d, 2 * d]) {
    for (var f = fileOf(k) - 1; f <= fileOf(k) + 1; f++) {
      final r = rankOf(k) + dr;
      if (f >= 0 && f < 8 && r >= 0 && r < 8 && p.at(sq(f, r)) == ('p', w)) n++;
    }
  }
  return n;
}
