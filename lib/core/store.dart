import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'climb.dart';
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
    this.start, this.from = '', this.theirs, this.looked = true, this.yours, this.pace, this.onTime = false, this.marks,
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
      looked = j['k'] as bool? ?? true,
      yours = j['y'] as int?,
      pace = j['p'] as String?,
      onTime = j['z'] as bool? ?? false,
      marks = (j['g'] as List<dynamic>?)?.cast<String>();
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

  /// Your own rating then, how fast it was ('rapid', 'blitz'), and whether
  /// the clock decided it. Unknown for games brought in before 0.4.0.
  int? yours;
  String? pace;
  bool onTime;

  /// What can be told about each mistake: `marksOf` in climb.dart.
  List<String>? marks;

  /// Every position, the first one included.
  List<Pos> get positions {
    return Pos.line(start == null ? Pos.start() : Pos(start!), moves);
  }

  Json get json => {
    if (start != null) 'f': start,
    if (from.isNotEmpty) 's': from,
    if (theirs != null) 'e': theirs,
    if (!looked) 'k': false,
    if (yours != null) 'y': yours,
    if (pace != null) 'p': pace,
    if (onTime) 'z': true,
    if (marks != null) 'g': marks,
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
    required this.phase, this.opening, this.box = 0, required this.due, this.reply = const [], this.after = 50, this.on,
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
      after = (j['c'] as num?)?.toDouble() ?? 50,
      on = j['m'] == null ? null : _moves(j['m']);
  final String id, fen, played;
  final List<String> accept, pv;

  /// What punished the move you played, and your chances after it.
  final List<String> reply;
  final double after;
  final Phase phase;
  final String? opening;

  /// After the first move: their answer, your next, for as long as only one
  /// move will do. Null until the engine has looked.
  List<String>? on;
  int box;
  DateTime due;
  Json get json => {
    'id': id, 'f': fen, 'a': accept, 'v': pv, 'x': played, 'h': phase.name, 'o': opening, 'b': box,
    'd': due.millisecondsSinceEpoch,
    if (on != null) 'm': on,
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

/// Sounds, board and light or dark.
@immutable
class Feel {
  const Feel({this.sounds = true, this.board = 0, this.mode = ''});
  Feel.of(Json j) : sounds = j['s'] as bool? ?? true, board = (j['b'] as int? ?? 0).clamp(0, 2), mode = j['m'] as String? ?? '';
  final bool sounds;

  /// Which of `Look.boards`.
  final int board;

  /// 'light', 'dark', or empty: as the device.
  final String mode;
  Json get json => {'s': sounds, 'b': board, 'm': mode};
  Feel change({bool? sounds, int? board, String? mode}) => Feel(sounds: sounds ?? this.sounds, board: board ?? this.board, mode: mode ?? this.mode);
  @override
  bool operator ==(Object other) => other is Feel && other.sounds == sounds && other.board == board && other.mode == mode;
  @override
  int get hashCode => Object.hash(sounds, board, mode);
}

/// Everything remembered, on this device. `Online` keeps a copy, if you like.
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

  /// Your rating over time, one a day: 'Chess.com/rapid' to (moment, rating).
  Map<String, List<(int, int)>> elo = {};

  /// What the site says of you: 'at' when asked, 'best' and 'record' by pace.
  Json site = {};

  /// The pace you climb in, when chosen; your strength, when only told.
  String pace = '';
  int told = 0;

  /// The plan: '600/fork' to puzzles solved, 'end/rook' to times won. [stage]
  /// is where you stand in `stages`, -1 when unknown.
  Map<String, int> plan = {};
  int stage = -1, stageSince = 0;
  Json? current;

  /// How the app looks and sounds. Its own notifier: the whole app is built
  /// again when it changes, so not on every saved move.
  final feel = ValueNotifier(const Feel());

  /// Tried and missed by phase ('o', 'm', 'e'), since 0.6.0.
  Map<String, List<int>> phases = {};

  /// The days you trained, as day numbers, last two weeks.
  List<int> days = [];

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
    read<void>('you', null, (j) => _read(j as Json));
    if (_p.getString('you') == null) {
      if (games.isNotEmpty || current != null) help = Help.paths;
      _put('you', _you);
    }
  }

  void _read(Json y) {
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
    elo = _eloOf(y['elo']);
    site = y['site'] as Json? ?? {};
    pace = y['pace'] as String? ?? '';
    told = y['told'] as int? ?? 0;
    plan = Map<String, int>.from(y['plan'] as Json? ?? const <String, dynamic>{});
    stage = (y['stage'] as int? ?? -1).clamp(-1, stages.length - 1);
    stageSince = y['since'] as int? ?? 0;
    feel.value = Feel.of(y['feel'] as Json? ?? const {});
    phases = {for (final e in (y['phases'] as Json? ?? const <String, dynamic>{}).entries) e.key: List<int>.from(e.value as List<dynamic>)};
    days = List<int>.from(y['days'] as List<dynamic>? ?? const <int>[]);
  }

  static Map<String, List<(int, int)>> _eloOf(dynamic j) => {
    for (final e in (j as Json? ?? const <String, dynamic>{}).entries)
      e.key: [for (final p in e.value as List<dynamic>) ((p as List<dynamic>)[0] as int, p[1] as int)],
  };

  void _put(String k, Object? v) {
    if (_erased) return;
    _p.setString(k, jsonEncode(v));
    if (k == 'current' || _quiet) return;
    changes++;
    onChange?.call();
  }

  /// Something worth keeping changed (not the game going on): for `Online`.
  void Function()? onChange;
  int changes = 0;
  bool _quiet = false;

  /// Nothing done here yet.
  bool get isBare => games.isEmpty && brought.isEmpty && mine.isEmpty && picked.isEmpty && tried == 0 && drillBox.isEmpty && plan.isEmpty;

  /// The name as the server has it, empty when it was taken off elsewhere.
  void rename(String n) {
    if (n == name) return;
    _quiet = true;
    name = n;
    saveYou();
    _quiet = false;
  }

  /// Another training is opened here: this one goes from the device. How the
  /// board looks and sounds stays.
  void clear() {
    final x = feel.value;
    _quiet = true;
    _forgotten.addAll(brought);
    games = [];
    brought = [];
    mine = [];
    _read({'picked': <String>[], 'box': <String, dynamic>{}, 'due': <String, dynamic>{}, 'rating': 900, 'solved': 0, 'tried': 0, 'seen': <String>[], 'paths': true, 'help': help.name, 'level': level});
    feel.value = x;
    saveCurrent(null);
    _saveAll();
    _quiet = false;
  }

  void _saveAll() {
    _put('games', [for (final g in games) g.json]);
    _put('mine', [for (final p in mine) p.json]);
    _saveBrought();
    saveYou();
  }

  /// The online copy as it is, in place of what's here: it's this one, only
  /// newer. Throws a [FormatException], and changes nothing, if it's damaged.
  void take(String file) {
    final f = _parse(file), x = feel.value;
    _quiet = true;
    // The engine may be busy with one of the old ones.
    _forgotten.addAll(brought);
    games = f.games;
    brought = f.brought;
    mine = f.mine;
    _read(f.you);
    feel.value = x;
    _saveAll();
    _quiet = false;
  }

  bool _erased = false;

  /// Everything goes, for good. The app has to start again after it.
  Future<void> eraseAll() async {
    _erased = true;
    await _p.clear();
  }

  final _forgotten = <GameRecord>{};

  /// Forgets your Chess.com name, ratings, games and the puzzles made from
  /// them. What you did here stays.
  void forgetSite() {
    _forgotten.addAll(brought.where((g) => g.from == 'Chess.com'));
    final gone = {for (final g in _forgotten) g.id};
    brought = [for (final g in brought) if (!gone.contains(g.id)) g];
    mine = [for (final p in mine) if (!gone.any((id) => p.id.startsWith('$id-'))) p];
    elo.removeWhere((k, _) => k.startsWith('Chess.com/'));
    name = '';
    site = {};
    pace = '';
    stage = -1;
    stageSince = 0;
    _restage();
    _saveBrought();
    _put('mine', [for (final p in mine) p.json]);
    // A copy of an entry that couldn't be read could hold them too.
    for (final k in const ['brought', 'you', 'mine']) {
      _p.remove('$k.bad');
    }
    saveYou();
  }

  void setFeel(Feel f) {
    feel.value = f;
    saveYou();
  }

  int get _today => _dayOf(now());
  static int _dayOf(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ _day;
  bool get trainedToday => days.contains(_today);

  /// How many of the last seven days you trained.
  int get daysThisWeek => days.where((d) => d > _today - 7).length;
  void _trained() {
    if (!days.contains(_today)) days = [for (final d in days) if (d > _today - 14) d, _today];
  }

  /// The phase you miss most, once there's enough to say so.
  Phase? get weakest {
    Phase? out;
    var worst = .25;
    for (final p in Phase.values) {
      final [tries, misses] = phases[p.name[0]] ?? const [0, 0];
      if (tries >= 8 && misses / tries > worst) (out, worst) = (p, misses / tries);
    }
    return out;
  }

  void saveYou() {
    _put('you', _you);
    notifyListeners();
  }

  Json get _you => {
    'picked': picked.toList(), 'box': drillBox, 'due': drillDue, 'rating': rating, 'solved': solved,
    'tried': tried, 'seen': seen, 'paths': showPaths, 'help': help.name, 'level': level,
    if (name.isNotEmpty) 'name': name,
    if (elo.isNotEmpty) 'elo': {for (final e in elo.entries) e.key: [for (final p in e.value) [p.$1, p.$2]]},
    if (site.isNotEmpty) 'site': site,
    if (pace.isNotEmpty) 'pace': pace,
    if (told > 0) 'told': told,
    if (plan.isNotEmpty) 'plan': plan,
    if (stage >= 0) 'stage': stage,
    if (stageSince > 0) 'since': stageSince,
    if (feel.value != const Feel()) 'feel': feel.value.json,
    if (phases.isNotEmpty) 'phases': phases,
    if (days.isNotEmpty) 'days': days,
  };

  /// Everything in one file, to keep or take to another device.
  String backup() => jsonEncode({
    'app': 'pawn-takes-king', 'version': 1, 'saved': now().millisecondsSinceEpoch,
    'games': [for (final g in games) g.json], 'brought': [for (final g in brought) g.json], 'mine': [for (final p in mine) p.json], 'you': _you,
  });

  /// Reads a file from [backup] and checks it, moves and all.
  ({List<GameRecord> games, List<GameRecord> brought, List<MyPuzzle> mine, Json you, Set<String> picks, Map<String, int> box, Map<String, int> due, List<String> saw, Map<String, List<(int, int)>> ratings, Map<String, int> steps, int rating, int solved, int tried}) _parse(String file) {
    try {
      final j = jsonDecode(file) as Json;
      if (j['app'] != 'pawn-takes-king') throw const FormatException();
      final g = [for (final x in j['games'] as List<dynamic>) GameRecord.of(x as Json)];
      final b = [for (final x in (j['brought'] as List<dynamic>?) ?? const <dynamic>[]) GameRecord.of(x as Json)];
      final m = [for (final x in j['mine'] as List<dynamic>) MyPuzzle.of(x as Json)];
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
      final y = j['you'] as Json;
      final picks = {for (final o in y['picked'] as List<dynamic>) o as String};
      final box = Map<String, int>.from(y['box'] as Json);
      final due = Map<String, int>.from(y['due'] as Json);
      final saw = List<String>.from(y['seen'] as List<dynamic>);
      final ratings = _eloOf(y['elo']);
      final steps = Map<String, int>.from(y['plan'] as Json? ?? const <String, dynamic>{});
      return (games: g, brought: b, mine: m, you: y, picks: picks, box: box, due: due, saw: saw, ratings: ratings, steps: steps, rating: y['rating'] as int, solved: y['solved'] as int, tried: y['tried'] as int);
    } catch (_) {
      throw const FormatException('Not a file from Pawn Takes King');
    }
  }

  /// Joins a file from [backup] with what's here: nothing here is lost, and
  /// the same file twice changes nothing. Returns the games and puzzles that
  /// were new. A file that isn't ours throws a [FormatException] and changes
  /// nothing.
  ({int games, int puzzles}) restore(String file) {
    final (games: g, brought: b, mine: m, you: y, :picks, :box, :due, :saw, :ratings, :steps, rating: r, solved: s, tried: t) = _parse(file);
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
    for (final e in ratings.entries) {
      for (final (at, r) in e.value) {
        _rate(e.key, at, r);
      }
    }
    for (final e in steps.entries) {
      plan[e.key] = max(plan[e.key] ?? 0, e.value);
    }
    days = ({...days, ...List<int>.from(y['days'] as List<dynamic>? ?? const <int>[])}.toList()..sort());
    for (final e in (y['phases'] as Json? ?? const <String, dynamic>{}).entries) {
      final x = List<int>.from(e.value as List<dynamic>);
      if (x.length == 2 && x[0] > (phases[e.key]?[0] ?? 0)) phases[e.key] = x;
    }
    if (name.isEmpty) name = y['name'] as String? ?? '';
    if (told == 0) told = y['told'] as int? ?? 0;
    _restage();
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
    saveYou();
    return n;
  }

  int _join(List<GameRecord> g) {
    final have = {for (final x in brought) x.id: x};
    for (final x in g) {
      if ((x.yours, x.pace) case (final int r, final String p)) _rate('${x.from}/$p', x.at.millisecondsSinceEpoch, r);
    }
    _restage();
    final fresh = <String, GameRecord>{for (final x in g) if (!have.containsKey(x.id)) x.id: x};
    for (final x in g) {
      final h = have[x.id];
      if (h == null) continue;
      // Looked through on the other device: no need to do it again.
      if (x.looked && !h.looked) {
        h
          ..notes = x.notes
          ..marks = x.marks
          ..looked = true;
      }
      h
        ..yours ??= x.yours
        ..pace ??= x.pace
        ..onTime = h.onTime || x.onTime;
    }
    brought = ([...brought, ...fresh.values]..sort((a, b) => b.at.compareTo(a.at))).take(300).toList();
    _saveBrought();
    return brought.where((x) => fresh.containsKey(x.id)).length;
  }

  static const _day = 24 * 3600 * 1000;

  /// Keeps the last rating of each day.
  void _rate(String key, int at, int r) {
    final l = elo[key] ??= [];
    final i = l.indexWhere((p) => p.$1 ~/ _day == at ~/ _day);
    if (i >= 0) {
      if (l[i].$1 > at) return;
      l.removeAt(i);
    }
    l.add((at, r));
    l.sort((a, b) => a.$1.compareTo(b.$1));
    if (l.length > 500) l.removeAt(0);
  }

  /// The site's own word: rating now, best, and the count of games.
  void saveSite(Json stats) {
    final best = <String, dynamic>{}, record = <String, dynamic>{};
    for (final p in const ['rapid', 'blitz']) {
      if (stats['chess_$p'] case final Json k) {
        if (k['last'] case {'rating': final num r}) {
          final d = (k['last'] as Json)['date'];
          _rate('Chess.com/$p', d is num ? d.toInt() * 1000 : now().millisecondsSinceEpoch, r.toInt());
        }
        if (k['best'] case {'rating': final num r}) best[p] = r.toInt();
        if (k['record'] case {'win': final num w, 'loss': final num l, 'draw': final num d}) record[p] = [w.toInt(), l.toInt(), d.toInt()];
      }
    }
    site = {
      'at': now().millisecondsSinceEpoch, 'best': best, 'record': record,
      if (stats['tactics'] case {'highest': {'rating': final num r}}) 'puzzles': r.toInt(),
    };
    _restage();
    saveYou();
  }

  /// The paces there's a rating for, the one you play most first. A site's
  /// ratings and a file's aren't mixed: sites count differently.
  List<String> get paces {
    final src = elo.keys.any((k) => k.startsWith('Chess.com/')) ? 'Chess.com/' : 'file/';
    int n(String k) => brought.where((g) => '$src${g.pace}' == k).length;
    return elo.keys.where((k) => k.startsWith(src)).toList()..sort((a, b) => n(b).compareTo(n(a)));
  }

  /// The one you climb in.
  String? get climbing => paces.contains(pace) ? pace : paces.firstOrNull;
  List<(int, int)> get ratings => elo[climbing] ?? const [];
  int? get strength => ratings.lastOrNull?.$2 ?? (told > 0 ? told : null);

  /// Moves you up as soon as you reach a range, and down only when you're 50
  /// under it: a rating always swings a little.
  void _restage() {
    final r = strength;
    if (r == null) return;
    // No puzzle tried yet: start near your strength, not at 900.
    if (tried == 0) rating = r.clamp(600, 1900);
    final to = stageAt(r);
    if (to == stage || (stage > to && r > stages[stage].from - 50)) return;
    if (stage >= 0 && to > stage) stageSince = now().millisecondsSinceEpoch;
    stage = to;
  }

  void climbIn(String p) {
    pace = p;
    stage = -1;
    _restage();
    saveYou();
  }

  void tell(int r) {
    told = r;
    stage = -1;
    _restage();
    saveYou();
  }

  /// One more done in the plan of the range you're in.
  void stepDone(String id) {
    if (stage < 0) return;
    final k = '${stages[stage].from}/$id';
    plan[k] = (plan[k] ?? 0) + 1;
    saveYou();
  }

  /// Won or held without help. It comes back on the same days as the lines;
  /// playing it again before that changes nothing.
  void endingDone(String id) {
    final again = !endingKnown(id) || endingIsDue(id);
    plan['end/$id'] = (plan['end/$id'] ?? 0) + 1;
    again ? drilled('end/$id', true) : saveYou();
  }

  /// One you knew went wrong: it's back tomorrow.
  void endingMissed(String id) {
    if (endingKnown(id)) drilled('end/$id', false);
  }

  bool endingKnown(String id) => (plan['end/$id'] ?? 0) > 0;
  bool endingIsDue(String id) => endingKnown(id) && drillIsDue('end/$id');

  /// Another round: the counted steps start over, endings and lines stay.
  void newRound(int from) {
    plan.removeWhere((k, _) => k.startsWith('$from/'));
    saveYou();
  }

  void marked(GameRecord g, List<String> marks) {
    g.marks = marks;
    _saveBrought();
  }

  void _saveBrought() => _put('brought', [for (final g in brought) g.json]);

  /// How [p] goes on after its first move, worked out later.
  void goesOn(MyPuzzle p, List<String> on) {
    p.on = on;
    if (mine.contains(p)) _put('mine', [for (final p in mine) p.json]);
  }

  /// The engine went over a game that was brought in. Ten of its puzzles come
  /// up a day, so a hundred games don't land on you at once.
  void lookedAt(GameRecord g, List<MoveNote> notes, List<MyPuzzle> puzzles, [List<String>? marks]) {
    if (_forgotten.contains(g)) return; // While the engine was at it.
    g
      ..notes = notes
      ..marks = marks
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
    // The list may have come anew from the online copy since.
    final i = mine.indexWhere((x) => x.id == p.id);
    if (i >= 0) p = mine[i];
    p.box = right ? min(p.box + 1, gaps.length - 1) : 0;
    // Missed ones come back tomorrow, not in the same sitting.
    p.due = now().add(Duration(days: max(1, gaps[p.box])));
    _put('mine', [for (final p in mine) p.json]);
    _count(right, p.phase);
  }

  void answeredPack(String id, int theirs, bool right, [Phase? phase]) {
    final expected = 1 / (1 + pow(10, (theirs - rating) / 400));
    final k = tried < 30 ? 48 : 20;
    rating = (rating + k * ((right ? 1 : 0) - expected)).round().clamp(400, 2600);
    seen = [id, ...seen].take(1500).toList();
    _count(right, phase);
  }

  void _count(bool right, [Phase? phase]) {
    if (phase != null) {
      final [tries, misses] = phases[phase.name[0]] ?? const [0, 0];
      // The last fifty or so count: you get better.
      final k = tries >= 50 ? .5 : 1;
      phases[phase.name[0]] = [(tries * k).round() + 1, (misses * k).round() + (right ? 0 : 1)];
    }
    _trained();
    tried++;
    if (right) solved++;
    saveYou();
  }

  void drilled(String key, bool right) {
    _trained();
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
