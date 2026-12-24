import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'judge.dart';
import 'repertoire.dart';
import 'rules.dart';

typedef Json = Map<String, dynamic>;

/// What one of your moves did to your winning chances.
class MoveNote {
  MoveNote({required this.ply, required this.before, required this.after, required this.best, required this.pv, this.path, this.reply = const []});
  MoveNote.of(Json j)
    : ply = j['p'] as int,
      before = (j['b'] as num).toDouble(),
      after = (j['a'] as num).toDouble(),
      best = j['m'] as String,
      pv = (j['v'] as List<dynamic>).cast<String>(),
      path = j['w'] as String?,
      reply = _moves(j['r']);
  final int ply;
  final double before, after;
  final String best;
  final List<String> pv;

  /// A, B or C when the move followed a shown path.
  final String? path;

  /// How they answer it, best play: kept for mistakes (none before 0.2.0).
  final List<String> reply;
  double get drop => max(0, before - after);
  Verdict get verdict => Verdict.of(drop);
  Json get json => {
    'p': ply, 'b': before.roundToDouble(), 'a': after.roundToDouble(), 'm': best, 'v': pv.take(8).toList(),
    if (path != null) 'w': path,
    if (reply.isNotEmpty && verdict.isBad) 'r': reply.take(8).toList(),
  };
}

List<String> _moves(dynamic j) => j == null ? const [] : (j as List<dynamic>).cast<String>();

class GameRecord {
  GameRecord({
    required this.id, required this.at, required this.white, required this.level, required this.moves,
    required this.result, required this.opening, required this.notes,
    this.start, this.from = '', this.theirs, this.looked = true,
  });
  GameRecord.of(Json j)
    : id = j['id'] as String,
      at = DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
      white = j['w'] as bool,
      level = j['l'] as int,
      moves = (j['m'] as String).split(' ').where((m) => m.isNotEmpty).toList(),
      result = j['r'] as String,
      opening = j['o'] as String?,
      notes = [for (final n in j['n'] as List<dynamic>) MoveNote.of(n as Json)],
      start = j['f'] as String?,
      from = j['s'] as String? ?? '',
      theirs = j['e'] as int?,
      looked = j['k'] as bool? ?? true;
  final String id;
  final DateTime at;
  final bool white;
  final int level;
  final List<String> moves;

  /// won, lost, drawn
  final String result;
  final String? opening;
  List<MoveNote> notes;

  /// Where it began, when not from the usual start.
  final String? start;

  /// Where it was played: empty for here, 'file' or 'Chess.com'.
  final String from;

  /// The other player's rating, in games brought in.
  final int? theirs;

  /// Games brought in wait for the engine to go over them.
  bool looked;

  /// Every position, the first one included.
  List<Pos> get positions {
    final out = [start == null ? Pos.start() : Pos(start!)];
    for (final m in moves) {
      out.add(out.last.play(m));
    }
    return out;
  }

  Json get json => {
    if (start != null) 'f': start,
    if (from.isNotEmpty) 's': from,
    if (theirs != null) 'e': theirs,
    if (!looked) 'k': false,
    'id': id, 'at': at.millisecondsSinceEpoch, 'w': white, 'l': level, 'm': moves.join(' '), 'r': result,
    'o': opening, 'n': [for (final n in notes) n.json],
  };

  late final Opening? trained = trainedFor(opening, white);
}

Opening? trainedFor(String? name, bool white) {
  if (name == null) return null;
  for (final o in openings) {
    if (o.white == white && o.covers(name)) return o;
  }
  return null;
}

/// A puzzle from your own game: find what you missed.
class MyPuzzle {
  MyPuzzle({
    required this.id, required this.fen, required this.accept, required this.pv, required this.played,
    required this.phase, this.opening, this.box = 0, required this.due, this.reply = const [], this.after = 50,
  });
  MyPuzzle.of(Json j)
    : id = j['id'] as String,
      fen = j['f'] as String,
      accept = (j['a'] as List<dynamic>).cast<String>(),
      pv = (j['v'] as List<dynamic>).cast<String>(),
      played = j['x'] as String,
      phase = Phase.values.byName(j['h'] as String),
      opening = j['o'] as String?,
      box = j['b'] as int,
      due = DateTime.fromMillisecondsSinceEpoch(j['d'] as int),
      reply = _moves(j['r']),
      after = (j['c'] as num?)?.toDouble() ?? 50;
  final String id, fen, played;
  final List<String> accept, pv;

