import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/balance.dart';
import '../../core/book.dart';
import '../../core/engine.dart';
import '../../core/judge.dart';
import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/board.dart';
import '../../ui/chance_bar.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../../ui/swipe.dart';
import '../play/game.dart';
import '../play/play_page.dart';
import '../play/setup_page.dart';
import '../play/why_page.dart';
import '../train/exercise_page.dart';
import 'bring_page.dart';
import 'chess_com.dart';
import 'look_through.dart';


String resultWords(GameRecord g) => switch (g.result) { 'won' => 'Won', 'lost' => 'Lost', _ => 'Drew' };

/// Who it was against: a level here, or someone elsewhere.
String rivalWords(GameRecord g) =>
    g.from.isEmpty ? levels[g.level].name : g.theirs == null ? 'someone' : 'a ${g.theirs}';

class GamesPage extends StatefulWidget {
  const GamesPage({super.key});
  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  int _show = 15;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final t = context.type, l = context.look, s = Store.it;
      final games = [...s.games, ...s.brought]..sort((a, b) => b.at.compareTo(a.at));
      return PageColumn(children: [
        const TabTitle('Your games'),
        const SizedBox(height: 12),
        const ChessComCard(),
        if (s.name.isEmpty) Align(alignment: Alignment.centerLeft, child: Btn('From a file instead', () => Navigator.push(context, page<void>(const BringPage(file: true))), quiet: true)),
        const SizedBox(height: 14),
        if (games.isEmpty) Text('Finished games land here, with every mistake marked.', style: t.bodyLarge),
        const LookStatus(space: 16),
        for (final g in games.take(_show))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: l.card,
              shape: const CutBorder(),
              child: ListTile(
                shape: const CutBorder(),
                contentPadding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
                leading: g.from.isEmpty ? Portrait(g.level, size: 46) : ColoredBox(color: l.dark, child: PieceIcon('k', white: !g.white, size: 46)),
                title: Text('${resultWords(g)} against ${rivalWords(g)}', style: t.titleMedium),
                subtitle: Text(
                  '${g.start != null ? 'Played on from a position' : shown(g.opening ?? 'No named opening')}, as ${g.white ? 'White' : 'Black'}. ${g.at.day}/${g.at.month}${g.at.year == s.now().year ? '' : '/${g.at.year}'}',
                  style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis,
                ),
                trailing: g.result == 'won' ? Semantics(label: 'Won', child: const Crown(size: 28)) : Icon(Icons.chevron_right, color: l.soft),
                onTap: () => Navigator.push(context, page(ReviewPage(game: g))),
              ),
            ),
          ),
        if (games.length > _show) Align(alignment: Alignment.centerLeft, child: Btn('Show more', () => setState(() => _show += 30), quiet: true)),
      ]);
    },
  );
}

