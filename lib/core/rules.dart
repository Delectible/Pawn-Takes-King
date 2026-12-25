import 'package:chess/chess.dart' as ch;

/// A legal move, as the board and the engine name it (`e2e4`, `e7e8q`).
class Mv {
  const Mv(this.from, this.to, this.piece, this.promo, this.captured);
  final String from, to;

  /// Lower-case letters: p n b r q k.
  final String piece;
  final String? promo, captured;
  String get uci => '$from$to${promo ?? ''}';
}

final _whole = RegExp(r'^(?:[pnbrqkPNBRQK1-8]+/){7}[pnbrqkPNBRQK1-8]+ [wb] (?:-|KQ?k?q?|Qk?q?|kq?|q) (?:-|[a-h][36]) \d+ [1-9]\d*$');

/// Reads a position as the chess package does, without its long way round
/// (it writes the board out as text again after each piece, twice over).
/// Anything odd is left to the package.
ch.Chess readFen(String fen) => _read(fen) ?? ch.Chess.fromFEN(fen);

ch.Chess? _read(String fen) {
  if (!_whole.hasMatch(fen)) return null;
  final f = fen.split(' '), c = ch.Chess()..clear(), rows = f[0].split('/');
  int? white, black;
  for (var r = 0; r < 8; r++) {
    var at = 0, digit = false;
    for (final u in rows[r].codeUnits) {
      if (u < 58) {
        if (digit) return null;
        digit = true;
        at += u - 48;
        continue;
      }
      digit = false;
      final type = ch.Chess.PIECE_TYPES[String.fromCharCode(u | 32)]!, square = r * 16 + at;
      if (at++ > 7) return null;
      if (type == ch.PieceType.PAWN && (r == 0 || r == 7)) return null;
      if (type == ch.PieceType.KING) {
        if ((u < 97 ? white : black) != null) return null;
        u < 97 ? white = square : black = square;
      }
      c.board[square] = ch.Piece(type, u < 97 ? ch.Color.WHITE : ch.Color.BLACK);
    }
    if (at != 8) return null;
  }
  if (white == null || black == null) return null;
  if ((white ~/ 16 - black ~/ 16).abs() < 2 && (white % 16 - black % 16).abs() < 2) return null;
  int sides(String k, String q) => (f[2].contains(k) ? ch.Chess.BITS_KSIDE_CASTLE : 0) | (f[2].contains(q) ? ch.Chess.BITS_QSIDE_CASTLE : 0);
  c
    ..kings[ch.Color.WHITE] = white
    ..kings[ch.Color.BLACK] = black
    ..turn = f[1] == 'w' ? ch.Color.WHITE : ch.Color.BLACK
    ..castling[ch.Color.WHITE] = sides('K', 'Q')
    ..castling[ch.Color.BLACK] = sides('k', 'q')
    ..ep_square = f[3] == '-' ? ch.Chess.EMPTY : ch.Chess.SQUARES[f[3]] as int
    ..half_moves = int.parse(f[4])
    ..move_number = int.parse(f[5]);
  return c.king_attacked(c.turn == ch.Color.WHITE ? ch.Color.BLACK : ch.Color.WHITE) ? null : c;
}

/// One position. Never changes: [play] gives the next one.
class Pos {
  Pos(this.fen) : _had = null;
  Pos._(ch.Chess had) : _had = had, fen = had.generate_fen();
  factory Pos.start() => Pos(ch.Chess.DEFAULT_POSITION);

  final String fen;
  final ch.Chess? _had;
  late final ch.Chess _c = _had ?? readFen(fen);

  bool get whiteToMove => _c.turn == ch.Color.WHITE;
  bool get isCheck => _c.in_check;
  bool get isMate => isCheck && legal.isEmpty;
  bool get isStalemate => !isCheck && legal.isEmpty;
  bool get isDeadDraw => _c.insufficient_material || _c.half_moves >= 100;

  /// Board, side, castling and en passant: what makes two positions the same.
  String get key => fen.split(' ').take(4).join(' ');

  late final List<ch.Move> _raw = _c.generate_moves();
  late final List<Mv> legal = [
    for (final m in _raw)
      Mv(m.fromAlgebraic, m.toAlgebraic, m.piece.name, m.promotion?.name, m.captured?.name),
  ];

  /// `(letter, isWhite)` or null for an empty square.
  (String, bool)? at(String square) {
    final p = _c.get(square);
    return p == null ? null : (p.type.name, p.color == ch.Color.WHITE);
  }

  late final Map<String, (String, bool)> pieces = {
    for (final s in squares)
      if (at(s) case final p?) s: p,
  };

  ch.Move? _find(String uci) {
    for (var i = 0; i < _raw.length; i++) {
      if (legal[i].uci == uci) return _raw[i];
    }
    return null;
  }

  bool isLegal(String uci) => _find(uci) != null;
  Mv? move(String uci) {
    for (final m in legal) {
      if (m.uci == uci) return m;
    }
    return null;
  }

  Pos play(String uci) {
    final m = _find(uci);
    if (m == null) throw ArgumentError('$uci is not legal in $fen');
    return Pos._(readFen(fen)..make_move(m));
  }