  /// What punished the move you played, and your chances after it.
  final List<String> reply;
  final double after;
  final Phase phase;
  final String? opening;
  int box;
  DateTime due;
  Json get json => {
    'id': id, 'f': fen, 'a': accept, 'v': pv, 'x': played, 'h': phase.name, 'o': opening, 'b': box,
    'd': due.millisecondsSinceEpoch,
    if (reply.isNotEmpty) 'r': reply.take(8).toList(),
    if (reply.isNotEmpty) 'c': after.roundToDouble(),
  };
}

/// A real mistake as a puzzle, or null when there's nothing to learn from it:
/// lost anyway, or nearly any move would have done.
MyPuzzle? puzzleFrom(MoveNote n, Pos p, String played, List<String> good, DateTime now) =>
    n.drop < 12 || n.before < 20 || good.isEmpty || good.length > 3 || good.contains(played)
    ? null
    : MyPuzzle(id: '', fen: p.fen, accept: good, pv: n.pv, played: played, phase: p.phaseAt(p.ply), due: now, reply: n.reply, after: n.after);

/// What the board tells you on your turn.
enum Help { guess, paths, trap, off }

/// Six squares from the second rank to the last: solved puzzles move the
/// pawn, and each sixth one crowns it.
({int rank, int crowns}) marchOf(int solved) =>
    (rank: solved > 0 && solved % 6 == 0 ? 8 : 2 + solved % 6, crowns: solved ~/ 6);

/// Days until something solved comes back; a miss starts over.
const gaps = [0, 1, 3, 7, 16, 35, 90];

/// Everything remembered, on this device only.
class Store extends ChangeNotifier {
  Store(this._p, {DateTime Function()? now}) : now = now ?? DateTime.now {
    _load();
  }
  final SharedPreferences _p;
  final DateTime Function() now;
  static late Store it;

  List<GameRecord> games = [];

  /// Games you brought in, newest first, with room of their own.
  List<GameRecord> brought = [];
  List<MyPuzzle> mine = [];
  Set<String> picked = {};
  Map<String, int> drillBox = {}, drillDue = {};
  int rating = 900, solved = 0, tried = 0;
  List<String> seen = [];
  /// New players guess first; everyone else keeps what they had.
  Help help = Help.guess;
  bool get showPaths => help != Help.off;
  int level = 1;

  /// Your name on the site your games come from: asked once.
  String name = '';
  Json? current;

  void _load() {
    // One damaged entry must not take the rest with it.
    T read<T>(String k, T or, T Function(dynamic) f) {
      final s = _p.getString(k);
      if (s == null) return or;
      try {
        return f(jsonDecode(s));
      } catch (e) {
        debugPrint('store: $k unreadable: $e');
        _p.setString('$k.bad', s);
        return or;
      }
    }

    games = read('games', [], (j) => [for (final g in j as List<dynamic>) GameRecord.of(g as Json)]);
    mine = read('mine', [], (j) => [for (final g in j as List<dynamic>) MyPuzzle.of(g as Json)]);
    brought = read('brought', [], (j) => [for (final g in j as List<dynamic>) GameRecord.of(g as Json)]);
    current = read('current', null, (j) => j as Json?);
    read<void>('you', null, (j) {
      final y = j as Json;
      picked = (y['picked'] as List<dynamic>).cast<String>().toSet();
      drillBox = (y['box'] as Json).cast<String, int>();
      drillDue = (y['due'] as Json).cast<String, int>();
      rating = y['rating'] as int;
      solved = y['solved'] as int;
      tried = y['tried'] as int;
      seen = (y['seen'] as List<dynamic>).cast<String>();
      // Before 0.2.0 there was only 'paths': shown or not.
      help = Help.values.asNameMap()[y['help']] ?? ((y['paths'] as bool) ? Help.paths : Help.off);
      level = y['level'] as int;
      name = y['name'] as String? ?? '';
    });
    if (_p.getString('you') == null) {
      if (games.isNotEmpty || current != null) help = Help.paths;
      _put('you', _you);
    }
  }

  void _put(String k, Object? v) => _p.setString(k, jsonEncode(v));

  void saveYou() {
    _put('you', _you);
    notifyListeners();
  }

  Json get _you => {
    'picked': picked.toList(), 'box': drillBox, 'due': drillDue, 'rating': rating, 'solved': solved,
    'tried': tried, 'seen': seen, 'paths': showPaths, 'help': help.name, 'level': level,
    if (name.isNotEmpty) 'name': name,
  };

