import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/climb.dart';
import '../../core/endings.dart';
import '../../core/repertoire.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../../ui/scene.dart';
import '../climb/climb_page.dart';
import '../games/bring_page.dart';
import '../train/exercise_page.dart';
import '../train/train_page.dart';
import 'game.dart';
import 'help_picker.dart';
import 'play_page.dart';

/// Your opponents climb like the pieces do.
const levelPieces = ['p', 'n', 'b', 'r', 'q', 'k', 'k'];

enum Side {
  white('White'),
  black('Black'),
  either('Either');

  const Side(this.label);
  final String label;
}

/// What the next game will be. Kept while the app is open.
class NextGame {
  Side side = Side.white;
  Opening? practise;
  bool get white => practise?.white ?? switch (side) { Side.white => true, Side.black => false, Side.either => Random().nextBool() };
  String get words => practise != null
      ? '${practise!.name}, you play ${practise!.white ? 'White' : 'Black'}'
      : side == Side.either ? 'White or Black, by chance' : 'You play ${side.label}';
}

/// Home: the poster, and one big thing to do.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key, required this.shape, required this.onTrain});
  final HomeShape shape;
  final VoidCallback onTrain;
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final _next = NextGame();
  final _scene = GlobalKey<SceneState>();
  bool _going = false;
  Store get s => Store.it;

  Future<void> _go(Widget to) async {
    if (_going) return;
    _going = true;
    await _scene.currentState?.take();
    if (!mounted) return;
    final back = Navigator.push(context, page<void>(to));
    await back;
    _going = false;
    _scene.currentState?.reset();
    if (mounted) setState(() {});
  }

  void _start() => _go(PlayPage(white: _next.white, level: s.level, practise: _next.practise));

  void _resume(Json c) => _go(PlayPage(white: c['w'] as bool, level: c['l'] as int, practise: openingById('${c['o']}'), resume: c, from: c['f'] as String?, ending: endingById(c['e'] as String?)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) {
      final shape = widget.shape, c = s.current, t = context.type;
      final running = c != null && (c['m'] as String).isNotEmpty ? c : null;
      final moves = running == null ? 0 : ((running['m'] as String).split(' ').length + 1) ~/ 2, due = s.due.length;
      // The first visit: just play, or start from what you already do.
      final fresh = running == null && s.games.isEmpty && s.brought.isEmpty && s.picked.isEmpty;
      final roomy = shape.wide && shape.h > 620;
      final next = running == null ? s.level : running['l'] as int;
      final actions = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Sheet(
          padding: roomy ? const EdgeInsets.fromLTRB(14, 14, 20, 14) : const EdgeInsets.fromLTRB(10, 8, 14, 8),
          onTap: () async {
            await Navigator.push(context, page<void>(ChooseGame(_next)));
            if (mounted) setState(() {});
          },
          child: Row(children: [
            Portrait(next, size: roomy ? 84 : 52),
            SizedBox(width: roomy ? 16 : 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(levels[next].name, style: roomy ? t.headlineLarge : t.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(running == null ? _next.words : 'Your game, move $moves', style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            Text('Change', style: t.titleMedium!.copyWith(fontSize: 15)),
          ]),
        ),
        SizedBox(height: roomy ? 14 : 10),
        Btn(running == null ? 'Play' : 'Carry on', running == null ? _start : () => _resume(running), wide: true, big: true, color: Look.red),
        const SizedBox(height: 8),
        if (fresh)
          Row(children: [
            Expanded(child: Btn('Bring my games', () => Navigator.push(context, page<void>(const BringPage())), quiet: true)),
            const SizedBox(width: 8),
            Expanded(child: Btn('Pick openings', () => Navigator.push(context, page<void>(const PickOpenings())), quiet: true)),
          ])
        else Row(children: [
          if (running != null) ...[Expanded(child: Btn('New game', _start, quiet: true)), const SizedBox(width: 8)],
          Expanded(
            child: due > 0
                ? Btn('$due ${due == 1 ? 'puzzle' : 'puzzles'} due', () => _train(), quiet: true)
                : s.stage >= 0 && running == null ? _climb() : Btn('Train', widget.onTrain, quiet: true),
          ),
          if (due > 0 && s.stage >= 0 && running == null) ...[const SizedBox(width: 8), Expanded(child: _climb())],
        ]),
      ]);
      final march = marchOf(s.solved), left = march.rank == 8 ? 6 : 8 - march.rank;
      final progress = Sheet(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        onTap: widget.onTrain,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(march.rank == 8 ? 'Your pawn is crowned' : left == 1 ? 'One puzzle to a crown' : '$left puzzles to a crown', style: t.titleLarge),
          const SizedBox(height: 10),
          March(march.rank, height: 140),
        ]),
      );
      return Stack(fit: StackFit.expand, children: [
        Scene(key: _scene, shape: shape),
        if (shape.wide)
          Positioned.fromRect(
            rect: Rect.fromLTRB(shape.land.left + 80, 0, shape.land.right, shape.h),
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    actions,
                    if (roomy) ...[const SizedBox(height: 28), progress],
                  ]),
                ),
              ),
            ),
          )
        else
          Positioned(
            left: max(16, (shape.w - 480) / 2), right: max(16, (shape.w - 480) / 2), top: shape.h + 10, height: HomeShape.panel - 16,
            child: actions,
          ),
      ]);
    },
  );

  Widget _climb() => Btn(stages[s.stage].last ? 'Your climb' : 'Climb to ${stages[s.stage].to}', () => Navigator.push(context, page<void>(const ClimbPage())), quiet: true);

  void _train() => Navigator.push(context, page<void>(ExercisePage.mine(s.due.take(10).toList())));
}

