import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/book.dart';
import '../../core/engine.dart';
import '../../core/judge.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/board.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../play/game.dart';
import '../play/play_page.dart';
import '../play/setup_page.dart';
import '../play/why_page.dart';
import 'bring_page.dart';
import 'keep_games.dart';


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
        Text('Your games', style: t.headlineLarge),
        const SizedBox(height: 12),
        if (games.isEmpty) ...[
          Text('Finished games land here, with every mistake marked. Bring in the ones you’ve played elsewhere too.', style: t.bodyLarge),
          const SizedBox(height: 12),
        ],
        Align(alignment: Alignment.centerLeft, child: Btn(s.brought.isEmpty ? 'Bring my games' : 'Bring in more', () => Navigator.push(context, page<void>(const BringPage())), quiet: s.brought.isNotEmpty)),
        const SizedBox(height: 16),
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
        const SizedBox(height: 26),
        const KeepGames(),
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

  @override
  void dispose() {
    _keys.dispose();
    super.dispose();
  }

  void _go(int to) => setState(() => _at = to.clamp(0, _line.length - 1));

  String _number(int ply) => _line[ply].number;

  @override
  Widget build(BuildContext context) {
    final g = widget.game, t = context.type, l = context.look;
    final note = g.notes.where((n) => n.ply == _at).firstOrNull;
    final bad = g.notes.where((n) => n.verdict.isBad).toList();
    final pos = _line[_at];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(_at - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(_at + 1),
      },
      child: Focus(
        focusNode: _keys,
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48, titleSpacing: 0,
            title: Text(shown(g.opening ?? 'Your game'), style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: SafeArea(
            child: BoardSplit(
              board: Board(
                pos: pos, whiteBelow: g.white, last: _at == 0 ? null : g.moves[_at - 1],
                trails: [
                  if (note != null && note.verdict.index >= Verdict.slip.index) ...[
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
                        : 'Your winning chances: ${note.after.round()}%.',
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
                const SizedBox(height: 16),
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
