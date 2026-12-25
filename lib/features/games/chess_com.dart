import 'package:flutter/material.dart';

import '../../core/book.dart';
import '../../core/bring.dart';
import '../../core/net.dart' if (dart.library.js_interop) '../../core/net_web.dart';
import '../../core/online.dart';
import '../../core/store.dart';
import '../../main.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';
import 'bring_page.dart';
import 'look_through.dart';

/// Asking Chess.com for your rating and new games: one at a time, wherever
/// it was asked from.
class ChessCom extends ChangeNotifier {
  static final it = ChessCom();
  bool busy = false;
  String? said;

  void _say(String s) {
    said = s;
    notifyListeners();
  }

  Future<void> update() async {
    final s = Store.it, name = s.name;
    if (busy || name.isEmpty) return;
    busy = true;
    _say('Asking Chess.com…');
    String say;
    try {
      Book? book;
      try {
        book = await Book.load();
      } catch (e) {
        debugPrint('book: $e');
      }
      final r = await sync(s, name, getText, book: book, say: _say);
      say = r.added == 0 ? 'No new games. Chess.com can take an hour or more to publish one.' : '${r.added} new ${r.added == 1 ? 'game' : 'games'}.';
      LookThrough.it?.run().ignore();
    } on NetFail {
      say = 'Chess.com didn’t answer. This is what I knew last.';
    } catch (e) {
      debugPrint('sync: $e');
      say = 'Chess.com sent something unexpected. This is what I knew last.';
    }
    busy = false;
    _say(say);
  }

  void clear() => said = null;
}

String dayAgo(int at, DateTime now) {
  final d = DateTime.fromMillisecondsSinceEpoch(at), days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  return days <= 0 ? 'today' : days == 1 ? 'yesterday' : '$days days ago';
}

/// Your Chess.com account in one card: connect it, or get what's new.
class ChessComCard extends StatelessWidget {
  const ChessComCard({super.key, this.full = false});

  /// In the settings: with changing and forgetting it.
  final bool full;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([ChessCom.it, Store.it, Online.it]),
    builder: (context, _) {
      final s = Store.it, c = ChessCom.it;
      void open() => Navigator.push(context, page<void>(const BringPage()));
      if (s.name.isEmpty) {
        return AreaCard(Area.games, title: 'Your Chess.com games', text: 'Type your username to get your rating, a plan for it and puzzles from your real mistakes, on any device. No password.', go: 'Connect Chess.com', onGo: open);
      }
      final at = s.site['at'] as int?;
      return AreaCard(
        Area.games,
        title: s.name,
        text: c.said ?? 'Chess.com. ${at == null ? 'Not asked yet.' : 'Last asked ${dayAgo(at, s.now())}.'}',
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          Btn('Get new games', c.busy ? null : c.update, color: Area.games.color),
          if (Online.it?.toAsk ?? false) const SaveOnline(),
          if (full) ...[
            Btn('Another account', c.busy ? null : open, quiet: true),
            Btn('Unlink', c.busy ? null : () => _forget(context), quiet: true),
          ],
        ]),
      );
    },
  );

  Future<void> _forget(BuildContext context) async {
    final name = Store.it.name, on = Online.it?.on ?? false;
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Unlink $name?'),
        content: Text(
          'Its ratings, the games from there and the puzzles made from them go from your training. What you did here stays.'
          '${on ? ' Typing $name no longer opens this training, on any device.' : ''}\n\n'
          'Your Chess.com account isn’t touched, and you can link it again.',
        ),
        actions: [Btn('Keep it', () => Navigator.pop(c, false), quiet: true), Btn('Unlink', () => Navigator.pop(c, true))],
      ),
    );
    if (!(sure ?? false)) return;
    ChessCom.it.clear();
    if (await (Online.it?.unlink() ?? Future.value(true))) return;
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The server can’t be reached, so nothing changed. Try again in a while.')));
  }
}

/// Starts the online copy for a name that was there before it.
class SaveOnline extends StatelessWidget {
  const SaveOnline({super.key});
  @override
  Widget build(BuildContext context) => Btn('Save online', Online.it!.busy ? null : () async {
    final o = Online.it!, name = Store.it.name;
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Save your training online?'),
        content: Text('Type $name on any device and everything is there: games, puzzles and progress. There’s no password, so anyone who types $name here can open it too. You can stop at any time in the settings.'),
        actions: [Btn('Not now', () => Navigator.pop(c, false), quiet: true), Btn('Save online', () => Navigator.pop(c, true))],
      ),
    );
    if (!(sure ?? false) || await o.open(name)) return;
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The server can’t be reached. Try again in a while.')));
  }, quiet: true);
}
