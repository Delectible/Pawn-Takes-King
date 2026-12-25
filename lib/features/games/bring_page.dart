import 'package:flutter/material.dart';

import '../../core/book.dart';
import '../../core/bring.dart';
import '../../core/device.dart' if (dart.library.js_interop) '../../core/device_web.dart';
import '../../core/files.dart' if (dart.library.js_interop) '../../core/files_web.dart';
import '../../core/net.dart' if (dart.library.js_interop) '../../core/net_web.dart';
import '../../core/online.dart';
import '../../core/pgn.dart';
import '../../core/repertoire.dart';
import '../../core/store.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../../main.dart';
import '../climb/climb_page.dart';
import 'look_through.dart';

/// Your games from elsewhere: by username, from a file, or pasted.
class BringPage extends StatefulWidget {
  const BringPage({super.key, this.file = false});

  /// Asked for the file part.
  final bool file;
  @override
  State<BringPage> createState() => _BringPageState();
}

class _BringPageState extends State<BringPage> {
  late final _name = TextEditingController(text: Store.it.name);
  final _paste = TextEditingController();
  final _scroll = ScrollController();

  /// Read from a file, waiting to hear which player is you.
  List<PgnGame> _read = [];
  List<String> _players = [];
  bool _busy = false, _pasting = false;
  String? _said;

  /// What came back from the online copy, said before anything else.
  String _back = '';
  bool _done = false;

  @override
  void dispose() {
    _name.dispose();
    _paste.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _say(String? s) {
    if (mounted) setState(() => _said = s);
  }

  /// What there is to say or ask stands at the top.
  void _up() => _scroll.hasClients ? _scroll.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeInOut).ignore() : null;

