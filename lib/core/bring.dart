import 'dart:convert';

import 'book.dart';
import 'net.dart' show NetFail;
import 'pgn.dart';
import 'rules.dart';
import 'store.dart';

/// Names in the games, the commonest first: usually you.
List<String> playersIn(List<PgnGame> games) {
  final n = <String, int>{};
  for (final g in games) {
    for (final p in {g.white, g.black}) {
      if (p.isNotEmpty && p != '?') n[p] = (n[p] ?? 0) + 1;
    }
  }
  return n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
}

/// A game of [me]'s as the app keeps it, or null when it can't be used:
/// another variant, unfinished, too short, or a move that can't be played.
/// The other player's name isn't kept, only the rating.
GameRecord? bringIn(PgnGame g, String me, {required String from, Book? book}) {
  final you = me.toLowerCase(), white = g.white.toLowerCase() == you;
  if (!g.usual || g.sans.length < 10 || (!white && g.black.toLowerCase() != you)) return null;
  final moves = g.moves;
  if (moves == null) return null;
  String? opening;
  var p = Pos.start();
  for (final m in moves.take(40)) {
    p = p.play(m);
    opening = book?.nameOf(p) ?? opening;
  }
  final at = g.at ?? DateTime(2000);
  // The same game gets the same id again, so it's never kept twice.
  var h = 7;
  for (final c in '${moves.join()}$white'.codeUnits) {
    h = (h * 31 + c) % 0x7fffffff;
  }
  return GameRecord(
    id: 'b${at.millisecondsSinceEpoch ~/ 1000}-$h', at: at, white: white, level: 0, moves: moves,
    result: g.result == '1/2-1/2' ? 'drawn' : (g.result == '1-0') == white ? 'won' : 'lost',
    opening: opening, notes: [], from: from, theirs: g.elo(white: !white), looked: false,
    yours: g.elo(white: white), pace: g.pace, onTime: g.onTime,
  );
}

/// The last [want] rapid and blitz games from Chess.com's public pages: one
/// month after another, never several at once. With [after], only newer ones.
Future<List<PgnGame>> fromChessCom(String user, Future<String> Function(String) get, {int want = 100, DateTime? after, void Function(int)? onCount}) async {
  const root = 'https://api.chess.com/pub/player/';
  final u = user.trim().toLowerCase();
  if (!RegExp(r'^[a-z0-9_-]{2,40}$').hasMatch(u)) throw const NetFail(404);
  final months = ((jsonDecode(await get('$root$u/games/archives')) as Json)['archives'] as List<dynamic>).cast<String>();
  final out = <PgnGame>[];
  var met = false;
  for (final m in months.reversed.take(24)) {
    if (!m.startsWith(root)) continue;
    final games = (jsonDecode(await get(m)) as Json)['games'] as List<dynamic>;
    for (final g in games.reversed.cast<Json>()) {
      if (g['rules'] != 'chess' || !const {'rapid', 'blitz'}.contains(g['time_class'])) continue;
      if (g['pgn'] case final String pgn) {
        for (final x in readPgn(pgn)) {
          x.tags['TimeClass'] = g['time_class'] as String;
          if (after != null && x.at != null && !x.at!.isAfter(after)) met = true;
          if (!met) out.add(x);
        }
      }
      if (met || out.length >= want) break;
    }
    onCount?.call(out.length);
    if (met || out.length >= want) break;
  }
  return out;
}

/// Your rating and your new games, joined with what's here. [found] is how
/// many games came, [left] those that couldn't be used.
Future<({int found, int added, int left})> sync(Store s, String user, Future<String> Function(String) get, {Book? book, void Function(String)? say, bool all = false}) async {
  // Games from before 0.4.0 don't know your rating: ask for them all again.
  final old = s.brought.where((g) => g.from == 'Chess.com').toList();
  final whole = all || user.toLowerCase() != s.name.toLowerCase() || old.isEmpty || old.any((g) => g.yours == null);
  // A day of overlap: the site can publish games late and out of order.
  final g = await fromChessCom(user, get, after: whole ? null : old.first.at.subtract(const Duration(days: 1)), onCount: (n) => say?.call('$n games so far…'));
  s.name = user;
  try {
    s.saveSite(jsonDecode(await get('https://api.chess.com/pub/player/${user.trim().toLowerCase()}/stats')) as Json);
  } on NetFail {
    // The games say enough.
  } on FormatException {
    // As above.
  }
  final out = <GameRecord>[];
  for (final (i, x) in g.indexed) {
    if (i % 5 == 0) {
      say?.call('Reading game ${i + 1} of ${g.length}…');
      await Future<void>.delayed(Duration.zero);
    }
    if (bringIn(x, user, from: 'Chess.com', book: book) case final r?) out.add(r);
  }
  return (found: g.length, added: s.bring(out), left: g.length - out.length);
}
