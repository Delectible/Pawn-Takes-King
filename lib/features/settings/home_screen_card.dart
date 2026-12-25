import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/home_screen.dart' if (dart.library.js_interop) '../../core/home_screen_web.dart';
import '../../core/store.dart';
import '../../ui/areas.dart';
import '../../ui/look.dart';

/// Whether to offer the home screen: said once on home, a card on Train until
/// "Not now", and always in the settings.
class HomeOffer extends ChangeNotifier {
  HomeOffer(this._p) {
    onHomeChange(notifyListeners);
  }
  static HomeOffer? it;
  final SharedPreferences _p;
  String get way => homeWay();
  bool get offered => _p.getBool('home.offered') ?? false;
  bool get declined => _p.getBool('home.no') ?? false;

  /// Something is worth coming back to.
  bool get worth => !Store.it.isBare || Store.it.current != null;
  void wasOffered() => _p.setBool('home.offered', true);
  void decline() {
    _p.setBool('home.no', true);
    notifyListeners();
  }

  static bool _press(String way) => way == 'android' || way == 'desktop';
  static String name(String way) => switch (way) { 'desktop' => 'Install the app', 'mac' => 'Add it to your Dock', _ => 'Add to home screen' };

  /// The browser's own question, or the steps for this device.
  Future<void> add(BuildContext context) async {
    final w = way;
    if (_press(w)) {
      await askToAdd();
      return;
    }
    await showDialog<void>(context: context, builder: (c) => _Steps(w));
  }
}

class _Steps extends StatelessWidget {
  const _Steps(this.way);
  final String way;

  @override
  Widget build(BuildContext context) {
    final t = context.type, name = Store.it.name;
    final steps = switch (way) {
      'ios' => const ['Tap the Share button: a square with an arrow pointing up. If you don’t see it, tap the three dots first.', 'Scroll down and tap Add to Home Screen.', 'Tap Add.'],
      'ios-other' => const ['Tap the Share button at the top, beside the address.', 'Scroll down and tap Add to Home Screen.', 'Tap Add.'],
      'mac' => const ['In the menu at the top of the screen, open File.', 'Choose Add to Dock.', 'Click Add.'],
      _ => const ['Open the browser’s menu, the three dots.', 'Tap Add to Home screen, or Install.', 'Confirm with Add.'],
    };
    return AlertDialog(
      title: Text(HomeOffer.name(way)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (i, s) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 26, child: Text('${i + 1}', style: t.titleLarge)),
                Expanded(child: Text(s, style: t.bodyLarge)),
              ]),
            ),
          // Apple gives an app from the home screen storage of its own.
          if (way != 'firefox')
            Text(
              name.isEmpty
                  ? 'The new app starts empty. Connect Chess.com here first, and your training comes along when you type your name there.'
                  : 'The new app starts empty. Type $name there once, and your training is back.',
              style: t.bodyMedium,
            ),
        ]),
      ),
      actions: [Btn('Got it', () => Navigator.pop(context))],
    );
  }
}

/// The offer on Train; with [always], the part of the settings.
class HomeScreenCard extends StatelessWidget {
  const HomeScreenCard({super.key, this.always = false});
  final bool always;

  @override
  Widget build(BuildContext context) {
    final o = HomeOffer.it;
    if (o == null) return const SizedBox();
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) {
        final w = o.way, ready = offlineReady(), t = context.type;
        if (!always) {
          if (w.isEmpty || o.declined || !o.worth) return const SizedBox();
          return AreaCard(
            Area.play, title: HomeOffer.name(w), text: 'One tap to open it, on the whole screen, also without a connection.',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              Btn(HomeOffer._press(w) ? 'Add it' : 'Show me how', () => o.add(context), color: Area.play.color),
              Btn('Not now', o.decline, quiet: true),
            ]),
          );
        }
        if (w.isEmpty && ready == null) return const SizedBox();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 28),
          Text('Like an app', style: t.titleLarge),
          const SizedBox(height: 4),
          if (ready != null)
            Text(
              ready
                  ? 'Works without a connection: games, puzzles, openings and endings are on this device. New games from Chess.com and saving online wait until you’re back.'
                  : 'Getting ready to work without a connection. Leave the app open for a moment.',
              style: t.bodyMedium,
            ),
          if (w.isNotEmpty) ...[const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: Btn(HomeOffer.name(w), () => o.add(context)))],
        ]);
      },
    );
  }
}
