import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/online.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/core/wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A device with storage of its own, talking to the real server code.
class Device {
  Device(this.port);
  final int port;
  bool cut = false;
  late SharedPreferences p;
  late Store s;
  late Online o;

  Future<Device> start([Map<String, Object> had = const {}]) async {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues(had);
    p = await SharedPreferences.getInstance();
    s = Store(p);
    o = Online(p, s, send: send, wait: const Duration(days: 1));
    return this;
  }

  Future<Answer> send(String what, {required String key, int rev = 0, String? text, bool packed = false}) async {
    if (cut) throw const SocketException('cut off');
    final c = HttpClient(), q = await c.post('localhost', port, '/api/$what');
    q.headers
      ..set('X-Key', key)
      ..set('X-Rev', '$rev');
    if (text != null) q.add(packed ? gzip.encode(utf8.encode(text)) : utf8.encode(text));
    final r = await q.close(), body = [for (final b in await r.toList()) ...b];
    final isPacked = r.headers.contentType?.mimeType == 'application/octet-stream';
    c.close();
    return Answer(r.statusCode, rev: int.tryParse(r.headers.value('x-rev') ?? '') ?? 0, name: r.headers.value('x-name'), body: body.isEmpty ? '' : utf8.decode(isPacked ? gzip.decode(body) : body));
  }

  List<String> get games => [for (final g in s.games) g.id]..sort();
}

GameRecord g(String id, [String from = '']) => GameRecord(
  id: id, at: DateTime(2026), white: true, level: 0, moves: const ['e2e4', 'e7e5'], result: 'won', opening: null, notes: [],
  from: from, yours: from.isEmpty ? null : 1200, pace: from.isEmpty ? null : 'rapid', looked: from.isEmpty,
);
MyPuzzle z(String id) => MyPuzzle(id: id, fen: Pos.start().fen, accept: const ['e2e4'], pv: const ['e2e4'], played: 'a2a3', phase: Phase.opening, due: DateTime(2026));

