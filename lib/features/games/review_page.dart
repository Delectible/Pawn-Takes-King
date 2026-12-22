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
import '../play/game.dart';

String resultWords(GameRecord g) => switch (g.result) { 'won' => 'Won', 'lost' => 'Lost', _ => 'Drew' };

class GamesPage extends StatelessWidget {
  const GamesPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final t = context.type, l = context.look, games = Store.it.games;
      return PageColumn(children: [
        Text('Your games', style: t.headlineLarge),
        const SizedBox(height: 16),
        if (games.isEmpty) Text('Finished games land here, with every mistake marked.', style: t.bodyLarge),
        for (final g in games)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: l.card,
              borderRadius: BorderRadius.circular(12),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                title: Text('${resultWords(g)} against ${levels[g.level].name}', style: t.titleMedium),
                subtitle: Text(
                  '${shown(g.opening ?? 'No named opening')}, as ${g.white ? 'White' : 'Black'}. ${g.at.day}/${g.at.month}',
                  style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis,
                ),
                trailing: Icon(Icons.chevron_right, color: l.soft),
                onTap: () => Navigator.push(context, page(ReviewPage(game: g))),
              ),
            ),
          ),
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
  late final List<Pos> _line = () {
    final out = [Pos.start()];
    for (final m in widget.game.moves) {
      out.add(out.last.play(m));
    }
    return out;
  }();

  /// How many moves have been played on the board shown.
  late int _at = widget.game.notes.where((n) => n.verdict.isBad).firstOrNull?.ply ?? widget.game.moves.length;
  final _keys = FocusNode();

  @override
  void dispose() {
    _keys.dispose();
    super.dispose();
  }

  void _go(int to) => setState(() => _at = to.clamp(0, _line.length - 1));

  String _number(int ply) => '${ply ~/ 2 + 1}${ply.isEven ? '.' : '...'}';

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
                ] else
                  Text(
                    _at < g.moves.length ? '${_number(_at)} ${pos.san(g.moves[_at])}, their move' : '${resultWords(g)} after ${(g.moves.length + 1) ~/ 2} moves',
                    style: t.titleLarge,
                  ),
                const SizedBox(height: 16),
                Text(bad.isEmpty ? 'No big mistakes in this game.' : 'Turning points', style: t.titleMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final n in bad)
                    ActionChip(
                      backgroundColor: n.ply == _at ? l.ink : l.card,
                      side: BorderSide(color: l.line),
                      label: Text(
                        '${_number(n.ply)} ${_line[n.ply].san(g.moves[n.ply])}',
                        style: t.bodyMedium!.copyWith(color: n.ply == _at ? l.ground : l.bad, fontWeight: FontWeight.w600),
                      ),
                      onPressed: () => _go(n.ply),
                    ),
                ]),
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
