import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/book.dart';
import '../../core/device.dart' if (dart.library.js_interop) '../../core/device_web.dart';
import '../../core/endings.dart';
import '../../core/judge.dart';
import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/board.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../../ui/swipe.dart';
import '../games/look_through.dart';
import '../games/review_page.dart';
import '../train/exercise_page.dart';
import 'game.dart';
import 'help_picker.dart';
import 'why_page.dart';

class PlayPage extends StatefulWidget {
  const PlayPage({super.key, required this.white, required this.level, this.practise, this.resume, this.from, this.ending});
  final bool white;
  final int level;
  final Opening? practise;
  final Json? resume;

  final Ending? ending;

  /// Play on from this position.
  final String? from;

  @override
  State<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends State<PlayPage> {
  Game? _game;

  /// The path opened up, and the step being shown while watching it.
  /// The browser has been asked to keep the games.
  static bool _kept = false;
  int? _open, _step;
  Timer? _walk;
  bool _peek = false;

  Store get store => Store.it;

  @override
  void initState() {
    super.initState();
    // Your game first; the look through old ones waits.
    LookThrough.it?.hold();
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
    final g = Game(engine: engine, store: store, white: widget.white, level: widget.level, book: book, practise: widget.practise, from: widget.from, ending: widget.ending);
    setState(() => _game = g..addListener(_changed));
    await SwipeRoute.done;
    if (!mounted) return;
    resume == null ? g.start() : g.resume(resume);
  }

  int _seen = -1;
  void _changed() {
    if (!mounted) return;
    if (_game!.over && !_kept) {
      _kept = true;
      keepSafe();
    }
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
    LookThrough.it?.release();
    // The game's own puzzles are followed further now.
    if (LookThrough.it?.waiting ?? false) LookThrough.it!.run().ignore();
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

  Future<void> _choosePaths() async {
    final had = store.help;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('On your turn', style: c.type.headlineLarge),
            const SizedBox(height: 14),
            HelpPicker(onPick: () => Navigator.pop(c)),
          ]),
        ),
      ),
    );
    if (!mounted || had == store.help) return;
    setState(() => _peek = false);
    _game!.lookAgain();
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
    final guessing = g.help == Help.guess && g.yourTurn && !g.revealed && !g.engineLost;
    final show = g.help == Help.guess ? g.revealed : g.help != Help.off || _peek;
    final paths = show && g.yourTurn ? g.paths : const <GamePath>[];
    final open = _open != null && _open! < paths.length ? _open : null;

    var pos = g.pos;
    var last = g.moves.lastOrNull;
    final trails = <Trail>[];
    final guess = g.yourTurn ? g.guess : null;
    if (guess != null && !g.revealed) {
      pos = pos.play(guess);
      last = guess;
    } else if (guess != null && open == null) {
      trails.add(Trail(guess, Look.red, weight: .6));
    }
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
    // What they want, on top of your own ways.
    if (g.threat case final x? when _step == null) trails.add(Trail(x.line.move, inkTrail, weight: .8));

    return Scaffold(
      appBar: areaBar(
        context, g.ending == null ? Area.play : Area.endings,
        shown(g.opening ?? (g.ending?.name ?? (g.from == null ? 'New game' : 'Played on'))),
        sub: g.ending?.goal ?? 'Against ${levels[g.level].name}',
        actions: [
          IconButton(tooltip: 'Take back your last move', icon: const Icon(Icons.undo), onPressed: g.canTakeBack && (g.yourTurn || g.over) ? g.takeBack : null),
          if (g.ending == null && !g.over) IconButton(tooltip: 'Help on your turn', icon: const Icon(Icons.tune), onPressed: _choosePaths),
          if (!g.over) IconButton(tooltip: 'Resign', icon: const Icon(Icons.flag_outlined), onPressed: _resign),
          const SizedBox(width: 2),
        ],
      ),
      body: SafeArea(
        child: BoardSplit(
          board: Board(pos: pos, whiteBelow: g.white, last: last, trails: trails, onMove: g.yourTurn && _step == null && (guess == null || g.revealed) ? g.tryMove : null),
          panel: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (g.over) _End(game: g) else ...[
              _said(g),
              const SizedBox(height: 8),
              if (g.yourTurn) ...[
                if (!show) const SizedBox()
                else if (paths.isEmpty && !g.engineLost)
                  Text('Looking for good paths…', style: context.type.bodySmall)
                else ...[
                  if (guess != null) Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Btn('Keep ${g.pos.san(guess)}', () => g.play(guess)),
                  ),
                  if (g.help == Help.trap) Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(paths.any((p) => p.trap) ? 'One of these is a trap. Which?' : 'No trap this time.', style: context.type.titleLarge),
                  ),
                  for (final (i, p) in paths.indexed) _PathRow(
                    index: i, color: Look.paths[i], word: context.look.words[i], path: p, open: open == i, watching: open == i && _step != null,
                    from: g.pos,
                    secret: paths.any((p) => p.trap),
                    onTap: () => setState(() {
                      _stopWalk();
                      _open = open == i ? null : i;
                    }),
                    onWatch: () => open == i && _step != null ? setState(_stopWalk) : _watch(p),
                    onPlay: () => g.play(p.line.move),
                  ),
                ],
              ],
            ],
          ]),
          foot: g.over
              ? null
              : Row(children: [
                  Expanded(flex: 3, child: Btn('Their plan', g.yourTurn && !g.threatAsked ? g.askThreat : null, quiet: true)),
                  if (!show || !g.yourTurn) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: g.ending == null ? 3 : 4,
                      child: Btn(g.ending == null ? 'Show paths' : 'Help (won’t count)', !g.yourTurn || (guessing && guess != null) || show ? null : guessing ? g.reveal : () => setState(() {
                        _peek = true;
                        g.helped = true;
                      }), quiet: true),
                    ),
                  ],
                ]),
        ),
      ),
    );
  }

  /// Tall screens have room for a bigger pawn, unless buttons sit under it.
  double get _pawn => MediaQuery.sizeOf(context).height >= 760 ? 88 : 52;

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
    if (g.guess case final x? when g.yourTurn) {
      return Row(children: [
        Guide(mood: g.revealed ? Mood.calm : Mood.thinking, beat: g.revealed, size: g.revealed ? 60 : _pawn),
        const SizedBox(width: 6),
        Expanded(child: Text(g.revealed ? '${g.pos.san(x)} isn’t one of the good ones here. Take a path, or keep your move.' : 'Comparing ${g.pos.san(x)} with the paths…', style: t.bodyLarge)),
      ]);
    }
    if (g.threatAsked && g.yourTurn) {
      final x = g.threat;
      return Row(children: [
        Guide(mood: !g.threatKnown ? Mood.thinking : x == null ? Mood.calm : Mood.worried, beat: g.threatKnown, size: _pawn),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            !g.threatKnown
                ? const TextSpan(text: 'Looking through their eyes…')
                : g.pos.isCheck
                ? const TextSpan(text: 'Your king is in check. That comes first.')
                : x == null
                ? const TextSpan(text: 'Nothing urgent. Follow your own plan.')
                : TextSpan(children: [
                    TextSpan(text: 'They want ${x.san}. ', style: t.titleMedium!.copyWith(color: l.bad)),
                    TextSpan(text: x.why),
                  ]),
            style: t.bodyLarge,
          ),
        ),
      ]);
    }
    final guessing = g.help == Help.guess && !g.revealed;
    final n = g.lastNote, first = store.games.isEmpty && g.moves.length < 2 && g.from == null, trap = g.lastTrap;
    final mood = n == null
        ? g.thinking && !g.yourTurn ? Mood.thinking : Mood.calm
        : n.verdict.isBad ? Mood.worried : n.verdict == Verdict.best ? Mood.proud : n.verdict == Verdict.good ? Mood.happy : Mood.calm;
    final Widget words;
    var why = false;
    if (n == null) {
      words = Text(
        g.ending != null && g.yourTurn ? '${g.ending!.goal}. ${g.ending!.idea}' : !g.yourTurn ? '${g.found ?? ''}${g.thinking ? 'Checking…' : ''}'
            : first ? guessing ? 'You start. Make a move: I’ll tell you if it’s one of the good ones.' : store.showPaths ? 'You start. Tap a path to see where it leads, or move any piece.' : 'You start. Tap a piece, then a square.'
            : guessing ? 'Your move. Can you find a good one?' : g.help != Help.off ? 'Your move' : 'Your move. What does your opponent want?',
        style: (first || g.ending != null) && g.yourTurn ? t.bodyLarge : t.titleMedium,
      );
    } else {
      final p = g.line[n.ply], move = g.moves[n.ply], san = p.san(move);
      why = n.verdict.isBad && WhyPage.can(p, move, n.reply, n.after);
      words = Text.rich(TextSpan(children: [
        TextSpan(text: '$san: ${n.verdict.label.toLowerCase()}. ', style: t.titleMedium!.copyWith(color: l.verdict(n.verdict))),
        if (n.verdict.index < Verdict.slip.index && g.found != null) TextSpan(text: g.found),
        if (trap != null) TextSpan(text: trap.line.move == move ? 'That was the trap. ' : 'You saw through the trap, ${trap.san}. '),
        TextSpan(
          text: n.verdict.index >= Verdict.slip.index
              ? '${p.san(n.best)} was stronger.'
              : g.yourTurn ? 'Your move.' : 'They’re thinking.',
        ),
      ], style: _pawn > 60 ? t.bodyLarge : t.bodyMedium));
    }
    final said = Row(children: [
      Guide(mood: mood, beat: n?.ply, size: n != null && n.verdict.isBad ? 60 : _pawn),
      const SizedBox(width: 6),
      Expanded(child: words),
    ]);
    if (n == null || !n.verdict.isBad || !g.yourTurn) return said;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      said,
      const SizedBox(height: 6),
      Row(children: [
        if (why) ...[
          Expanded(
            child: Btn('Show me why', () => Navigator.push(context, page<void>(WhyPage(from: g.line[n.ply], played: g.moves[n.ply], reply: n.reply, chance: n.after)))),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(child: Btn('Take back', g.takeBack, quiet: true)),
      ]),
    ]);
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({
    required this.index, required this.color, required this.word, required this.path, required this.open, required this.watching, required this.from, this.secret = false,
    required this.onTap, required this.onWatch, required this.onPlay,
  });
  final int index;
  final Color color, word;
  final GamePath path;
  final Pos from;
  final bool open, watching;

  /// One of the paths is a trap: don't give it away.
  final bool secret;
  final VoidCallback onTap, onWatch, onPlay;

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look;
    final plan = path.plan.skip(1).toList(), end = open && !secret ? path.endFrom(from) : null;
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
                      if (!secret) Text('${standing(path.line.cp, path.line.mate)}  ${path.line.mate == null ? score(path.line.cp, null) : ''}', style: t.bodySmall),
                    ]),
                    Text(path.why, style: t.bodyMedium),
                  ]),
                ),
              ]),
              if (open) ...[
                const SizedBox(height: 6),
                if (!secret)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (end != null) ...[
                      ExcludeSemantics(child: IgnorePointer(child: SizedBox.square(dimension: 112, child: Board(pos: end.pos, whiteBelow: from.whiteToMove)))),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (plan.isNotEmpty) Text('If they answer as expected: ${plan.join(', then ')}.', style: t.bodyMedium),
                        for (final f in end?.facts ?? const <String>[])
                          Padding(padding: const EdgeInsets.only(top: 4), child: Text(f, style: t.bodyMedium!.copyWith(fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  ]),
                const SizedBox(height: 8),
                Row(children: [
                  if (!secret) ...[Expanded(child: Btn(watching ? 'Stop' : 'Watch it', onWatch, quiet: true)), const SizedBox(width: 8)],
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

  Widget _ending(BuildContext context, Ending e) {
    final t = context.type, ok = game.passed, clean = ok && !game.helped;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Guide(mood: ok ? Mood.proud : Mood.worried, beat: game.result, size: 72),
        const SizedBox(width: 8),
        Expanded(child: Text(clean ? 'You know this one' : ok ? 'Nearly yours' : 'Not yet', style: t.headlineLarge)),
        if (clean) const Crown(size: 48),
      ]),
      const SizedBox(height: 4),
      Text('${game.how}. ${ok && !clean ? 'Once more without help, and it counts.' : ok ? 'It comes back in a while, so it sticks.' : e.idea}', style: t.bodyLarge),
      const SizedBox(height: 14),
      Btn(clean ? 'Back to your endings' : 'Try it again', () => clean ? Navigator.pop(context) : Navigator.pushReplacement(context, page<void>(PlayPage(white: e.white, level: game.level, from: e.fen, ending: e))), color: Look.red),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type, n = game.newPuzzles;
    if (game.ending case final e?) return _ending(context, e);
    final rec = Store.it.games.firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Guide(mood: game.result == 'lost' ? Mood.worried : Mood.proud, beat: game.result, size: 72),
        const SizedBox(width: 8),
        Expanded(child: Text(switch (game.result) { 'won' => 'You won', 'lost' => 'You lost', _ => 'A draw' }, style: t.headlineLarge)),
        if (game.result == 'won') const Crown(size: 48),
      ]),
      const SizedBox(height: 4),
      Text('${game.how}. ${n == 0 ? game.notes.any((n) => n.verdict.isBad) ? 'Look back to see what went wrong.' : 'No big mistakes.' : n == 1 ? 'One new puzzle from this game.' : '$n new puzzles from this game.'}', style: t.bodyLarge),
      if (game.trapsShown > 0) ...[
        const SizedBox(height: 4),
        Text('You saw through ${game.trapsSpotted} of ${game.trapsShown} traps.', style: t.bodyLarge),
      ],
      if (game.guesses > 0) ...[
        const SizedBox(height: 4),
        Text('You found a good move yourself ${game.guessedRight} of ${game.guesses} times.', style: t.bodyLarge),
      ],
      const SizedBox(height: 14),
      if (n > 0) ...[
        Btn('Solve ${n == 1 ? 'it' : 'them'} now', () => Navigator.pushReplacement(context, page(ExercisePage.mine(Store.it.mine.take(n).toList()))), color: Look.red),
        const SizedBox(height: 8),
      ],
      if (rec != null) ...[
        Btn('Look back at the game', () => Navigator.pushReplacement(context, page(ReviewPage(game: rec))), quiet: true),
        const SizedBox(height: 8),
      ],
      Btn(game.from == null ? 'Play again' : 'Try it again', () => Navigator.pushReplacement(context, page(PlayPage(white: game.practise?.white ?? (game.from == null ? !game.white : game.white), level: game.level, practise: game.practise, from: game.from))), quiet: true),
    ]);
  }
}

/// "Play on from here": against the computer, at your level. A game you're
/// in the middle of is only put aside when you say so.
Future<void> playOn(BuildContext context, String fen, {required bool white, Ending? ending}) async {
  final s = Store.it, running = ((s.current?['m'] as String?) ?? '').isNotEmpty;
  if (running) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave your game?'),
        content: const Text('You have a game to carry on. Playing from here ends it, without a result.'),
        actions: [Btn('Keep my game', () => Navigator.pop(c, false), quiet: true), Btn('Play from here', () => Navigator.pop(c, true))],
      ),
    );
    if (!(sure ?? false)) return;
  }
  if (context.mounted) await Navigator.push(context, page<void>(PlayPage(white: white, level: s.level, from: fen, ending: ending)));
}
