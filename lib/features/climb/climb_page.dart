import 'package:flutter/material.dart';

import '../../core/book.dart';
import '../../core/bring.dart';
import '../../core/climb.dart';
import '../../core/endings.dart';
import '../../core/net.dart' if (dart.library.js_interop) '../../core/net_web.dart';
import '../../core/puzzles.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../../ui/swipe.dart';
import '../games/bring_page.dart';
import '../games/look_through.dart';
import '../play/play_page.dart';
import '../play/setup_page.dart';
import '../train/exercise_page.dart';
import '../train/train_page.dart';
import 'rating_chart.dart';

String paceName(String key) => switch (key.split('/').last) { 'rapid' => 'Rapid', 'blitz' => 'Blitz', _ => 'Bullet' };

/// Starts a step of the plan.
Future<void> doStep(BuildContext context, Stage g, ClimbStep x) async {
  final s = Store.it, left = x.need - doneIn(s, g, x), n = left.clamp(5, 8);
  Widget? to;
  switch (x.kind) {
    case Kind.puzzles:
      final p = (await Pack.load()).pick(s, themes: x.themes, count: n);
      to = ExercisePage([for (final q in p) Exercise.pack(q, step: x.id)]);
    case Kind.mine:
      final all = [...s.due, ...s.mine.where((p) => p.due.isAfter(s.now())).toList()..sort((a, b) => a.due.compareTo(b.due))];
      to = all.isEmpty ? const BringPage() : ExercisePage([for (final p in all.take(n)) Exercise.mine(p, step: x.id)]);
    case Kind.lines:
      final all = [for (final o in s.yours) for (final d in o.drills) if ((s.drillBox['${o.id}/${d.name}'] ?? 0) == 0) Exercise.drill(o, d)];
      to = s.yours.isEmpty || all.isEmpty ? const PickOpenings() : ExercisePage(all.take(3).toList());
    case Kind.ends:
      to = EndingsPage(x.ends);
    case Kind.clean:
      to = ChooseGame(NextGame());
  }
  if (context.mounted) await Navigator.push(context, page<void>(to));
}

/// Your rating, the range you're in, and the way to the next one.
class ClimbPage extends StatefulWidget {
  const ClimbPage({super.key});
  @override
  State<ClimbPage> createState() => _ClimbPageState();
}

class _ClimbPageState extends State<ClimbPage> {
  bool _busy = false;
  String? _said;
  int? _see;
  Store get s => Store.it;

  @override
  void initState() {
    super.initState();
    // Asks the site by itself, but not each time you look.
    final at = s.site['at'] as int? ?? 0;
    if (s.name.isNotEmpty && s.now().millisecondsSinceEpoch - at > 3 * 3600 * 1000) SwipeRoute.done.then((_) => mounted ? _update() : null).ignore();
  }

