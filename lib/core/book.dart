import 'dart:math';

import 'package:flutter/services.dart';

import 'rules.dart';

/// Opening names by position, and what's usually played next (Lichess's
/// openings list, CC0; built by tool/build_book_test.dart).
class Book {
  Book.parse(String text) {
    for (final l in text.split('\n')) {
      final p = l.split('|');
      if (p.length != 3) continue;
      _names[p[0]] = p[1];
      final moves = p[2].split(' ');
      for (var i = 0; i < moves.length; i++) {
        final next = _next.putIfAbsent(moves.take(i).join(' '), () => {});
        next[moves[i]] = (next[moves[i]] ?? 0) + 1;
      }
    }
  }

  static Book? _it;
  static Future<Book> load() async => _it ??= Book.parse(await rootBundle.loadString('assets/data/openings.txt'));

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