class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.game});
  final GameRecord game;
  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final List<Pos> _line = widget.game.positions;

  /// How many moves have been played on the board shown.
  late int _at = widget.game.notes.where((n) => n.verdict.isBad).firstOrNull?.ply ?? widget.game.moves.length;
  final _keys = FocusNode();

  /// Where you left a line you're learning.
  late final _left = widget.game.start != null ? null : leftLine(widget.game.moves, widget.game.white, Store.it.yours);

  /// What the engine saw, by how many moves had been played.
  final _seen = <int, Insight>{};
  bool _looking = false, _lost = false, _gone = false;

  /// The fact (or spot) being shown on the board.
  Object? _shown;

  /// The chance shown last: the bar waits there while the engine looks.
  double _chance = 50;

  @override
  void initState() {
    super.initState();
    _look();
  }

  /// Looks at the position shown, then at the one after it.
  Future<void> _look() async {
    if (_looking || _lost) return;
    _looking = true;
    LookThrough.it?.hold();
    try {
      await SwipeRoute.done;
      while (!_gone) {
        final at = !_seen.containsKey(_at) ? _at : _at + 1 < _line.length && !_seen.containsKey(_at + 1) ? _at + 1 : null;
        if (at == null) break;
        final p = _line[at];
        Line? best, other;
        if (!p.isOver) {
          best = (await engine.analyse(p.fen, ms: 400)).firstOrNull;
          if (_gone) break;
          if (at != _at && !_seen.containsKey(_at)) continue;
          if (!p.isCheck && p.otherSide.legal.isNotEmpty) other = (await engine.analyse(p.otherSide.fen, ms: 250)).firstOrNull;
          if (_gone) break;
        }
        _seen[at] = Insight(p, widget.game.white, _known(at) ?? _chanceOf(p, best), best, other);
        setState(() {});
      }
    } catch (e) {
      debugPrint('review: $e');
      if (!_gone) setState(() => _lost = true);
    } finally {
      _looking = false;
      LookThrough.it?.release();
    }
  }

  double _chanceOf(Pos p, Line? l) {
    if (p.isMate) return p.whiteToMove == widget.game.white ? 0 : 100;
    if (l == null) return 50;
    return p.whiteToMove == widget.game.white ? winChance(l.cp) : 100 - winChance(l.cp);
  }

  /// What the notes say already: the bar and the words must agree.
  double? _known(int at) {
    for (final n in widget.game.notes) {
      if (n.ply == at) return n.before;
      if (n.ply == at - 1) return n.after;
    }
    return null;
  }

  @override
  void dispose() {
    _gone = true;
    _keys.dispose();
    super.dispose();
  }

  void _go(int to) {
    setState(() {
      _at = to.clamp(0, _line.length - 1);
      _shown = null;
    });
    _look();
  }

  /// The chance in words, what each side has, and where to look.
  List<Widget> _why(BuildContext context, Pos pos, Insight? i, bool told) {
    final t = context.type, l = context.look;
    if (pos.isOver) return const [];
    final c = i?.chance ?? _known(_at);
    Widget row(Object key, IconData icon, Color color, String? title, String text, {bool can = true}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Sheet(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: _shown == key ? l.line : null, selected: _shown == key,
        onTap: can ? () => setState(() => _shown = _shown == key ? null : key) : null,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title, style: t.titleMedium),
              Text(text, style: t.bodyMedium),
            ]),
          ),
        ]),
      ),
    );
    return [
      Text(c == null ? 'Looking at the position…' : 'You ${c.round()}%, they ${100 - c.round()}%', style: t.titleLarge),
      if (_lost && i == null) Text('The engine didn’t answer, so there’s no explanation here.', style: t.bodyMedium),
      if (i != null) ...[
        Text('${standing(cpOf(i.chance), null)}${i.chance > 44 && i.chance < 56 ? '.' : ' for you.'} Tap a line to see it on the board.', style: t.bodySmall),
        const SizedBox(height: 8),
        if (i.decides case final m?) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Much hangs on the next move: $m.', style: t.bodyLarge)),
        for (final f in i.facts)
          row(f, f.white == i.you ? Icons.add_circle : Icons.remove_circle, f.white == i.you ? l.good : l.bad, null, f.text, can: f.squares.isNotEmpty),
        if (i.decides == null && (i.chance - 50).abs() >= 6 && !i.facts.any((f) => (f.white == i.you) == (i.chance > 50)))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('No single thing I can name here: it’s in the moves to come.', style: t.bodyMedium),
          ),
        if (i.attack case final a? when !told) row(a, Icons.gps_fixed, l.good, a.title, a.text),
        if (i.defend case final d?) row(d, Icons.shield, l.bad, d.title, d.text)
        else if (pos.whiteToMove == i.you && !pos.isCheck) row('calm', Icons.shield, l.soft, 'Nothing to defend right now', 'They threaten nothing big.', can: false),
      ],
      const SizedBox(height: 14),
    ];
  }

  String _number(int ply) => _line[ply].number;

  @override
  Widget build(BuildContext context) {
    final g = widget.game, t = context.type, l = context.look;
    final note = g.notes.where((n) => n.ply == _at).firstOrNull;
    final bad = g.notes.where((n) => n.verdict.isBad).toList();
    final pos = _line[_at], seen = _seen[_at], mark = _shown;
    if (seen?.chance ?? _known(_at) case final c?) _chance = c;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(_at - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(_at + 1),
      },
      child: Focus(
        focusNode: _keys,
        autofocus: true,
        child: Scaffold(
          appBar: areaBar(context, Area.games, shown(g.opening ?? 'Your game'), sub: '${resultWords(g)} against ${rivalWords(g)}'),
          body: SafeArea(
            child: BoardSplit(
              bar: ChanceBar(chance: _chance, white: g.white),
              board: Board(
                pos: pos, whiteBelow: g.white, last: _at == 0 ? null : g.moves[_at - 1],
                marks: {if (mark is Fact) for (final s in mark.squares) s: (mark.white == g.white ? l.good : l.bad).withValues(alpha: .5)},
                trails: [
                  if (mark is Spot)
                    for (final (i, m) in mark.moves.indexed) Trail(m, mark == seen?.attack ? Look.paths[0] : Look.red, weight: i == 0 ? 1 : .5)
                  else if (mark == null && note != null && note.verdict.index >= Verdict.slip.index) ...[
                    Trail(note.best, Look.paths[0]),
                    Trail(g.moves[_at], Look.red, weight: .5),
                  ],
                ],
              ),
              panel: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (note != null) ...[
                  Text(
                    '${_number(_at)} ${pos.san(g.moves[_at])}: ${note.verdict.label.toLowerCase()}',
                    style: t.titleLarge!.copyWith(color: l.verdict(note.verdict)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    note.verdict.index >= Verdict.slip.index
                        ? '${pos.san(note.best)} was stronger. ${explain(pos, Line(cp: 0, pv: note.pv, depth: 0)).why} '
                          'Your winning chances went from ${note.before.round()}% to ${note.after.round()}%.'
                        : 'Your winning chances stayed at ${note.after.round()}%.',
                    style: t.bodyLarge,
                  ),
                  if (note.verdict.isBad && WhyPage.can(pos, g.moves[_at], note.reply, note.after)) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Btn('Show me why', () => Navigator.push(context, page<void>(WhyPage(from: pos, played: g.moves[_at], reply: note.reply, chance: note.after)))),
                    ),
                  ],
                ] else
                  Text(
                    _at < g.moves.length ? '${_number(_at)} ${pos.san(g.moves[_at])}${pos.whiteToMove == g.white ? '' : ', their move'}' : '${resultWords(g)} after ${(g.moves.length + 1) ~/ 2} moves',
                    style: t.titleLarge,
                  ),
                if (_left case final x? when x.at == _at) ...[
                  const SizedBox(height: 12),
                  Text('Here you left your line', style: t.titleMedium),
                  const SizedBox(height: 4),
                  Text('${x.opening.name}, ${x.drill.name}, goes ${_number(_at)} ${pos.san(x.move)}. ${x.drill.idea}', style: t.bodyLarge),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Btn('Practise this line', () => Navigator.push(context, page<void>(ExercisePage([Exercise.drill(x.opening, x.drill)]))), color: Area.openings.color),
                  ),
                ],
                const SizedBox(height: 16),
                ..._why(context, pos, seen, note != null && note.verdict.index >= Verdict.slip.index),
                if (!pos.isOver) ...[
                  Align(alignment: Alignment.centerLeft, child: Btn('Play on from here', () => playOn(context, pos.fen, white: g.white), quiet: true)),
                  const SizedBox(height: 16),
                ],
                Text(!g.looked ? 'The engine hasn’t looked at this one yet.' : bad.isEmpty ? 'No big mistakes in this game.' : 'Turning points', style: t.titleMedium),
                const SizedBox(height: 8),
                Picks<MoveNote>(
                  options: {for (final n in bad) n: '${_number(n.ply)} ${_line[n.ply].san(g.moves[n.ply])}'},
                  chosen: (n) => n.ply == _at,
                  onPick: (n) => _go(n.ply),
                ),
                if (_left case final x? when x.at != _at) ...[
                  const SizedBox(height: 14),
                  Align(alignment: Alignment.centerLeft, child: Btn('Where you left your line', () => _go(x.at), quiet: true)),
                ],
              ]),
              foot: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                IconButton(tooltip: 'Start', icon: const Icon(Icons.first_page), onPressed: _at == 0 ? null : () => _go(0)),
                IconButton(tooltip: 'Back one move', icon: const Icon(Icons.chevron_left), onPressed: _at == 0 ? null : () => _go(_at - 1)),
                Text('$_at of ${g.moves.length}', style: t.bodyMedium),
                IconButton(tooltip: 'Forward one move', icon: const Icon(Icons.chevron_right), onPressed: _at == g.moves.length ? null : () => _go(_at + 1)),
                IconButton(tooltip: 'End', icon: const Icon(Icons.last_page), onPressed: _at == g.moves.length ? null : () => _go(g.moves.length)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
