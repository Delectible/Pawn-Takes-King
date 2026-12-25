import 'package:flutter/material.dart';

import '../../core/device.dart' if (dart.library.js_interop) '../../core/device_web.dart';
import '../../core/sound.dart' if (dart.library.js_interop) '../../core/sound_web.dart';
import '../../core/online.dart';
import '../../core/store.dart';
import '../../ui/look.dart';
import '../../ui/paper.dart';
import '../games/chess_com.dart';
import '../games/faster_frames.dart';
import '../games/keep_games.dart';
import 'home_screen_card.dart';
import 'saved_online.dart';

const version = '0.10.1';

/// Your Chess.com name, the feel of the board, and what's kept about you.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look, s = Store.it;
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, toolbarHeight: 48),
      body: ValueListenableBuilder(
        valueListenable: s.feel,
        builder: (context, feel, _) => PageColumn(width: 560, children: [
          Text('Settings', style: t.headlineLarge),
          const SizedBox(height: 16),
          const ChessComCard(full: true),
          const SavedOnline(),
          const SizedBox(height: 18),
          Text('Sounds', style: t.titleLarge),
          const SizedBox(height: 10),
          Picks<bool>(options: const {true: 'On', false: 'Off'}, chosen: (x) => x == feel.sounds, onPick: (x) {
            s.setFeel(feel.change(sounds: x));
            if (x) knock(Knock.move);
          }),
          const SizedBox(height: 24),
          Text('Board', style: t.titleLarge),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final (i, b) in Look.boards.indexed)
              Sheet(
                selected: i == feel.board, color: i == feel.board ? l.ink : l.card, padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                onTap: () => s.setFeel(feel.change(board: i)),
                child: Column(children: [
                  ExcludeSemantics(child: CustomPaint(size: const Size.square(76), painter: _Swatch(Theme.of(context).brightness == Brightness.dark ? b.$4 : b.$2, Theme.of(context).brightness == Brightness.dark ? b.$5 : b.$3))),
                  const SizedBox(height: 4),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (i == feel.board) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.check, size: 18, color: l.ground)),
                    Text(b.$1, style: t.titleMedium!.copyWith(fontSize: 16, color: i == feel.board ? l.ground : l.ink)),
                  ]),
                ]),
              ),
          ]),
          const SizedBox(height: 24),
          Text('Light or dark', style: t.titleLarge),
          const SizedBox(height: 10),
          Picks<String>(options: const {'': 'As the device', 'light': 'Light', 'dark': 'Dark'}, chosen: (x) => x == feel.mode, onPick: (x) => s.setFeel(feel.change(mode: x))),
          const HomeScreenCard(always: true),
          const FasterFrames(),
          const SizedBox(height: 28),
          Text('What’s kept about you', style: t.titleLarge),
          const SizedBox(height: 6),
          Text(
            'With Saved online on, a copy of your games, puzzles, ratings and username is on our server, for all your devices. There’s no password: anyone who types your username here can open it and change it. With it off, everything stays in this browser.\n\n'
            'Chess.com is only told a username, and only gives what anyone can see there. The app never asks for your password and can’t change anything in your account.\n\n'
            'Clearing the browser’s data deletes what’s on this device. The online copy stays, and so does a file you saved.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: 20),
          const KeepGames(),
          const SizedBox(height: 20),
          Text('Delete everything', style: t.titleLarge),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Delete everything', () => _erase(context), quiet: true)),
          const SizedBox(height: 28),
          Text('About', style: t.titleLarge),
          const SizedBox(height: 4),
          Text('Pawn Takes King $version. The chess engine is Stockfish 19 (GPL-3), the puzzles and opening names are from Lichess (CC0).', style: t.bodyMedium),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Btn('Licences', () => showLicensePage(context: context, applicationName: 'Pawn Takes King', applicationVersion: version), quiet: true)),
        ]),
      ),
    );
  }

  Future<void> _erase(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete everything?'),
        content: const Text('Every game, puzzle, rating and setting goes for good, on this device and in the online copy. Your other devices keep what they have. Only they, or a file you saved, can bring it back.'),
        actions: [Btn('Keep it', () => Navigator.pop(c, false), quiet: true), Btn('Delete everything', () => Navigator.pop(c, true))],
      ),
    );
    if (!(sure ?? false)) return;
    if ((Online.it?.on ?? false) && !await Online.it!.stop()) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The server can’t be reached, so nothing was deleted. Try again in a while.')));
      return;
    }
    await Store.it.eraseAll();
    startAgain();
  }
}

/// Four squares and a pawn.
class _Swatch extends CustomPainter {
  _Swatch(this.a, this.b);
  final Color a, b;
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 2, p = Paint();
    canvas
      ..drawRect(Offset.zero & size, p..color = a)
      ..drawRect(Rect.fromLTWH(s, 0, s, s), p..color = b)
      ..drawRect(Rect.fromLTWH(0, s, s, s), p..color = b);
    drawPiece(canvas, 'p', true, Rect.fromLTWH(0, s, s, s));
    drawPiece(canvas, 'n', false, Rect.fromLTWH(s, 0, s, s));
  }

  @override
  bool shouldRepaint(_Swatch o) => o.a != a || o.b != b;
}