  /// Every position of a game, [from] included: one board played along, a
  /// lot quicker than [play] after [play].
  static List<Pos> line(Pos from, List<String> moves) {
    final c = readFen(from.fen), out = [from];
    for (final u in moves) {
      final m = c.generate_moves().where((m) => u.startsWith(m.fromAlgebraic) && u == '${m.fromAlgebraic}${m.toAlgebraic}${m.promotion?.name ?? ''}').firstOrNull;
      if (m == null) throw ArgumentError('$u is not legal in ${out.last.fen}');
      c.make_move(m);
      out.add(Pos(c.generate_fen()));
    }
    return out;
  }

  /// The same board with the other side to move: what could they do next?
  Pos get otherSide {
    final f = fen.split(' ');
    return Pos([f[0], if (whiteToMove) 'b' else 'w', f[2], '-', ...f.skip(4)].join(' '));
  }

  String san(String uci) {
    final m = _find(uci);
    return m == null ? uci : _c.move_to_san(m);
  }

  String? uciOfSan(String san) {
    final s = san.replaceAll(RegExp(r'[+#!?]|e\.p\.'), '').replaceAll('0', 'O');
    if (s == 'O-O' || s == 'O-O-O') {
      final to = s == 'O-O' ? 6 : 2;
      return legal.where((m) => m.piece == 'k' && fileOf(m.from) == 4 && fileOf(m.to) == to).firstOrNull?.uci;
    }
    final m = _san.firstMatch(s);
    if (m == null) return null;
    final fits = legal.where((x) =>
        x.piece == (m[1] ?? 'p').toLowerCase() && x.to == m[4] && x.promo == m[5]?.toLowerCase() &&
        (m[2] == null || x.from[0] == m[2]) && (m[3] == null || x.from[1] == m[3])).toList();
    return fits.length == 1 ? fits.single.uci : null;
  }

  static final _san = RegExp(r'^([NBRQK])?([a-h])?([1-8])?[x-]?([a-h][1-8])=?([NBRQ])?$');

  /// Half moves since the start of the game.
  int get ply => (int.parse(fen.split(' ')[5]) - 1) * 2 + (whiteToMove ? 0 : 1);

  /// "12." or "12...": the move about to be played.
  String get number => '${fen.split(' ')[5]}${whiteToMove ? '.' : '...'}';

  bool get isOver => legal.isEmpty || isDeadDraw;

  /// Squares of [byWhite]'s pieces that attack [square] (pins ignored).
  List<String> attackers(String square, {required bool byWhite}) => [
    for (final e in pieces.entries)
      if (e.value.$2 == byWhite && _attacks(e.key, e.value.$1, byWhite, square)) e.key,
  ];

  bool _attacks(String from, String piece, bool white, String to) {
    if (from == to) return false;
    final dx = fileOf(to) - fileOf(from), dy = rankOf(to) - rankOf(from);
    final ax = dx.abs(), ay = dy.abs();
    switch (piece) {
      case 'p':
        return ax == 1 && dy == (white ? 1 : -1);
      case 'n':
        return ax * ay == 2;
      case 'k':
        return ax <= 1 && ay <= 1;
    }
    final straight = dx == 0 || dy == 0, slant = ax == ay;
    if (!(straight && piece != 'b' || slant && piece != 'r')) return false;
    for (var i = 1; i < (ax > ay ? ax : ay); i++) {
      if (pieces.containsKey(sq(fileOf(from) + dx.sign * i, rankOf(from) + dy.sign * i))) return false;
    }
    return true;
  }

  /// Pawns 1, knights and bishops 3, rooks 5, queens 9.
  int material({required bool white}) =>
      pieces.values.where((p) => p.$2 == white).fold(0, (a, p) => a + (worth[p.$1] ?? 0));

  Phase phaseAt(int ply) {
    final heavy = pieces.values.where((p) => p.$1 != 'p').fold(0, (a, p) => a + (worth[p.$1] ?? 0));
    if (heavy <= 26) return Phase.ending;
    return ply < 20 ? Phase.opening : Phase.middle;
  }
}

enum Phase {
  opening('Opening'),
  middle('Middlegame'),
  ending('Ending');

  const Phase(this.label);
  final String label;
}

const worth = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9, 'k': 0};
const pieceName = {'p': 'pawn', 'n': 'knight', 'b': 'bishop', 'r': 'rook', 'q': 'queen', 'k': 'king'};

int fileOf(String s) => s.codeUnitAt(0) - 97;
int rankOf(String s) => s.codeUnitAt(1) - 49;
String sq(int file, int rank) => String.fromCharCodes([97 + file, 49 + rank]);
final squares = [for (var r = 0; r < 8; r++) for (var f = 0; f < 8; f++) sq(f, r)];

/// SAN moves from the start (or [from]) as UCI moves.
List<String> uciLine(String san, {Pos? from}) {
  var p = from ?? Pos.start();
  final out = <String>[];
  for (final s in san.trim().split(RegExp(r'\s+'))) {
    final u = p.uciOfSan(s);
    if (u == null) throw FormatException('$s is not legal after ${out.join(' ')}');
    out.add(u);
    p = p.play(u);
  }
  return out;
}
