import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/book.dart';
import 'core/device.dart' if (dart.library.js_interop) 'core/device_web.dart';
import 'core/engine.dart';
import 'core/puzzles.dart';
import 'core/sound.dart' if (dart.library.js_interop) 'core/sound_web.dart';
import 'core/online.dart';
import 'core/store.dart';
import 'core/wire.dart' if (dart.library.js_interop) 'core/wire_web.dart';
import 'features/games/look_through.dart';
import 'features/games/review_page.dart';
import 'features/settings/home_screen_card.dart';
import 'features/settings/settings_page.dart';
import 'features/play/setup_page.dart';
import 'features/train/train_page.dart';
import 'ui/look.dart';
import 'ui/nav.dart';
import 'ui/scene.dart';
import 'ui/sprites.dart';
import 'ui/swipe.dart';

/// One engine for the whole app; tests put their own here.
Engine engine = UciEngine();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Store.it = Store(await SharedPreferences.getInstance());
  Online.it = Online(await SharedPreferences.getInstance(), Store.it);
  HomeOffer.it = HomeOffer(await SharedPreferences.getInstance());
  LookThrough.it = LookThrough(() => engine, Store.it);
  LicenseRegistry.addLicense(() => Stream.value(const LicenseEntryWithLineBreaks(
    ['Stockfish 19 (stockfish.js 19.0.2)'],
    'GPL-3.0. The licence: /engine/COPYING.txt on this site. The source: https://github.com/nmrugg/stockfish.js',
  )));
  runApp(const App());
}

/// Every page change: wiped on along the diagonal, short enough to feel
/// answered.
Route<T> page<T>(Widget child) => SwipeRoute<T>(child);

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Store.it.feel,
    builder: (context, feel, home) {
      if (feel.mode.isNotEmpty) pageColour(feel.mode == 'dark' ? 0x1C1833 : 0xE3321F);
      return MaterialApp(
        title: 'Pawn Takes King',
        debugShowCheckedModeBanner: false,
        theme: Look.day.on(feel.board).theme(Brightness.light),
        darkTheme: Look.night.on(feel.board).theme(Brightness.dark),
        themeMode: switch (feel.mode) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system },
        // The first tap anywhere lets the browser play sounds.
        builder: (context, child) => Listener(onPointerUp: feel.sounds ? (_) => wakeSound() : null, child: child),
        home: home,
      );
    },
    child: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;
  Timer? _ahead, _later;
  bool _settled = false;

  @override
  void dispose() {
    _ahead?.cancel();
    _later?.cancel();
    HomeOffer.it?.removeListener(_offerHome);
    Online.it?.started.removeListener(_saysOnline);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // The openings and puzzles, ready before they're asked for.
    _ahead = Timer(const Duration(milliseconds: 1500), () async {
      try {
        await SwipeRoute.done;
        await Book.load();
        await SwipeRoute.done;
        await Pack.load();
      } catch (e) {
        debugPrint('ahead: $e'); // Asked for again when needed.
      }
    });
    HomeOffer.it?.addListener(_offerHome);
    _later = Timer(const Duration(seconds: 6), () {
      _settled = true;
      _offerHome();
    });
    Online.it?.started.addListener(_saysOnline);
    // The same here as online: now, on coming back, and before going.
    Online.it?.sync().ignore();
    onSight((_) => Online.it?.sync().ignore());
    // Games brought in and not looked at yet: go on, once the app is up.
    if (LookThrough.it?.waiting ?? false) Timer(const Duration(seconds: 3), () => LookThrough.it?.run().ignore());
  }

  /// Once, on a later visit, and never over a game.
  void _offerHome() {
    final o = HomeOffer.it;
    if (o == null || !mounted || !_settled || o.offered || o.declined || o.way.isEmpty || !_known || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    o.wasOffered();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 12),
      content: const Text('Open it with one tap, also without a connection.'),
      action: SnackBarAction(label: HomeOffer.name(o.way), onPressed: () => o.add(context)),
    ));
  }

  /// There was something here already when the app opened.
  final _known = HomeOffer.it?.worth ?? false;

  /// The app used to keep everything on the device: say what changed, once.
  void _saysOnline() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 12),
      content: Text('Your training is now saved online. Type ${Online.it!.started.value} on any device to open it; so can anyone else who types it.'),
      action: SnackBarAction(label: 'Settings', onPressed: () => Navigator.push(context, page<void>(const SettingsPage()))),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(builder: (context, box) {
      final shape = HomeShape(box.biggest, MediaQuery.paddingOf(context));
      final room = shape.wide ? EdgeInsets.only(left: shape.nav) : EdgeInsets.only(bottom: shape.nav);
      Widget beside(Widget c) => Padding(padding: room, child: SafeArea(bottom: false, child: c));
      return Stack(fit: StackFit.expand, children: [
        IndexedStack(index: _tab, sizing: StackFit.expand, children: [
          SetupPage(shape: shape, onTrain: () => setState(() => _tab = 1)),
          beside(const TrainPage()),
          beside(const GamesPage()),
        ]),
        Align(
          alignment: shape.wide ? Alignment.centerLeft : Alignment.bottomCenter,
          child: Nav(at: _tab, shape: shape, onPick: (i) => setState(() => _tab = i)),
        ),
        const Align(alignment: Alignment.bottomLeft, child: DrawAhead()),
      ]);
    }),
  );
}
