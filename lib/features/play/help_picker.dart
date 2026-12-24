import 'package:flutter/material.dart';

import '../../core/store.dart';
import '../../ui/board.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';

/// What the board tells you on your turn: your guess first, good paths, a trap among them, or
/// nothing.
class HelpPicker extends StatelessWidget {
  const HelpPicker({super.key, this.onPick});
  final VoidCallback? onPick;

  static const words = {
    Help.guess: ('Guess first', 'Make your move, then see if it was one of the good ones.'),
    Help.paths: ('Good paths', 'Two or three good moves, and where they lead.'),
    Help.trap: ('One of these is a trap', 'One path looks good and loses. Find it before you move.'),
    Help.off: ('On my own', 'No paths until you ask.'),
  };

  @override
  Widget build(BuildContext context) {
    final s = Store.it, l = context.look, t = context.type;
    return Column(children: [
      for (final e in words.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Sheet(
            selected: s.help == e.key,
            color: s.help == e.key ? l.ink : l.card,
            onTap: () {
              s
                ..help = e.key
                ..saveYou();
              onPick?.call();
            },
            child: Row(children: [
              ExcludeSemantics(child: SizedBox(
                width: 58, height: 32,
                child: switch (e.key) {
                  Help.off => const Center(child: PieceIcon('p', white: true, size: 36)),
                  Help.guess => const Stack(children: [
                    PieceIcon('p', size: 32),
                    Positioned(left: 27, child: PathBadge(0, size: 30)),
                  ]),
                  _ => Stack(children: [
                    for (var i = 0; i < (e.key == Help.trap ? 2 : 3); i++) Positioned(left: i * 14, child: PathBadge(i, size: 30)),
                    if (e.key == Help.trap)
                      Positioned(right: 0, bottom: 0, child: Text('?', style: t.titleLarge!.copyWith(fontSize: 34, height: 1, color: s.help == e.key ? l.ground : l.bad))),
                  ]),
                },
              )),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.value.$1, style: t.titleMedium!.copyWith(color: s.help == e.key ? l.ground : l.ink)),
                  Text(e.value.$2, style: t.bodySmall!.copyWith(color: s.help == e.key ? l.ground.withValues(alpha: .85) : l.soft)),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}
