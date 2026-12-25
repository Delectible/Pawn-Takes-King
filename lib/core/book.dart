import 'dart:math';

import 'package:flutter/services.dart';

import 'rules.dart';

/// Does [each] for all of [list], stopping every few thousandths of a second
/// for a frame to be drawn.
Future<void> inSlices<T>(List<T> list, void Function(T) each) async {
  final w = Stopwatch()..start();
  for (final x in list) {
    each(x);
    if (w.elapsedMilliseconds < 3) continue;
    await Future<void>.delayed(const Duration(milliseconds: 1));
    w.reset();
  }
}

/// Opening names by position, and what's usually played next (Lichess's
/// openings list, CC0; built by tool/build_book_test.dart).
class Book {
  Book._();
  factory Book.parse(String text) {
    final b = Book._();
    text.split('\n').forEach(b._add);
    return b;
  }

  void _add(String l) {
    final p = l.split('|');
    if (p.length != 3) return;
    _names[p[0]] = p[1];
    final moves = p[2];
    // What's played so far, a move longer each time.
    for (var i = 0; i < moves.length;) {
      final to = moves.indexOf(' ', i), end = to < 0 ? moves.length : to, m = moves.substring(i, end);
      final next = _next.putIfAbsent(i == 0 ? '' : moves.substring(0, i - 1), () => {});
      next[m] = (next[m] ?? 0) + 1;
      i = end + 1;
    }
  }

  static Book? _ready;
  static Future<Book>? _it;

  /// Read once, a little at a time, so nothing on screen waits for it.
  static Future<Book> load() async => _ready ?? await (_it ??= () async {
    try {
      final b = Book._();
      await inSlices((await rootBundle.loadString('assets/data/openings.txt')).split('\n'), b._add);
      return _ready = b;
    } catch (_) {
      _it = null;
      rethrow;
    }
  }());

  final _names = <String, String>{};
  final _next = <String, Map<String, int>>{};

  String? nameOf(Pos p) => _names[p.key];

  /// A move for the computer, common ones more often; odd ones (under a
  /// twelfth of the commonest) never.
  String? reply(List<String> moves, Random r) {
    final n = _next[moves.join(' ')];
    if (n == null) return null;
    final top = n.values.reduce(max);
    final ok = n.entries.where((e) => e.value * 12 >= top).toList();
    var roll = r.nextInt(ok.fold(0, (a, e) => a + e.value));
    for (final e in ok) {
      if ((roll -= e.value) < 0) return e.key;
    }
    return ok.last.key;
  }
}

/// The list's names are American; the app's words aren't.
String shown(String name) => name.replaceAll('Defense', 'Defence').replaceAll('Center', 'Centre');
