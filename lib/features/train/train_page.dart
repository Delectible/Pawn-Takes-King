import 'package:flutter/material.dart';

import '../../core/puzzles.dart';
import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../climb/climb_page.dart';
import '../games/bring_page.dart';
import 'exercise_page.dart';

Future<void> trainPack(BuildContext context, {Opening? opening, Phase? phase}) async {
  final p = (await Pack.load()).pick(Store.it, opening: opening, phase: phase);
  if (context.mounted) await Navigator.push(context, page(ExercisePage.pack(p)));
}

class TrainPage extends StatelessWidget {
  const TrainPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final s = Store.it, t = context.type, due = s.due, yours = s.yours, march = marchOf(s.solved);
      return PageColumn(children: [
        Text('Train', style: t.headlineLarge),
        const SizedBox(height: 14),
        const ClimbCard(),
        const SizedBox(height: 22),
        March(march.rank, height: 118),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Text(
              march.rank == 8 ? 'Crowned! The next pawn starts with your next puzzle.' : 'Every puzzle you solve is a step. ${8 - march.rank == 1 ? 'One more' : '${8 - march.rank} more'} to a crown.',
              style: t.bodyMedium,
            ),
          ),
          if (march.crowns > 0) ...[
            const SizedBox(width: 12),
            Text('${march.crowns}', style: t.titleLarge),
            const SizedBox(width: 5),
            Semantics(label: march.crowns == 1 ? 'crown' : 'crowns', child: const Crown(size: 28)),
          ],
        ]),
        const SizedBox(height: 18),
        _Card(
          title: 'Puzzles from your games',
          text: s.mine.isEmpty
              ? 'Play a game. Your real mistakes turn into puzzles here.'
              : due.isEmpty ? '${s.mine.length} saved, none due today.' : '${due.length} due of ${s.mine.length} saved.',
          action: due.isEmpty ? null : ('Solve ${due.length > 10 ? 10 : due.length}', () => Navigator.push(context, page(ExercisePage.mine(due.take(10).toList())))),
        ),
        const Padding(padding: EdgeInsets.only(top: 12), child: LookStatus()),
        const SizedBox(height: 26),
        Row(children: [
          Expanded(child: Text('Your openings', style: t.titleLarge)),
          Btn(yours.isEmpty ? 'Choose' : 'Change', () => Navigator.push(context, page(const PickOpenings())), quiet: true),
        ]),
        const SizedBox(height: 10),
        if (yours.isEmpty)
          ...[
          Text('Choose the ones you play, or bring in games you’ve played: the ones you use show up here by themselves.', style: t.bodyLarge),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Bring my games', () => Navigator.push(context, page<void>(const BringPage())))),
        ]
        else
          for (final o in yours) ...[_OpeningRow(o), const SizedBox(height: 8)],
        const SizedBox(height: 26),
        Row(children: [
          Expanded(child: Text('Endings to know', style: t.titleLarge)),
          Btn('Play them out', () => Navigator.push(context, page(const EndingsPage([]))), quiet: true),
        ]),
        const SizedBox(height: 26),
        Text('Mixed puzzles', style: t.titleLarge),
        const SizedBox(height: 4),
        Text('Close to your puzzle level, now ${s.rating}.', style: t.bodySmall),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Btn('Any phase', () => trainPack(context)),
          for (final p in Phase.values) Btn(p.label, () => trainPack(context, phase: p), quiet: true),
        ]),
      ]);
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.text, this.action});
  final String title, text;
  final (String, VoidCallback)? action;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: ShapeDecoration(color: context.look.card, shape: const CutBorder(cut: 20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(title, style: context.type.titleLarge),
      const SizedBox(height: 4),
      Text(text, style: context.type.bodyLarge),
      if (action != null) ...[
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerLeft, child: Btn(action!.$1, action!.$2, color: Look.red)),
      ],
    ]),
  );
}