  /// Everything in one file, to keep or take to another device.
  String backup() => jsonEncode({
    'app': 'pawn-takes-king', 'version': 1, 'saved': now().millisecondsSinceEpoch,
    'games': [for (final g in games) g.json], 'brought': [for (final g in brought) g.json], 'mine': [for (final p in mine) p.json], 'you': _you,
  });

  /// Joins a file from [backup] with what's here: nothing here is lost, and
  /// the same file twice changes nothing. Returns the games and puzzles that
  /// were new. A file that isn't ours throws a [FormatException] and changes
  /// nothing.
  ({int games, int puzzles}) restore(String file) {
    final List<GameRecord> g, b;
    final List<MyPuzzle> m;
    final Json y;
    final Set<String> picks;
    final Map<String, int> box, due;
    final List<String> saw;
    final int r, s, t;
    try {
      final j = jsonDecode(file) as Json;
      if (j['app'] != 'pawn-takes-king') throw const FormatException();
      g = [for (final x in j['games'] as List<dynamic>) GameRecord.of(x as Json)];
      b = [for (final x in (j['brought'] as List<dynamic>?) ?? const <dynamic>[]) GameRecord.of(x as Json)];
      m = [for (final x in j['mine'] as List<dynamic>) MyPuzzle.of(x as Json)];
      // Moves are played on a board later: check them now.
      final here = {for (final x in [...games, ...brought]) x.id};
      for (final x in [...g, ...b].where((x) => !here.contains(x.id))) {
        x.positions;
        if (x.level < 0 || x.level > 6) throw const FormatException();
      }
      for (final x in m) {
        final p = Pos(x.fen);
        if (x.accept.isEmpty || ![...x.accept, x.played].every(p.isLegal) || x.box < 0 || x.box >= gaps.length) throw const FormatException();
      }
      y = j['you'] as Json;
      picks = {for (final o in y['picked'] as List<dynamic>) o as String};
      box = Map<String, int>.from(y['box'] as Json);
      due = Map<String, int>.from(y['due'] as Json);
      saw = List<String>.from(y['seen'] as List<dynamic>);
      (r, s, t) = (y['rating'] as int, y['solved'] as int, y['tried'] as int);
    } catch (_) {
      throw const FormatException('Not a file from Pawn Takes King');
    }
    final haveGames = {for (final x in games) x.id}, haveMine = {for (final x in mine) x.id: x};
    final newGames = g.where((x) => !haveGames.contains(x.id)).toList(), newMine = m.where((x) => !haveMine.containsKey(x.id)).toList();
    games = ([...games, ...newGames]..sort((a, b) => b.at.compareTo(a.at))).take(200).toList();
    final added = _join(b);
    for (final x in m) {
      final h = haveMine[x.id];
      // The side that trained it last knows best.
      if (h != null && x.due.isAfter(h.due)) {
        h
          ..box = x.box
          ..due = x.due;
      }
    }
    mine = _room([...mine, ...newMine]);
    picked = {...picked, ...picks};
    for (final k in due.keys) {
      if ((drillDue[k] ?? 0) < due[k]!) {
        drillDue[k] = due[k]!;
        drillBox[k] = (box[k] ?? 0).clamp(0, gaps.length - 1);
      }
    }
    if (t > tried) {
      rating = r.clamp(400, 2600);
      solved = max(solved, s);
      tried = t;
    }
    seen = {...seen, ...saw}.take(1500).toList();
    _put('games', [for (final g in games) g.json]);
    _put('mine', [for (final p in mine) p.json]);
    saveYou();
    return (games: newGames.length + added, puzzles: newMine.length);
  }

  /// How far an opening's lines are up the board, 0 to 8: a line counts in
  /// full once it has come back right three times.
  int rankOfOpening(Opening o) =>
      (o.drills.fold(0, (a, d) => a + min(3, drillBox['${o.id}/${d.name}'] ?? 0)) * 8 / (3 * o.drills.length)).floor();

  /// Adds games from elsewhere, those already here left out. Returns how
  /// many were new.
  int bring(List<GameRecord> g) {
    final n = _join(g);
    notifyListeners();
    return n;
  }

  int _join(List<GameRecord> g) {
    final have = {for (final x in brought) x.id: x};
    final fresh = <String, GameRecord>{for (final x in g) if (!have.containsKey(x.id)) x.id: x};
    for (final x in g) {
      // Looked through on the other device: no need to do it again.
      if (have[x.id] case final h? when x.looked && !h.looked) {
        h
          ..notes = x.notes
          ..looked = true;
      }
    }
    brought = ([...brought, ...fresh.values]..sort((a, b) => b.at.compareTo(a.at))).take(300).toList();
    _saveBrought();
    return brought.where((x) => fresh.containsKey(x.id)).length;
  }

