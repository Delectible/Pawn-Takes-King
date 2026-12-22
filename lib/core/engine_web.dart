import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'engine.dart';

/// Stockfish in its own worker (web/engine), so the board never waits for it.
Transport open() => _Worker(web.Worker('engine/stockfish-19-lite-single.js'.toJS));

class _Worker implements Transport {
  _Worker(this._w);
  final web.Worker _w;

  @override
  void send(String line) => _w.postMessage(line.toJS);

  @override
  void listen(void Function(String) onLine) {
    _w.onmessage = ((web.MessageEvent e) {
      final d = e.data;
      if (d.isA<JSString>()) (d! as JSString).toDart.split('\n').forEach(onLine);
    }).toJS;
  }

  @override
  void close() => _w.terminate();
}
