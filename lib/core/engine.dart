import 'dart:async';

import 'engine_io.dart' if (dart.library.js_interop) 'engine_web.dart' as platform;

/// One line the engine found, scored for the side to move.
class Line {
  const Line({required this.cp, this.mate, required this.pv, required this.depth});

  /// Centipawns; a mate is ±(10000 - moves).
  final int cp;
  final int? mate;
  final List<String> pv;
  final int depth;
  String get move => pv.first;
}

/// Text in, text out: a UCI engine wherever it runs.
abstract class Transport {
  void send(String line);
  void listen(void Function(String line) onLine);
  void close();
}

abstract class Engine {
  /// The best lines, best first.
  Future<List<Line>> analyse(String fen, {int ms = 800, int? depth, int lines = 1});

  /// The move of a player of about [elo] (1320 to 3190).
  Future<String?> moveAs(String fen, {required int elo, int ms = 500});

  /// Ends the running search early: its future completes with what it has.
  void stop();
}

/// Stockfish over UCI, one job at a time. A search that never answers (a
/// crashed worker) is given up and the engine started again.
class UciEngine implements Engine {
  UciEngine([this._open = platform.open]);
  final Transport Function() _open;

  Transport? _t;
  Future<void> _queue = Future.value();
  void Function(String)? _on;
  bool _searching = false;

  Future<void> _start() async {
    if (_t != null) return;
    final t = _t = _open();
    t.listen((l) => _on?.call(l));
    await _ask(['uci'], (l) => l == 'uciok', const Duration(seconds: 40));
    await _ask(['setoption name Hash value 32', 'isready'], (l) => l == 'readyok', const Duration(seconds: 20));
  }

  Future<void> _ask(List<String> cmds, bool Function(String) done, Duration limit) async {
    final c = Completer<void>();
    _on = (l) {
      if (!c.isCompleted && done(l.trim())) c.complete();
    };
    cmds.forEach(_t!.send);
    try {
      await c.future.timeout(limit);
    } on TimeoutException {
      _t?.close();
      _t = null;
      throw const EngineLost();
    } finally {
      _on = null;
    }
  }

  Future<T> _job<T>(Future<T> Function() run) {
    final out = _queue.then((_) async {
      await _start();
      return run();
    });
    _queue = out.then((_) {}, onError: (_) {});
    return out;
  }

  @override
  Future<List<Line>> analyse(String fen, {int ms = 800, int? depth, int lines = 1}) => _job(() async {
    final said = <String>[];
    await _search(
      ['setoption name UCI_LimitStrength value false', 'setoption name MultiPV value $lines'],
      fen,
      depth == null ? 'go movetime $ms' : 'go depth $depth',
      ms,
      said.add,
    );
    // The last word on each line counts: read from the end, not all of it as
    // it comes (dozens of lines for every search).
    final found = <int, Line>{};
    for (final l in said.reversed) {
      if (found.length == lines) break;
      if (parseInfo(l) case final p?) found.putIfAbsent(p.$1, () => p.$2);
    }
    return [for (final k in found.keys.toList()..sort()) found[k]!];
  });

  @override
  Future<String?> moveAs(String fen, {required int elo, int ms = 500}) => _job(() async {
    String? best;
    await _search(
      [
        'setoption name MultiPV value 1',
        'setoption name UCI_LimitStrength value ${elo < 3190}',
        'setoption name UCI_Elo value ${elo.clamp(1320, 3190)}',
      ],
      fen,
      'go movetime $ms',
      ms,
      (l) {
        if (l.startsWith('bestmove ')) best = l.split(' ')[1];
      },
    );
    return best == '(none)' ? null : best;
  });

  Future<void> _search(List<String> opts, String fen, String go, int ms, void Function(String) each) async {
    _searching = true;
    try {
      await _ask([...opts, 'position fen $fen', go], (l) {
        each(l);
        return l.startsWith('bestmove');
      }, Duration(milliseconds: ms + 15000));
    } finally {
      _searching = false;
    }
  }

  @override
  void stop() {
    if (_searching) _t?.send('stop');
  }

  void close() {
    _t?.close();
    _t = null;
  }
}

class EngineLost implements Exception {
  const EngineLost();
}

/// `info depth 12 ... multipv 2 score cp 31 ... pv e2e4 e7e5` as (2, Line).
(int, Line)? parseInfo(String l) {
  if (!l.startsWith('info ') || !l.contains(' pv ')) return null;
  if (l.contains('lowerbound') || l.contains('upperbound')) return null;
  final w = l.split(' ');
  int after(String k, int or) {
    final i = w.indexOf(k);
    return i < 0 ? or : int.tryParse(w[i + 1]) ?? or;
  }

  final s = w.indexOf('score');
  if (s < 0) return null;
  final n = int.tryParse(w[s + 2]);
  if (n == null) return null;
  final isMate = w[s + 1] == 'mate';
  return (
    after('multipv', 1),
    Line(
      cp: isMate ? (n > 0 ? 10000 - n : -10000 - n) : n,
      mate: isMate ? n : null,
      pv: w.sublist(w.indexOf('pv') + 1).where((m) => m.isNotEmpty).toList(),
      depth: after('depth', 0),
    ),
  );
}