  Future<void> _fetch() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    _up();
    setState(() {
      _busy = true;
      _done = false;
      _players = [];
      _back = '';
      _said = 'Asking Chess.com…';
    });
    try {
      final before = Store.it.name.toLowerCase();
      if (!await _open(name)) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final r = await sync(Store.it, name, getText, book: await _book(), say: _say, all: before != name.toLowerCase());
      LookThrough.it?.run().ignore();
      if (r.found == 0 && Store.it.brought.isEmpty) {
        _say('No rapid or blitz games there in the last two years.');
      } else {
        _told(r.added, r.left);
      }
    } on NetFail catch (e) {
      _say(switch (e.status) {
        _ when _back.isNotEmpty => '${_back}Chess.com didn’t answer, so newer games come later.',
        404 => 'Chess.com doesn’t know that name. Check the spelling.',
        0 => 'Chess.com couldn’t be reached. Check your connection, or use a file.',
        _ => 'Chess.com won’t answer just now. Try again in a while, or use a file.',
      });
    } catch (e) {
      debugPrint('chess.com: $e');
      _say('Chess.com sent something unexpected. Try a file instead.');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Opens the training saved online under [name], or starts one. False when
  /// it stops here, with the reason said.
  Future<bool> _open(String name) async {
    final o = Online.it, s = Store.it;
    if (o == null || o.off || (o.on && s.name.toLowerCase() == name.toLowerCase())) return true;
    if (!RegExp(r'^[A-Za-z0-9_-]{2,30}$').hasMatch(name)) throw const NetFail(404);
    final there = await o.known(name);
    // The server is away: the games still come. Not into another account's.
    if (there == null) {
      if (s.name.isEmpty || s.name.toLowerCase() == name.toLowerCase()) return true;
      _say('Your online training couldn’t be reached, so nothing changed. Try again in a while.');
      return false;
    }
    // A name with a typing mistake doesn't get a training.
    if (!there) await getText('https://api.chess.com/pub/player/${name.toLowerCase()}');
    if (!mounted) return false;
    final other = s.name.isNotEmpty && s.name.toLowerCase() != name.toLowerCase();
    var fresh = false;
    if (other) {
      final sure = await _ask('Switch to $name?', '${there ? 'The training saved under $name opens here' : 'A new training starts for $name'}. Yours for ${s.name} ${o.on ? 'stays' : 'is saved'} online: type ${s.name} to get it back.', {'Switch': true});
      if (sure == null) return _stay();
      // Not saved online until now: it has to be before it can go from here.
      if (!o.on && !await o.open(s.name)) {
        _say('Your online training couldn’t be reached, so nothing changed. Try again in a while.');
        return false;
      }
      fresh = true;
    } else if (there && s.name.isEmpty && !s.isBare) {
      final pick = await _ask('Found training for $name', 'There’s training on this device too. Add it to what’s saved under $name, or delete it from here and use only what’s saved?', {'Add it': false, 'Only what’s saved': true});
      if (pick == null) return _stay();
      fresh = pick;
    }
    _say(there ? 'Getting your training…' : 'Saving your training online…');
    if (await o.open(name, fresh: fresh)) {
      final n = s.games.length + s.brought.length, m = s.mine.length;
      if (there) _back = 'Your training is back: $n ${n == 1 ? 'game' : 'games'}, $m ${m == 1 ? 'puzzle' : 'puzzles'}. ';
      return true;
    }
    _say('Your online training couldn’t be reached, so nothing changed. Try again in a while.');
    return false;
  }

  bool _stay() {
    _say(null);
    return false;
  }

  Future<bool?> _ask(String title, String text, Map<String, bool> ways) => showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [Btn('Cancel', () => Navigator.pop(c), quiet: true), for (final w in ways.entries) Btn(w.key, () => Navigator.pop(c, w.value), quiet: w.value && ways.length > 1)],
    ),
  );

  Future<void> _file() async {
    try {
      final f = await pickFile('.pgn,.txt,application/x-chess-pgn,text/plain');
      if (f != null) _take(f);
    } catch (e) {
      debugPrint('pgn: $e');
      _say('The file couldn’t be read.');
    }
  }

  void _take(String text) {
    if (!mounted) return;
    final g = readPgn(text).toList();
    FocusScope.of(context).unfocus();
    _up();
    setState(() {
      _done = false;
      _read = g;
      _players = playersIn(g).take(6).toList();
      _back = '';
      _said = g.isEmpty
          ? 'No games found in that. It should be a PGN file, the kind chess sites export.'
          : _players.isEmpty ? 'The games don’t say who played, so I can’t tell which side is you.' : null;
    });
  }

  Future<void> _add(List<PgnGame> g, String me, String from) async {
    setState(() => _busy = true);
    final book = await _book();
    final out = <GameRecord>[];
    for (final (i, x) in g.indexed) {
      if (!mounted) return;
      if (i % 5 == 0) {
        _say('Reading game ${i + 1} of ${g.length}…');
        await Future<void>.delayed(Duration.zero);
      }
      if (bringIn(x, me, from: from, book: book) case final r?) out.add(r);
    }
    final n = Store.it.bring(out), left = g.length - out.length;
    LookThrough.it?.run().ignore();
    if (!mounted) return;
    if (out.isEmpty) {
      setState(() => _busy = false);
      return _say('None of these can be used: another variant, unfinished, or very short.');
    }
    _told(n, left);
  }

  Future<Book?> _book() async {
    try {
      return await Book.load();
    } catch (e) {
      debugPrint('book: $e');
      return null;
    }
  }

  void _told(int n, int left) {
    keepSafe();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _players = [];
      _read = [];
      _done = true;
      _said = [
        if (_back.isNotEmpty) _back.trim(),
        if (n > 0) 'Added $n ${n == 1 ? 'game' : 'games'}. The engine goes through them while you do other things.' else if (_back.isEmpty) 'No new games. Chess.com can take an hour or more to publish one.',
        if (left > 0) '$left left out: another variant, unfinished, very short or not yours.',
      ].join(' ');
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look, yours = Store.it.yours.where((o) => Store.it.playedCount(o) > 0).take(5).toList();
    InputDecoration box(String hint) => InputDecoration(
      hintText: hint, hintStyle: t.bodyLarge!.copyWith(color: l.soft), filled: true, fillColor: l.card,
      border: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: l.line, width: 1.5)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: l.line, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: l.ink, width: 3)),
    );
    final site = [
        const SizedBox(height: 24),
        Text('From Chess.com', style: t.titleLarge),
        const SizedBox(height: 4),
        Text(Online.it?.off ?? true
              ? 'Your last 100 rapid and blitz games, and your rating. Type your username, no password. Saving online is off, so it all stays on this device.'
              : 'Type your username, no password. You get your rating and last 100 rapid and blitz games, and your training is saved online under that name: type it on any device and it’s all there. Anyone who types it can open it.', style: t.bodyMedium),
        const SizedBox(height: 10),
        TextField(
          controller: _name, style: t.titleMedium, autocorrect: false, enableSuggestions: false, textInputAction: TextInputAction.go,
          decoration: box('Your username there'), onSubmitted: (_) => _fetch(),
        ),
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerLeft, child: Btn('Get my games', _busy ? null : _fetch, color: Look.red)),
    ], file = [
        const SizedBox(height: 26),
        Text('From a file', style: t.titleLarge),
        const SizedBox(height: 4),
        Text('Any site works, Lichess too: export your games there as PGN.', style: t.bodyMedium),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Btn('Choose a file', _busy ? null : _file),
          Btn('Paste instead', _busy ? null : () => setState(() => _pasting = !_pasting), quiet: true),
        ]),
        if (_pasting) ...[
          const SizedBox(height: 10),
          TextField(controller: _paste, style: t.bodyMedium, minLines: 4, maxLines: 8, autocorrect: false, decoration: box('Paste the PGN here')),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Read these games', _busy ? null : () => _take(_paste.text))),
        ],
    ];
    return Scaffold(
      appBar: areaBar(context, Area.games, 'Bring your games'),
      body: PageColumn(width: 560, scroll: _scroll, children: [
        Text('Your openings are found, and your real mistakes become puzzles.', style: t.bodyLarge),
        if (_said != null || _done) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: ShapeDecoration(color: l.card, shape: const CutBorder(cut: 20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Guide(mood: _busy ? Mood.thinking : _done ? Mood.proud : Mood.worried, beat: _done, size: 58),
                const SizedBox(width: 8),
                Expanded(child: Semantics(liveRegion: true, child: Text(_said ?? '', style: t.titleMedium))),
              ]),
              if (_done) ...[
                if (yours.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('You play', style: t.titleLarge),
                  const SizedBox(height: 4),
                  for (final o in yours) _count(context, o),
                ],
                const SizedBox(height: 12),
                const LookStatus(stay: true),
                const SizedBox(height: 12),
                if (Store.it.ratings.isNotEmpty) ...[
                  Btn('See your climb, now ${Store.it.ratings.last.$2}', () => Navigator.pushReplacement(context, page<void>(const ClimbPage())), color: Look.red),
                  const SizedBox(height: 8),
                ],
                Btn('Done', () => Navigator.pop(context), quiet: Store.it.ratings.isNotEmpty, color: Look.red),
              ],
            ]),
          ),
        ],
        if (_players.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('${_read.length} ${_read.length == 1 ? 'game' : 'games'} found. Which player is you?', style: t.titleLarge),
          const SizedBox(height: 10),
          Picks<String>(options: {for (final p in _players) p: p}, chosen: (_) => false, onPick: (p) => _busy ? null : _add(_read, p, 'file')),
        ],
        ...widget.file ? [...file, ...site] : [...site, ...file],
      ]),
    );
  }

  Widget _count(BuildContext context, Opening o) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text('${o.name}, as ${o.white ? 'White' : 'Black'}', style: context.type.bodyLarge)),
      Text('${Store.it.playedCount(o)} played, ${Store.it.wonWith(o)} won', style: context.type.bodyMedium),
    ]),
  );
}

