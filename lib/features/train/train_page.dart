import 'package:flutter/material.dart';

import '../../core/endings.dart';
import '../../core/puzzles.dart';
import '../../core/repertoire.dart';
import '../../core/rules.dart';
import '../../core/store.dart';
import '../../core/today.dart';
import '../../main.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../climb/climb_page.dart';
import '../games/bring_page.dart';
import '../games/look_through.dart';
import '../play/play_page.dart';
import '../settings/home_screen_card.dart';
import 'exercise_page.dart';

Future<void> trainPack(BuildContext context, {Opening? opening, Phase? phase}) async {
  final p = (await Pack.load()).pick(Store.it, opening: opening, phase: phase);
  if (context.mounted) await Navigator.push(context, page(ExercisePage.pack(p)));
}

/// Ten things, ready to go: what's due, then puzzles.
Future<void> startToday(BuildContext context) async {
  final d = Today(Store.it), p = d.pick(await Pack.load());
  if (!context.mounted) return;
  await Navigator.push(context, page<void>(ExercisePage([
    for (final x in d.mistakes) Exercise.mine(x),
    for (final (o, x) in d.lines) Exercise.drill(o, x),
    for (final x in p) Exercise.pack(x),
  ], today: true)));
}

class TrainPage extends StatelessWidget {
  const TrainPage({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final s = Store.it, t = context.type, due = s.due.length, yours = s.yours, march = marchOf(s.solved), n = due > 10 ? 10 : due;
      final lines = [for (final o in yours) for (final d in o.drills) if (s.drillIsDue('${o.id}/${d.name}')) Exercise.drill(o, d)];
      final known = endings.where((e) => s.endingKnown(e.id)).length, again = endings.where((e) => s.endingIsDue(e.id)).toList();
      final ending = again.firstOrNull ?? endings.where((e) => !s.endingKnown(e.id)).firstOrNull;
      return PageColumn(children: [
        const TabTitle('Train'),
        const SizedBox(height: 12),
        const _TodayCard(),
        const SizedBox(height: 18),
        const ClimbCard(),
        const HomeScreenCard(),
        AreaCard(
          Area.mistakes, title: 'Your mistakes',
          text: s.mine.isEmpty ? 'Play a game. What you miss turns into puzzles here.' : due == 0 ? '${s.mine.length} saved, none due today.' : '$due due of ${s.mine.length} saved.',
          go: due == 0 ? null : 'Solve $n', onGo: () => Navigator.push(context, page<void>(ExercisePage.mine(s.due.take(10).toList()))),
          child: (LookThrough.it?.left ?? 0) > 0 ? const LookStatus() : null,
        ),
        AreaCard(
          Area.openings, title: 'Openings', onTap: () => Navigator.push(context, page<void>(const OpeningsPage())),
          text: yours.isEmpty ? 'Choose the ones you play, and learn their lines.' : '${yours.length} of yours. ${lines.isEmpty ? 'Lines up to date.' : '${lines.length} ${lines.length == 1 ? 'line' : 'lines'} to learn.'}',
          go: yours.isEmpty ? 'Choose openings' : lines.isEmpty ? null : 'Learn ${lines.length > 3 ? 3 : lines.length}',
          onGo: () => Navigator.push(context, page<void>(yours.isEmpty ? const OpeningsPage() : ExercisePage(lines.take(3).toList()))),
        ),
        AreaCard(
          Area.endings, title: 'Endings', onTap: () => Navigator.push(context, page<void>(const EndingsPage([]))),
          text: '$known of ${endings.length} known. ${again.isEmpty ? 'Play them out against best defence.' : '${again.length} to repeat.'}',
          go: ending == null ? null : again.isEmpty ? 'Play one' : 'Repeat one', onGo: () => playOn(context, ending!.fen, white: ending.white, ending: ending),
        ),
        AreaCard(
          Area.puzzles, title: 'Puzzles', text: 'Close to your level, now ${s.rating}.', go: 'Start 8', onGo: () => trainPack(context),
          child: Wrap(spacing: 8, runSpacing: 8, children: [for (final p in Phase.values) Btn(p.label, () => trainPack(context, phase: p), quiet: true)]),
        ),
        const SizedBox(height: 12),
        March(march.rank, height: 110),
        const SizedBox(height: 8),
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
      ]);
    },
  );
}

/// The one thing to tap when you don't want to choose.
class _TodayCard extends StatelessWidget {
  const _TodayCard();
  @override
  Widget build(BuildContext context) {
    const on = Color(0xFFFFF7E9);
    final s = Store.it, t = context.type, d = Today(s), n = s.daysThisWeek;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(color: Area.play.color, shape: const CutBorder(cut: 24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.trainedToday ? 'Done for today. More?' : 'Today’s training', style: t.titleLarge!.copyWith(fontSize: 30, color: on)),
        const SizedBox(height: 4),
        Text('About ten minutes: ${d.words}', style: t.bodyLarge!.copyWith(color: on)),
        const SizedBox(height: 12),
        Row(children: [
          Btn('Start', () => startToday(context)),
          const SizedBox(width: 14),
          if (n > 0) Expanded(child: Text('You trained on $n of the last 7 days.', style: t.bodyMedium!.copyWith(color: on))),
        ]),
      ]),
    );
  }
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
        appBar: areaBar(context, Area.openings, o.name, sub: 'You play ${o.white ? 'White' : 'Black'}'),
        body: PageColumn(children: [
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
          const SizedBox(height: 14),
          Text('Play out the endings to know', style: t.titleMedium),
          const SizedBox(height: 8),
          for (final e in endingsFor(o)) Padding(padding: const EdgeInsets.only(bottom: 6), child: EndingRow(e)),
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

/// Your openings with their lines, then all the others to add.
class OpeningsPage extends StatelessWidget {
  const OpeningsPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Store.it,
    builder: (context, _) {
      final s = Store.it, t = context.type, yours = s.yours;
      return Scaffold(
        appBar: areaBar(context, Area.openings, 'Openings'),
        body: PageColumn(children: [
          if (yours.isNotEmpty) ...[
            Text('Yours', style: t.headlineLarge),
            const SizedBox(height: 10),
            for (final o in yours) ...[_OpeningRow(o), const SizedBox(height: 8)],
            const SizedBox(height: 20),
          ],
          Text(yours.isEmpty ? 'What do you usually play?' : 'Add or remove', style: yours.isEmpty ? t.headlineLarge : t.titleLarge),
          const SizedBox(height: 6),
          Text('Tick as many as you like. Openings from your games are added by themselves.', style: t.bodyMedium),
          for (final g in groups) ...[
            const SizedBox(height: 18),
            Text(g, style: t.titleMedium),
            const SizedBox(height: 8),
            Picks<Opening>(
              options: {for (final o in openings.where((o) => o.group == g)) o: o.name},
              chosen: (o) => s.picked.contains(o.id),
              onPick: (o) {
                s.picked.contains(o.id) ? s.picked.remove(o.id) : s.picked.add(o.id);
                s.saveYou();
              },
            ),
          ],
        ]),
      );
    },
  );
}