void main() {
  late Process server;
  const port = 8391;
  setUpAll(() async {
    server = await Process.start('node', ['tool/serve.js', '$port']);
    await server.stdout.transform(utf8.decoder).firstWhere((l) => l.contains('localhost'));
  });
  tearDownAll(() => server.kill());
  Future<Device> device() => Device(port).start();

  test('type the name on another device and everything is there, and goes on from either', () async {
    final a = await device(), b = await device();
    a.s.addGame(g('1'), [z('1-0')]);
    expect(await a.o.known('Anna'), false);
    expect(await a.o.open('Anna'), true);
    expect(await b.o.known('ANNA'), true);
    expect(await b.o.open('anna'), true);
    expect([b.games, b.s.mine.single.id, b.s.name], [['1'], '1-0', 'Anna']);
    // A puzzle solved there counts here, in place of the old one.
    b.s.answered(b.s.mine.single, true);
    await b.o.sync();
    await a.o.sync();
    expect((a.s.mine.single.box, a.s.trainedToday), (1, true));
    // Read as it was, not joined: the same on both.
    expect(jsonDecode(a.s.backup())['you'], jsonDecode(b.s.backup())['you']);
    await a.o.look();
    expect([a.o.devices.length, a.o.devices.where((d) => d.here).length], [2, 1]);
  });

  test('trained on both without a connection: both are kept', () async {
    final a = await device(), b = await device();
    await a.o.open('ben');
    await b.o.open('ben');
    a.cut = b.cut = true;
    a.s.addGame(g('1'), []);
    b.s.addGame(g('2'), []);
    expect((await a.o.sync(), a.o.failed), (false, true));
    a.cut = b.cut = false;
    expect([await a.o.sync(), await b.o.sync(), await a.o.sync()], [true, true, true]);
    expect([a.games, b.games, a.o.failed], [['1', '2'], ['1', '2'], false]);
  });

  test('what was on the device before is added, or left out when asked', () async {
    final a = await device(), b = await device(), c = await device();
    a.s.addGame(g('1'), []);
    await a.o.open('cleo');
    b.s.addGame(g('2'), []);
    await b.o.open('cleo');
    expect(b.games, ['1', '2']);
    c.s.addGame(g('3'), []);
    await c.o.open('cleo', fresh: true);
    expect(c.games, ['1', '2']);
    await a.o.sync();
    expect(a.games, ['1', '2']);
  });

  test('two accounts stay apart, and switching back brings the first one back', () async {
    final a = await device();
    a.s.addGame(g('1'), []);
    await a.o.open('dora');
    a.s.addGame(g('2'), []); // Not saved yet.
    expect(await a.o.open('dora2', fresh: true), true);
    expect([a.games, a.s.name], [<String>[], 'dora2']);
    a.s.addGame(g('9'), []);
    await a.o.open('dora', fresh: true);
    expect([a.games, a.s.name], [['1', '2'], 'dora']);
    a.cut = true;
    expect(await a.o.open('dora2', fresh: true), false);
    expect([a.games, a.s.name], [['1', '2'], 'dora'], reason: 'nothing changed');
  });

  test('unlinked: the name opens nothing, its games go, on the other device too', () async {
    final a = await device(), b = await device(), c = await device();
    a.s
      ..addGame(g('1'), [])
      ..bring([g('b1-1', 'Chess.com')]);
    await a.o.open('emil');
    await b.o.open('emil');
    b.s.addGame(g('2'), []); // On its way while it's unlinked.
    expect(await a.o.unlink(), true);
    expect([a.games, a.s.brought.length, a.s.name, a.o.on], [['1'], 0, '', true]);
    expect(await c.o.known('emil'), false);
    await b.o.sync();
    await a.o.sync();
    for (final d in [a, b]) {
      expect([d.games, d.s.brought.length, d.s.name, d.s.elo.length], [['1', '2'], 0, '', 0]);
    }
    // The training goes on under another name.
    await a.o.open('emil2');
    await c.o.open('emil2');
    expect(c.games, ['1', '2']);
  });

  test('stopped: the copy is gone, each device keeps its own', () async {
    final a = await device(), b = await device();
    a.s.addGame(g('1'), []);
    await a.o.open('fay');
    await b.o.open('fay');
    expect(await a.o.stop(), true);
    expect([a.o.on, a.o.off, a.games], [false, true, ['1']]);
    expect(await b.o.sync(), false);
    expect([b.o.on, b.o.gone, b.games], [false, true, ['1']]);
    expect(await a.o.known('fay'), false);
  });

  test('a name from before is saved by itself and said once; not after you stopped it', () async {
    final a = await device();
    a.s.name = 'gus';
    a.cut = true;
    a.s.addGame(g('1'), []);
    expect((await a.o.sync(), a.o.toStart, a.o.started.value), (false, true, ''));
    a.cut = false;
    expect((await a.o.sync(), a.o.on, a.o.started.value), (true, true, 'gus'));
    expect(await a.o.known('gus'), true);
    // The key and place are kept over a restart.
    final again = Online(a.p, Store(a.p), send: a.send);
    expect((again.on, await again.sync(), again.store.name, again.started.value), (true, true, 'gus', ''));
    await again.stop();
    again.store.saveYou();
    expect((await again.sync(), again.on), (false, false));
  });

  test('a big training goes up and comes back whole', () async {
    final a = await device(), r = StringBuffer();
    for (var i = 0; i < 60000; i++) {
      r.write((i * 2654435761 % 4294967296).toRadixString(36));
    }
    a.s.picked.add('$r');
    a.s.addGame(g('1'), []);
    await a.o.open('hal');
    final b = await device();
    await b.o.open('hal');
    expect(b.s.picked.contains('$r'), true);
  });

  test('the server says no to nonsense, and to other sites', () async {
    final a = await device();
    final key = '0' * 32;
    expect((await a.send('read', key: key)).status, 410);
    expect((await a.send('read', key: 'short')).status, 400);
    expect((await a.send('open', key: key, text: '{"name":"<b>"}')).status, 400);
    expect((await a.send('open', key: key, text: 'x')).status, 400);
    final c = HttpClient(), q = await c.post('localhost', port, '/api/open');
    q.headers.set('Origin', 'https://elsewhere.example');
    expect((await q.close()).statusCode, 403);
    c.close();
  });
}