  Future<void> _update() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _said = 'Asking Chess.com…';
    });
    String? say;
    try {
      Book? book;
      try {
        book = await Book.load();
      } catch (e) {
        debugPrint('book: $e');
      }
      final r = await sync(s, s.name, getText, book: book, say: (t) => mounted ? setState(() => _said = t) : null);
      say = r.added == 0 ? 'No new games. Chess.com can take an hour or more to publish one.' : '${r.added} new ${r.added == 1 ? 'game' : 'games'}.';
      LookThrough.it?.run().ignore();
    } on NetFail {
      say = 'Chess.com didn’t answer. This is what I knew last.';
    } catch (e) {
      debugPrint('sync: $e');
      say = 'Chess.com sent something unexpected. This is what I knew last.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _said = say;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48),
    body: ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final t = context.type, at = s.stage, weak = Weak(s);
        final see = (_see ?? at).clamp(-1, stages.length - 1);
        return PageColumn(children: [
          Text('Your climb', style: t.headlineLarge),
          const SizedBox(height: 14),
          if (s.ratings.isNotEmpty) _rating(context) else ..._ask(context),
          if (see >= 0) ...[
            const SizedBox(height: 28),
            ..._stage(context, stages[see], see, weak),
            const SizedBox(height: 28),
            ..._shows(context, weak),
            const SizedBox(height: 28),
            Text('All ranges', style: t.titleLarge),
            const SizedBox(height: 4),
            Text('Your rating moves you up. Look ahead if you like.', style: t.bodySmall),
            const SizedBox(height: 10),
            Picks<int>(
              options: {for (final (i, g) in stages.indexed) i: i == at ? '${g.name}, you' : g.name},
              chosen: (i) => i == see,
              onPick: (i) => setState(() => _see = i),
            ),
          ],
        ]);
      },
    ),
  );

  List<Widget> _ask(BuildContext context) => [
    Text('Bring in your Chess.com games and your rating is kept here, with a plan for the next range.', style: context.type.bodyLarge),
    const SizedBox(height: 12),
    Align(alignment: Alignment.centerLeft, child: Btn('Connect Chess.com', () => Navigator.push(context, page<void>(const BringPage())), color: Look.red)),
    const SizedBox(height: 22),
    Text('Or say how strong you are', style: context.type.titleLarge),
    const SizedBox(height: 10),
    Picks<int>(
      options: {for (final g in stages) g.from: g.name},
      chosen: (f) => s.told > 0 && stageAt(s.told) == stageAt(f),
      onPick: (f) {
        setState(() => _see = null);
        s.tell(f + 100);
      },
    ),
  ];

  Widget _rating(BuildContext context) {
    final t = context.type, l = context.look, p = s.ratings, key = s.climbing!, now = p.last.$2;
    final short = key.split('/').last, g = stages[s.stage], goal = g.last ? null : g.to;
    final month = s.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    final then = p.where((x) => x.$1 <= month).lastOrNull ?? p.first, d = now - then.$2;
    final best = (s.site['best'] as Json?)?[short] as int?, rec = ((s.site['record'] as Json?)?[short] as List<dynamic>?)?.cast<int>();
    final puzzles = s.site['puzzles'] as int?;
    final up = s.stageSince > 0 && s.now().millisecondsSinceEpoch - s.stageSince < 7 * 24 * 3600 * 1000;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(color: l.card, shape: const CutBorder(cut: 20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (s.paces.length > 1) ...[
          Picks<String>(options: {for (final k in s.paces) k: paceName(k)}, chosen: (k) => k == key, onPick: (k) {
            setState(() => _see = null);
            s.climbIn(k);
          }),
          const SizedBox(height: 14),
        ],
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$now', style: t.headlineLarge!.copyWith(fontSize: 64)),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(paceName(key), style: t.titleMedium),
                if (p.length > 1)
                  Text(d == 0 ? 'Same as on ${dayOf(then.$1)}' : '${d.abs()} ${d > 0 ? 'up' : 'down'} since ${dayOf(then.$1)}', style: t.bodyMedium!.copyWith(color: d < 0 ? l.bad : d > 0 ? l.good : l.soft)),
              ]),
            ),
          ),
          if (up) const Crown(size: 40),
        ]),
        const SizedBox(height: 4),
        Text(
          '${up && now >= g.from ? 'You reached ${g.from}! ' : ''}${goal == null ? 'The top range. Keep it.' : '${goal - now} ${goal - now == 1 ? 'point' : 'points'} to $goal.'}',
          style: t.titleLarge,
        ),
        if (p.length > 1) ...[const SizedBox(height: 10), RatingChart(p, goal: goal)],
        const SizedBox(height: 10),
        Text(
          [
            if (best != null) 'Best: $best.',
            if (rec != null) '${rec[0]} won, ${rec[1]} lost, ${rec[2]} drawn.',
            if (puzzles != null) 'Best puzzle rating: $puzzles.',
          ].join(' '),
          style: t.bodyMedium,
        ),
        if (s.name.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(_said ?? 'Last asked on ${dayOf(s.site['at'] as int? ?? p.last.$1)}.', style: t.bodySmall),
              ),
            ),
            const SizedBox(width: 10),
            Btn('Update', _busy ? null : _update, quiet: true),
          ]),
        ],
      ]),
    );
  }

  List<Widget> _stage(BuildContext context, Stage g, int i, Weak weak) {
    final t = context.type, l = context.look, yours = i == s.stage, share = shareOf(s, g);
    final next = yours ? nextStep(s, g, weak) : null, all = g.steps.every((x) => doneIn(s, g, x) >= x.need);
    return [
      Text(g.last ? 'Staying above ${g.from}' : 'The way to ${g.to}', style: t.headlineLarge),
      const SizedBox(height: 8),
      March(2 + (share * 6).floor(), height: 100, label: '${(share * 100).round()} percent of this plan done'),
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        const Guide(size: 58),
        const SizedBox(width: 8),
        Expanded(child: Text(g.habit, style: t.titleMedium)),
      ]),
      const SizedBox(height: 14),
      if (yours && all) ...[
        Text(g.last ? 'All done.' : 'All done. Now play: your rating follows your games, not your puzzles.', style: t.bodyLarge),
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerLeft, child: Btn('Go round again', () => s.newRound(g.from), color: Look.red)),
        const SizedBox(height: 14),
      ],
      if (!yours) ...[Text('This opens when your rating gets here.', style: t.bodySmall), const SizedBox(height: 10)],
      for (final x in [?next, ...g.steps.where((x) => x != next)])
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Sheet(
            color: x == next ? l.ink : l.card,
            onTap: yours ? () => doStep(context, g, x) : null,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x == next ? 'Next: ${x.title}' : x.title, style: t.titleMedium!.copyWith(color: x == next ? l.ground : l.ink)),
                  Text((x == next ? weak.reason(x) : null) ?? x.why, style: t.bodySmall!.copyWith(color: x == next ? l.ground.withValues(alpha: .85) : l.soft)),
                ]),
              ),
              const SizedBox(width: 10),
              if (doneIn(s, g, x) >= x.need)
                Semantics(label: 'Done', child: Icon(Icons.check, color: l.good))
              else
                Text('${doneIn(s, g, x)} of ${x.need}', style: t.titleMedium!.copyWith(color: x == next ? l.ground : l.ink)),
            ]),
          ),
        ),
    ];
  }

  List<Widget> _shows(BuildContext context, Weak w) {
    final t = context.type, o = hardest(s), words = w.words;
    return [
      Text('What your games show', style: t.titleLarge),
      const SizedBox(height: 6),
      if (words.isEmpty)
        Text(
          s.brought.isEmpty ? 'Bring in your games, and the plan starts with what they show.' : 'The engine has to look through ${Weak.enough} games first. ${w.games} so far.',
          style: t.bodyLarge,
        )
      else ...[
        Text('From your last ${w.games} games.', style: t.bodySmall),
        const SizedBox(height: 6),
        for (final x in words) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(x, style: t.bodyLarge)),
      ],
      if (o != null) ...[
        const SizedBox(height: 4),
        Text('Hardest for you: ${o.name}, ${s.wonWith(o)} of ${s.playedCount(o)} won.', style: t.bodyLarge),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: Btn('Train the ${o.name}', () => Navigator.push(context, page<void>(OpeningPage(o))), quiet: true)),
      ],
      const Padding(padding: EdgeInsets.only(top: 12), child: LookStatus()),
    ];
  }
}