  void _saveBrought() => _put('brought', [for (final g in brought) g.json]);

  /// The engine went over a game that was brought in. Ten of its puzzles come
  /// up a day, so a hundred games don't land on you at once.
  void lookedAt(GameRecord g, List<MoveNote> notes, List<MyPuzzle> puzzles) {
    g
      ..notes = notes
      ..looked = true;
    final fresh = mine.where((p) => _isBrought(p) && p.box == 0).length;
    mine = _room([
      ...mine,
      for (final (i, p) in puzzles.indexed)
        MyPuzzle(
          id: '${g.id}-$i', fen: p.fen, accept: p.accept, pv: p.pv, played: p.played, phase: p.phase, opening: g.trained?.id,
          due: now().add(Duration(days: (fresh + i) ~/ 10)), reply: p.reply, after: p.after,
        ),
    ]);
    _saveBrought();
    _put('mine', [for (final p in mine) p.json]);
    notifyListeners();
  }

  static bool _isBrought(MyPuzzle p) => p.id.startsWith('b');

  /// Puzzles from games played here and brought in don't push each other out.
  static List<MyPuzzle> _room(List<MyPuzzle> all) {
    var here = 0, there = 0;
    return [for (final p in all) if (_isBrought(p) ? there++ < 300 : here++ < 400) p];
  }

  void saveCurrent(Json? j) => _put('current', current = j);

  void addGame(GameRecord g, List<MyPuzzle> puzzles) {
    games = [g, ...games].take(200).toList();
    mine = _room([...puzzles, ...mine]);
    _put('games', [for (final g in games) g.json]);
    _put('mine', [for (final p in mine) p.json]);
    notifyListeners();
  }

  List<MyPuzzle> get due => mine.where((p) => !p.due.isAfter(now())).toList()..sort((a, b) => a.due.compareTo(b.due));

  void answered(MyPuzzle p, bool right) {
    p.box = right ? min(p.box + 1, gaps.length - 1) : 0;
    // Missed ones come back tomorrow, not in the same sitting.
    p.due = now().add(Duration(days: max(1, gaps[p.box])));
    _put('mine', [for (final p in mine) p.json]);
    _count(right);
  }

  void answeredPack(String id, int theirs, bool right) {
    final expected = 1 / (1 + pow(10, (theirs - rating) / 400));
    final k = tried < 30 ? 48 : 20;
    rating = (rating + k * ((right ? 1 : 0) - expected)).round().clamp(400, 2600);
    seen = [id, ...seen].take(1500).toList();
    _count(right);
  }

  void _count(bool right) {
    tried++;
    if (right) solved++;
    saveYou();
  }

  void drilled(String key, bool right) {
    final b = right ? min((drillBox[key] ?? 0) + 1, gaps.length - 1) : 0;
    drillBox[key] = b;
    drillDue[key] = now().add(Duration(days: max(1, gaps[b]))).millisecondsSinceEpoch;
    saveYou();
  }

  bool drillIsDue(String key) => (drillDue[key] ?? 0) <= now().millisecondsSinceEpoch;

  Iterable<GameRecord> get _all => games.followedBy(brought);
  Map<String, int>? _counts;
  int playedCount(Opening o) => (_counts ??= () {
    final n = <String, int>{};
    for (final g in _all) {
      if (g.trained case final t?) n[t.id] = (n[t.id] ?? 0) + 1;
    }
    return n;
  }())[o.id] ?? 0;
  int wonWith(Opening o) => _all.where((g) => g.result == 'won' && g.trained?.id == o.id).length;

  @override
  void notifyListeners() {
    _counts = null;
    super.notifyListeners();
  }

  /// The openings you use: those you've picked or played, most played first.
  List<Opening> get yours {
    // Played once in a hundred games isn't one you use.
    final few = (games.length + brought.length) / 25;
    final list = openings.where((o) => picked.contains(o.id) || (playedCount(o) > 0 && playedCount(o) >= few)).toList();
    final order = {for (final (i, o) in openings.indexed) o.id: i};
    return list..sort((a, b) {
      final d = playedCount(b).compareTo(playedCount(a));
      return d != 0 ? d : order[a.id]!.compareTo(order[b.id]!);
    });
  }
}