/// How far the engine is through the games you brought in; nothing when
/// there's nothing to look at.
class LookStatus extends StatelessWidget {
  const LookStatus({super.key, this.space = 0, this.stay = false});
  final double space;

  /// Says so when it's done, in place of going away and moving what's below.
  final bool stay;
  @override
  Widget build(BuildContext context) {
    final k = LookThrough.it;
    if (k == null) return const SizedBox();
    return ListenableBuilder(
      listenable: k,
      builder: (context, _) {
        final t = context.type, s = Store.it, all = s.brought.length, left = k.left;
        if (left == 0 && !stay) return const SizedBox();
        final found = s.mine.where((p) => p.id.startsWith('b')).length;
        return Padding(
          padding: EdgeInsets.only(bottom: space),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text(
                  left == 0 ? 'All $all ${all == 1 ? 'game' : 'games'} looked through, $found ${found == 1 ? 'puzzle' : 'puzzles'} found.' : k.stuck ? 'The chess engine didn’t answer.' : '${k.paused ? 'Paused' : 'Looking for your mistakes'}: ${all - left} of $all games, $found ${found == 1 ? 'puzzle' : 'puzzles'} so far.',
                  style: t.bodyMedium,
                ),
              ),
              const SizedBox(width: 10, height: 46),
              if (left == 0) const SizedBox() else if (k.stuck) Btn('Try again', () => k.run().ignore(), quiet: true) else Btn(k.paused ? 'Go on' : 'Pause', () => k.pause(!k.paused), quiet: true),
            ]),
            const SizedBox(height: 6),
            ExcludeSemantics(child: LinearProgressIndicator(value: all == 0 ? 1 : (all - left) / all, minHeight: 6, color: Look.red, backgroundColor: context.look.line)),
          ]),
        );
      },
    );
  }
}
