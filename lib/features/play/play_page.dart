import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/book.dart';
import '../../core/judge.dart';
import '../../core/repertoire.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/board.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../games/review_page.dart';
import '../train/exercise_page.dart';
import 'game.dart';

class PlayPage extends StatefulWidget {
  const PlayPage({super.key, required this.white, required this.level, this.practise, this.resume});
  final bool white;
  final int level;
  final Opening? practise;
  final Json? resume;

  @override
  State<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends State<PlayPage> {
  Game? _game;

  /// The path opened up, and the step being shown while watching it.
  int? _open, _step;
  Timer? _walk;
  bool _peek = false;

  Store get store => Store.it;

  @override
  void initState() {
    super.initState();
    _begin(widget.resume);
  }

  Future<void> _begin(Json? resume) async {
    Book? book;
    try {
      book = await Book.load();
    } catch (e) {
      debugPrint('book: $e');
    }
    if (!mounted) return;
    final g = Game(engine: engine, store: store, white: widget.white, level: widget.level, book: book, practise: widget.practise);
    setState(() => _game = g..addListener(_changed));
    resume == null ? g.start() : g.resume(resume);
  }

  int _seen = -1;
  void _changed() {
    if (!mounted) return;
    setState(() {
      if (_game!.moves.length != _seen) {
        _seen = _game!.moves.length;
        _stopWalk();
        _open = null;
        _peek = false;
      }
    });
  }

  void _stopWalk() {
    _walk?.cancel();
    _walk = null;
    _step = null;
  }

  @override
  void dispose() {
    _walk?.cancel();
    _game?.removeListener(_changed);
    _game?.dispose();
    super.dispose();
  }

  void _watch(GamePath p) {
    setState(() => _step = 1);
    _walk?.cancel();
    _walk = Timer.periodic(const Duration(milliseconds: 950), (_) {
      setState(() {
        if (_step! >= p.line.pv.take(7).length) {
          _stopWalk();
        } else {
          _step = _step! + 1;
        }
      });
    });
  }

  Future<void> _resign() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Resign this game?'),
        content: const Text('It still counts for your review and puzzles.'),
        actions: [Btn('Keep playing', () => Navigator.pop(c, false), quiet: true), Btn('Resign', () => Navigator.pop(c, true))],
      ),
    );
    if (sure ?? false) _game!.resign();
  }

  @override
  Widget build(BuildContext context) {
    final g = _game;
    if (g == null) return const Scaffold(body: SizedBox());
    final show = store.showPaths || _peek;
    final paths = show && g.yourTurn ? g.paths : const <GamePath>[];
    final open = _open != null && _open! < paths.length ? _open : null;

    var pos = g.pos;
    var last = g.moves.lastOrNull;
    final trails = <Trail>[];
    if (open != null && _step != null) {
      for (final m in paths[open].line.pv.take(_step!)) {
        if (!pos.isLegal(m)) break;
        pos = pos.play(m);
        last = m;
      }
    } else if (open != null) {
      final own = [for (final (i, m) in paths[open].line.pv.take(6).indexed) if (i.isEven) m];
      for (final (i, m) in own.indexed) {
        trails.add(Trail(m, Look.paths[open], badge: '${i + 1}', weight: 1 - i * .35));
      }
    } else {
      for (final (i, p) in paths.indexed) {
        trails.add(Trail(p.line.move, Look.paths[i], badge: 'ABC'[i]));
      }
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        toolbarHeight: 48,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(shown(g.opening ?? 'New game'), style: context.type.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('Against ${levels[g.level].name}', style: context.type.bodySmall),
        ]),
        actions: [
          IconButton(tooltip: 'Take back your last move', icon: const Icon(Icons.undo), onPressed: g.canTakeBack && (g.yourTurn || g.over) ? g.takeBack : null),
          if (!g.over) IconButton(tooltip: 'Resign', icon: const Icon(Icons.flag_outlined), onPressed: _resign),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: BoardSplit(
          board: Board(pos: pos, whiteBelow: g.white, last: last, trails: trails, onMove: g.yourTurn && _step == null ? g.play : null),
          panel: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (g.over) _End(game: g) else ...[
              _said(g),
              const SizedBox(height: 8),
              if (g.yourTurn) ...[
                if (!show)
                  Text('Think first: what does your opponent want, and what can you attack?', style: context.type.bodyMedium)
                else if (paths.isEmpty && !g.engineLost)
                  Text('Looking for good paths…', style: context.type.bodySmall)
                else
                  for (final (i, p) in paths.indexed) _PathRow(
                    index: i, color: Look.paths[i], word: context.look.words[i], path: p, open: open == i, watching: open == i && _step != null,
                    onTap: () => setState(() {
                      _stopWalk();
                      _open = open == i ? null : i;
                    }),
                    onWatch: () => open == i && _step != null ? setState(_stopWalk) : _watch(p),
                    onPlay: () => g.play(p.line.move),
                  ),
              ],
            ],
          ]),
          foot: g.over
              ? null
              : Row(children: [
                  Expanded(
                    child: Btn(
                      store.showPaths ? 'Hide paths' : 'Always show paths',
                      () => setState(() {
                        store.showPaths = !store.showPaths;
                        _peek = false;
                        store.saveYou();
                      }),
                      quiet: true,
                    ),
                  ),
                  if (!store.showPaths) ...[
                    const SizedBox(width: 8),
                    Expanded(child: Btn('Show me once', _peek || !g.yourTurn ? null : () => setState(() => _peek = true))),
                  ],
                ]),
        ),
      ),
    );
  }

  /// The pawn, and one line on what just happened.
  Widget _said(Game g) {
    final l = context.look, t = context.type;
    if (g.engineLost) {
      return Row(children: [
        const Guide(mood: Mood.worried, size: 52),
        const SizedBox(width: 6),
        Expanded(child: Text('The chess engine didn’t answer.', style: t.bodyMedium)),
        Btn('Try again', g.retry),
      ]);
    }
    final n = g.lastNote, first = store.games.isEmpty && g.moves.length < 2;
    final mood = n == null
        ? g.thinking && !g.yourTurn ? Mood.thinking : Mood.calm
        : n.verdict.isBad ? Mood.worried : n.verdict == Verdict.best ? Mood.proud : n.verdict == Verdict.good ? Mood.happy : Mood.calm;
    final Widget words;
    if (n == null) {
      words = Text(
        !g.yourTurn ? g.thinking ? 'Checking…' : '' : first ? 'You start. Tap a path to see where it leads, or move any piece.' : 'Your move',
        style: first && g.yourTurn ? t.bodyLarge : t.titleMedium,
      );
    } else {
      final p = g.line[n.ply], san = p.san(g.moves[n.ply]);
      words = Text.rich(TextSpan(children: [
        TextSpan(text: '$san: ${n.verdict.label.toLowerCase()}. ', style: t.titleMedium!.copyWith(color: l.verdict(n.verdict))),
        TextSpan(
          text: n.verdict.index >= Verdict.slip.index
              ? '${p.san(n.best)} was stronger.'
              : g.yourTurn ? 'Your move.' : 'They’re thinking.',
          style: t.bodyMedium,
        ),
      ]));
    }
    return Row(children: [
      Guide(mood: mood, beat: n?.ply, size: 52),
      const SizedBox(width: 6),
      Expanded(child: words),
      if (n != null && n.verdict.isBad && g.yourTurn) ...[const SizedBox(width: 8), Btn('Take back', g.takeBack, quiet: true)],
    ]);
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({
    required this.index, required this.color, required this.word, required this.path, required this.open, required this.watching,
    required this.onTap, required this.onWatch, required this.onPlay,
  });
  final int index;
  final Color color, word;
  final GamePath path;
  final bool open, watching;
  final VoidCallback onTap, onWatch, onPlay;

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look;
    final plan = path.plan.skip(1).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: l.card,
        shape: CutBorder(side: open ? BorderSide(color: color, width: 2.5) : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                PathBadge(index),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(path.san, style: t.titleMedium!.copyWith(color: word)),
                      const Spacer(),
                      Text('${standing(path.line.cp, path.line.mate)}  ${path.line.mate == null ? score(path.line.cp, null) : ''}', style: t.bodySmall),
                    ]),
                    Text(path.why, style: t.bodyMedium),
                  ]),
                ),
              ]),
              if (open) ...[
                const SizedBox(height: 6),
                if (plan.isNotEmpty) Text('If they answer as expected: ${plan.join(', then ')}.', style: t.bodyMedium),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Btn(watching ? 'Stop' : 'Watch it', onWatch, quiet: true)),
                  const SizedBox(width: 8),
                  Expanded(child: Btn('Play ${path.san}', onPlay, color: color)),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _End extends StatelessWidget {
  const _End({required this.game});
  final Game game;
  @override
  Widget build(BuildContext context) {
    final t = context.type, n = game.newPuzzles;
    final rec = Store.it.games.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Guide(mood: game.result == 'lost' ? Mood.worried : Mood.proud, beat: game.result, size: 72),
        const SizedBox(width: 8),
        Expanded(child: Text(switch (game.result) { 'won' => 'You won', 'lost' => 'You lost', _ => 'A draw' }, style: t.headlineLarge)),
        if (game.result == 'won') const Crown(size: 48),
      ]),
      const SizedBox(height: 4),
      Text('${game.how}. ${n == 0 ? 'No big mistakes to train on.' : n == 1 ? 'One new puzzle from this game.' : '$n new puzzles from this game.'}', style: t.bodyLarge),
      const SizedBox(height: 14),
      if (n > 0) ...[
        Btn('Solve ${n == 1 ? 'it' : 'them'} now', () => Navigator.pushReplacement(context, page(ExercisePage.mine(Store.it.mine.take(n).toList())))),
        const SizedBox(height: 8),
      ],
      if (rec != null) ...[
        Btn('Look back at the game', () => Navigator.pushReplacement(context, page(ReviewPage(game: rec))), quiet: true),
        const SizedBox(height: 8),
      ],
      Btn('Play again', () => Navigator.pushReplacement(context, page(PlayPage(white: !game.white, level: game.level, practise: null))), quiet: true),
    ]);
  }
}
