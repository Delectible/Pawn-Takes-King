import 'dart:convert';
import 'dart:io';

import 'engine.dart';

/// Tests and tools only: the same Stockfish as the browser's, run by Node.
/// Phones have no engine yet (planner: "iPhone and Android apps").
Transport open() => _Node();

class _Node implements Transport {
  _Node() : _p = Process.start('node', ['web/engine/stockfish-19-lite-single.js']);
  final Future<Process> _p;

  @override
  void send(String line) => _p.then((p) => p.stdin.writeln(line));

  @override
  void listen(void Function(String) onLine) => _p.then(
    (p) => p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(onLine),
  );

  @override
  void close() => _p.then((p) => p.kill());
}