/// The climb in a few words, for Train.
class ClimbCard extends StatelessWidget {
  const ClimbCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Store.it, t = context.type, l = context.look, at = s.stage;
    final g = at < 0 ? null : stages[at], next = g == null ? null : nextStep(s, g, Weak(s)), r = s.ratings.lastOrNull?.$2;
    void open() => Navigator.push(context, page<void>(const ClimbPage()));
    return Sheet(
      onTap: open,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(g == null ? 'Climb to the next range' : g.last ? 'Staying above ${g.from}' : 'The way to ${g.to}', style: t.titleLarge)),
          if (r != null) Text('$r', style: t.titleLarge),
          Icon(Icons.chevron_right, color: l.soft),
        ]),
        const SizedBox(height: 4),
        if (g == null)
          Text('Your rating, and a plan made for it.', style: t.bodyLarge)
        else ...[
          SmallMarch(2 + (shareOf(s, g) * 6).floor(), width: 140, height: 14),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: next == null ? Btn('See your climb', open) : Btn('Next: ${next.title}', () => doStep(context, g, next), color: Look.red),
          ),
        ],
      ]),
    );
  }
}

/// Endings to play out; [ids] first when they come from a plan.
class EndingsPage extends StatelessWidget {
  const EndingsPage(this.ids, {super.key});
  final List<String> ids;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48),
    body: ListenableBuilder(
      listenable: Store.it,
      builder: (context, _) {
        final t = context.type, l = context.look;
        Widget row(Ending e) {
          final n = Store.it.plan['end/${e.id}'] ?? 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Sheet(
              onTap: () => playOn(context, e.fen, white: e.white, ending: e),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.name, style: t.titleMedium),
                    Text(e.idea, style: t.bodySmall),
                  ]),
                ),
                const SizedBox(width: 10),
                Semantics(label: n > 0 ? 'Done' : e.goal, child: Icon(n > 0 ? Icons.check : Icons.play_arrow, color: n > 0 ? l.good : l.ink)),
              ]),
            ),
          );
        }

        final rest = endings.where((e) => !ids.contains(e.id));
        return PageColumn(children: [
          Text('Endings to know', style: t.headlineLarge),
          const SizedBox(height: 6),
          Text('The computer defends as well as it can. Paths are off.', style: t.bodyLarge),
          const SizedBox(height: 16),
          for (final id in ids) row(endingById(id)!),
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 18),
            if (ids.isNotEmpty) ...[Text('The others', style: t.titleLarge), const SizedBox(height: 10)],
            for (final e in rest) row(e),
          ],
        ]);
      },
    ),
  );
}