/// An opponent on a square of the board.
class Portrait extends StatelessWidget {
  const Portrait(this.level, {super.key, this.size = 48});
  final int level;
  final double size;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.look.dark,
    child: SizedBox.square(
      dimension: size,
      child: level == 6
          // The master brings the queen.
          ? Stack(children: [
              Positioned(left: -size * .08, child: PieceIcon('q', size: size * .86)),
              Positioned(right: -size * .06, bottom: 0, child: PieceIcon('k', size: size * .86)),
            ])
          : Center(child: PieceIcon(levelPieces[level], size: size * .92)),
    ),
  );
}

/// Who you play, which side, and what you want to practise.
class ChooseGame extends StatefulWidget {
  const ChooseGame(this.next, {super.key});
  final NextGame next;
  @override
  State<ChooseGame> createState() => _ChooseGameState();
}

class _ChooseGameState extends State<ChooseGame> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final s = Store.it, t = context.type, l = context.look, n = widget.next, yours = s.yours;
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48),
        body: Column(children: [
          Expanded(
            child: PageColumn(width: 560, children: [
              Text('Your next game', style: t.headlineLarge),
              const SizedBox(height: 18),
              for (final (i, x) in levels.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _Opponent(i, x, chosen: i == s.level, onTap: () {
                    s.level = i;
                    s.saveYou();
                  }),
                ),
              const SizedBox(height: 20),
              Text('You play', style: t.titleLarge),
              const SizedBox(height: 10),
              Picks<Side>(
                options: {for (final x in Side.values) x: x.label},
                chosen: (x) => n.practise == null ? x == n.side : (x == Side.white) == n.practise!.white && x != Side.either,
                onPick: (x) => setState(() => n
                  ..side = x
                  ..practise = null),
              ),
              const SizedBox(height: 24),
              Text('On your turn', style: t.titleLarge),
              const SizedBox(height: 10),
              const HelpPicker(),
              if (yours.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('Practise an opening', style: t.titleLarge),
                const SizedBox(height: 4),
                Text('The computer plays into it.', style: t.bodySmall),
                const SizedBox(height: 10),
                Picks<Opening?>(
                  options: {null: 'Any', for (final o in yours) o: o.name},
                  chosen: (o) => o == n.practise,
                  onPick: (o) => setState(() => n.practise = o),
                ),
              ],
            ]),
          ),
          ColoredBox(
            color: l.ground,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(max(16, (MediaQuery.sizeOf(context).width - 560) / 2), 8, max(16, (MediaQuery.sizeOf(context).width - 560) / 2), 12),
                child: Btn('Play ${levels[s.level].name}', () => Navigator.pushReplacement(context, page<void>(PlayPage(white: n.white, level: s.level, practise: n.practise))), wide: true, big: true, color: Look.red),
              ),
            ),
          ),
        ]),
      );
    },
  );
}

class _Opponent extends StatelessWidget {
  const _Opponent(this.i, this.x, {required this.chosen, required this.onTap});
  final int i;
  final Level x;
  final bool chosen;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look, won = Store.it.games.where((g) => g.level == i && g.result == 'won' && g.start == null).length;
    return Sheet(
      selected: chosen, onTap: onTap,
      color: chosen ? l.ink : l.card,
      // Each stands a step further in: a staircase up to the king.
      padding: EdgeInsets.fromLTRB(8.0 + i * 9, 5, 14, 5),
      child: Row(children: [
        Portrait(i, size: 46),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.name, style: t.titleMedium!.copyWith(color: chosen ? l.ground : l.ink)),
            Text(x.about, style: t.bodySmall!.copyWith(color: chosen ? l.ground.withValues(alpha: .85) : l.soft)),
          ]),
        ),
        if (won > 0) ...[
          Text('$won', style: t.titleMedium!.copyWith(color: chosen ? l.ground : l.ink)),
          const SizedBox(width: 4),
          Semantics(label: won == 1 ? 'win' : 'wins', child: const Crown(size: 24)),
        ],
      ]),
    );
  }
}
