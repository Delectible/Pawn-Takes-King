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
  MoveNote({required this.ply, required this.before, required this.after, required this.best, required this.pv, this.path});
  MoveNote.of(Json j)
    : ply = j['p'] as int,
      before = (j['b'] as num).toDouble(),
      after = (j['a'] as num).toDouble(),
      best = j['m'] as String,
      pv = (j['v'] as List<dynamic>).cast<String>(),
      path = j['w'] as String?;
  final int ply;
  final double before, after;
  final String best;
  final List<String> pv;

  /// A, B or C when the move followed a shown path.
  final String? path;
  double get drop => max(0, before - after);
  Verdict get verdict => Verdict.of(drop);
  Json get json => {
    'p': ply, 'b': before.roundToDouble(), 'a': after.roundToDouble(), 'm': best, 'v': pv.take(8).toList(),
    if (path != null) 'w': path,
  };
}

class GameRecord {
  GameRecord({
    required this.id, required this.at, required this.white, required this.level, required this.moves,
    required this.result, required this.opening, required this.notes,
  });
  GameRecord.of(Json j)
    : id = j['id'] as String,
      at = DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
      white = j['w'] as bool,
      level = j['l'] as int,
      moves = (j['m'] as String).split(' ').where((m) => m.isNotEmpty).toList(),
      result = j['r'] as String,
      opening = j['o'] as String?,
      notes = [for (final n in j['n'] as List<dynamic>) MoveNote.of(n as Json)];
  final String id;
  final DateTime at;
  final bool white;
  final int level;
  final List<String> moves;

  /// won, lost, drawn
  final String result;
  final String? opening;
  final List<MoveNote> notes;
  Json get json => {
    'id': id, 'at': at.millisecondsSinceEpoch, 'w': white, 'l': level, 'm': moves.join(' '), 'r': result,
    'o': opening, 'n': [for (final n in notes) n.json],
  };

  Opening? get trained => trainedFor(opening, white);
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
    required this.phase, this.opening, this.box = 0, required this.due,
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
      due = DateTime.fromMillisecondsSinceEpoch(j['d'] as int);
  final String id, fen, played;
  final List<String> accept, pv;
  final Phase phase;
  final String? opening;
  int box;
  DateTime due;
  Json get json => {
    'id': id, 'f': fen, 'a': accept, 'v': pv, 'x': played, 'h': phase.name, 'o': opening, 'b': box,
    'd': due.millisecondsSinceEpoch,
  };
}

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
  List<MyPuzzle> mine = [];
  Set<String> picked = {};
  Map<String, int> drillBox = {}, drillDue = {};
  int rating = 900, solved = 0, tried = 0;
  List<String> seen = [];
  bool showPaths = true;
  int level = 1;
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
      showPaths = y['paths'] as bool;
      level = y['level'] as int;
    });
  }

  void _put(String k, Object? v) => _p.setString(k, jsonEncode(v));

  void saveYou() {
    _put('you', {
      'picked': picked.toList(), 'box': drillBox, 'due': drillDue, 'rating': rating, 'solved': solved,
      'tried': tried, 'seen': seen, 'paths': showPaths, 'level': level,
    });
    notifyListeners();
  }

  void saveCurrent(Json? j) => _put('current', current = j);

  void addGame(GameRecord g, List<MyPuzzle> puzzles) {
    games = [g, ...games].take(200).toList();
    mine = [...puzzles, ...mine].take(400).toList();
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

  int playedCount(Opening o) => games.where((g) => g.trained?.id == o.id).length;

  /// The openings you use: those you've picked or played, most played first.
  List<Opening> get yours {
    final list = openings.where((o) => picked.contains(o.id) || playedCount(o) > 0).toList();
    final order = {for (final (i, o) in openings.indexed) o.id: i};
    return list..sort((a, b) {
      final d = playedCount(b).compareTo(playedCount(a));
      return d != 0 ? d : order[a.id]!.compareTo(order[b.id]!);
    });
  }
}
