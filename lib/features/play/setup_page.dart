import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/board.dart';
import '../../ui/look.dart';
import 'game.dart';
import 'play_page.dart';

enum Side { white, black, either }

class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  Side _side = Side.white;
  Opening? _practise;
  Store get s => Store.it;

  void _start() {
    final white = _practise?.white ?? switch (_side) { Side.white => true, Side.black => false, Side.either => Random().nextBool() };
    Navigator.push(context, page(PlayPage(white: white, level: s.level, practise: _practise)));
  }

  void _resume(Json c) => Navigator.push(
    context,
    page(PlayPage(white: c['w'] as bool, level: c['l'] as int, practise: openingById('${c['o']}'), resume: c)),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) {
      final t = context.type, c = s.current, yours = s.yours;
      final form = [
        Row(children: [
          Image.asset('assets/data/mark.png', width: 44, height: 44),
          const SizedBox(width: 12),
          Expanded(child: Text('Pawn Takes King', style: t.headlineLarge!.copyWith(fontSize: 30))),
        ]),
        const SizedBox(height: 10),
        Text('Play the computer. On each move you’ll see two or three good paths and where they lead.', style: t.bodyLarge),
        if (c != null && (c['m'] as String).isNotEmpty) ...[
          const SizedBox(height: 18),
          Btn('Carry on your game against ${levels[c['l'] as int].name}', () => _resume(c), wide: true),
        ],
        const SizedBox(height: 24),
        Text('Opponent', style: t.titleLarge),
        const SizedBox(height: 10),
        Picks<int>(
          options: {for (final (i, l) in levels.indexed) i: l.name},
          chosen: (i) => i == s.level,
          onPick: (i) {
            s.level = i;
            s.saveYou();
          },
        ),
        const SizedBox(height: 8),
        Text('${levels[s.level].about}.', style: t.bodySmall),
        const SizedBox(height: 22),
        Text('You play', style: t.titleLarge),
        const SizedBox(height: 10),
        Picks<Side>(
          options: const {Side.white: 'White', Side.black: 'Black', Side.either: 'Either'},
          chosen: (x) => _practise == null ? x == _side : (x == Side.white) == _practise!.white && x != Side.either,
          onPick: (x) => setState(() {
            _side = x;
            _practise = null;
          }),
        ),
        if (yours.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text('Practise an opening', style: t.titleLarge),
          const SizedBox(height: 4),
          Text('The computer plays into it.', style: t.bodySmall),
          const SizedBox(height: 10),
          Picks<Opening?>(
            options: {null: 'Any', for (final o in yours) o: o.name},
            chosen: (o) => o == _practise,
            onPick: (o) => setState(() => _practise = o),
          ),
        ],
      ];
      final start = Btn('Start a game', _start, wide: true, color: Look.red);
      return LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 920 || box.maxHeight < 560) {
          // Always in reach, however long the choices get.
          final side = max(16.0, (box.maxWidth - 560) / 2);
          return Column(children: [
            Expanded(child: PageColumn(width: 560, children: form)),
            Padding(padding: EdgeInsets.fromLTRB(side, 8, side, 12), child: start),
          ]);
        }
        final d = (_practise ?? openings.first).drills.first;
        final pos = d.moves.fold(Pos.start(), (Pos p, m) => p.play(m));
        final size = min(box.maxHeight - 64, box.maxWidth - 480 - 80);
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          SizedBox(
            width: 480,
            child: Column(children: [
              Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(32, 32, 8, 16), children: form)),
              Padding(padding: const EdgeInsets.fromLTRB(32, 8, 8, 32), child: start),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: SizedBox.square(
              dimension: size,
              child: ExcludeSemantics(child: Board(pos: pos, whiteBelow: _practise?.white ?? _side != Side.black)),
            ),
          ),
        ]);
      });
    },
  );
}
