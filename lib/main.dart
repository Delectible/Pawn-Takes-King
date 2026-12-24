import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/engine.dart';
import 'core/store.dart';
import 'features/games/look_through.dart';
import 'features/games/review_page.dart';
import 'features/play/setup_page.dart';
import 'features/train/train_page.dart';
import 'ui/look.dart';
import 'ui/nav.dart';
import 'ui/paper.dart';
import 'ui/scene.dart';

/// One engine for the whole app; tests put their own here.
Engine engine = UciEngine();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Store.it = Store(await SharedPreferences.getInstance());
  LookThrough.it = LookThrough(() => engine, Store.it);
  runApp(const App());
}

/// Every page change: wiped on along the diagonal, short enough to feel
/// answered.
Route<T> page<T>(Widget child) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 340),
  reverseTransitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (_, _, _) => child,
  transitionsBuilder: (c, a, _, child) => Wipe(t: CurvedAnimation(parent: a, curve: Curves.easeInOut), child: child),
);

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pawn Takes King',
    debugShowCheckedModeBanner: false,
    theme: Look.day.theme(Brightness.light),
    darkTheme: Look.night.theme(Brightness.dark),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // Games brought in and not looked at yet: go on, once the app is up.
    if (LookThrough.it?.waiting ?? false) Timer(const Duration(seconds: 3), () => LookThrough.it?.run().ignore());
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
      ]);
    }),
  );
}