class _OpeningRow extends StatelessWidget {
  const _OpeningRow(this.o);
  final Opening o;
  @override
  Widget build(BuildContext context) {
    final s = Store.it, l = context.look, n = s.playedCount(o);
    final due = o.drills.where((d) => s.drillIsDue('${o.id}/${d.name}')).length;
    return Material(
      color: l.card,
      shape: const CutBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, page(OpeningPage(o))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            ColoredBox(color: l.dark, child: PieceIcon('p', white: o.white, size: 40)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.name, style: context.type.titleMedium),
                Text(
                  '${o.white ? 'As White' : 'As Black'}${n == 0 ? '' : ', $n ${n == 1 ? 'game' : 'games'}, ${s.wonWith(o)} won'}. '
                  '${due == 0 ? 'Lines up to date' : '$due ${due == 1 ? 'line' : 'lines'} to learn'}',
                  style: context.type.bodySmall,
                ),
                const SizedBox(height: 6),
                SmallMarch(s.rankOfOpening(o)),
              ]),
            ),
            Icon(Icons.chevron_right, color: l.soft),
          ]),
        ),
      ),
    );
  }
}

/// One opening: its lines, the middlegame it gives, its endings.
class OpeningPage extends StatelessWidget {
  const OpeningPage(this.o, {super.key});
  final Opening o;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final s = Store.it, t = context.type, l = context.look;
      final mine = s.mine.where((p) => p.opening == o.id).toList();
      final due = o.drills.where((d) => s.drillIsDue('${o.id}/${d.name}')).toList();
      void drill(List<Drill> d) => Navigator.push(context, page(ExercisePage([for (final x in d) Exercise.drill(o, x)])));
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48),
        body: PageColumn(children: [
          Text(o.name, style: t.headlineLarge),
          Text('You play ${o.white ? 'White' : 'Black'}', style: t.bodySmall),
          const SizedBox(height: 14),
          March(s.rankOfOpening(o), height: 96),
          const SizedBox(height: 6),
          Text('A line that comes back right three times is yours. Learn them all to crown the opening.', style: t.bodySmall),
          const SizedBox(height: 22),
          Text('Opening', style: t.titleLarge),
          const SizedBox(height: 8),
          for (final d in o.drills)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Material(
                color: l.card,
                shape: const CutBorder(),
                child: ListTile(
                  shape: const CutBorder(),
                  title: Text(d.name, style: t.titleMedium),
                  subtitle: Text(d.san, style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Icon(due.contains(d) ? Icons.play_arrow : Icons.check, color: due.contains(d) ? l.ink : l.good),
                  onTap: () => drill([d]),
                ),
              ),
            ),
          if (due.length > 1) ...[const SizedBox(height: 4), Align(alignment: Alignment.centerLeft, child: Btn('Learn all ${due.length}', () => drill(due)))],
          const SizedBox(height: 26),
          Text('Middlegame', style: t.titleLarge),
          const SizedBox(height: 6),
          Text(o.plan, style: t.bodyLarge),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Train middlegame puzzles', () => trainPack(context, opening: o, phase: Phase.middle))),
          const SizedBox(height: 26),
          Text('Ending', style: t.titleLarge),
          const SizedBox(height: 6),
          Text(o.ending, style: t.bodyLarge),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Train ending puzzles', () => trainPack(context, opening: o, phase: Phase.ending))),
          const SizedBox(height: 26),
          Text('Traps and tactics', style: t.titleLarge),
          const SizedBox(height: 6),
          Text('Puzzles from the first moves of this opening.', style: t.bodyLarge),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Train opening puzzles', () => trainPack(context, opening: o, phase: Phase.opening), quiet: true)),
          if (mine.isNotEmpty) ...[
            const SizedBox(height: 26),
            Text('From your games', style: t.titleLarge),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Btn('Solve ${mine.length > 10 ? 10 : mine.length} of yours', () => Navigator.push(context, page(ExercisePage.mine(mine.take(10).toList())))),
            ),
          ],
        ]),
      );
    },
  );
}

class PickOpenings extends StatelessWidget {
  const PickOpenings({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final s = Store.it, t = context.type;
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48),
        body: PageColumn(children: [
          Text('What do you usually play?', style: t.headlineLarge),
          const SizedBox(height: 6),
          Text('Pick as many as you like. Openings you play in games are added by themselves.', style: t.bodyLarge),
          for (final g in groups) ...[
            const SizedBox(height: 24),
            Text(g, style: t.titleLarge),
            const SizedBox(height: 10),
            Picks<Opening>(
              options: {for (final o in openings.where((o) => o.group == g)) o: o.name},
              chosen: (o) => s.picked.contains(o.id),
              onPick: (o) {
                s.picked.contains(o.id) ? s.picked.remove(o.id) : s.picked.add(o.id);
                s.saveYou();
              },
            ),
          ],
          const SizedBox(height: 28),
          Btn('Done', () => Navigator.pop(context), wide: true),
        ]),
      );
    },
  );
}
