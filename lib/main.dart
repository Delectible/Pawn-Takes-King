import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/engine.dart';
import 'core/store.dart';
import 'features/games/review_page.dart';
import 'features/play/setup_page.dart';
import 'features/train/train_page.dart';
import 'ui/look.dart';

/// One engine for the whole app; tests put their own here.
Engine engine = UciEngine();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Store.it = Store(await SharedPreferences.getInstance());
  runApp(const App());
}

/// Every page change: short, so taps feel answered.
Route<T> page<T>(Widget child) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 220),
  reverseTransitionDuration: const Duration(milliseconds: 180),
  pageBuilder: (_, _, _) => child,
  transitionsBuilder: (c, a, _, child) => MediaQuery.of(c).disableAnimations
      ? child
      : FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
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
  static const _tabs = [
    ('Play', Icons.play_arrow_outlined, Icons.play_arrow),
    ('Train', Icons.fitness_center_outlined, Icons.fitness_center),
    ('Games', Icons.history, Icons.history),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final body = SafeArea(child: IndexedStack(index: _tab, children: const [SetupPage(), TrainPage(), GamesPage()]));
    if (!wide) {
      return Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [for (final t in _tabs) NavigationDestination(icon: Icon(t.$2), selectedIcon: Icon(t.$3), label: t.$1)],
        ),
      );
    }
    final l = context.look;
    return Scaffold(
      body: Row(children: [
        NavigationRail(
          backgroundColor: l.card,
          indicatorColor: l.dark.withValues(alpha: .4),
          selectedIndex: _tab,
          labelType: NavigationRailLabelType.all,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            for (final t in _tabs)
              NavigationRailDestination(icon: Icon(t.$2), selectedIcon: Icon(t.$3), label: Text(t.$1), padding: const EdgeInsets.symmetric(vertical: 6)),
          ],
        ),
        Expanded(child: body),
      ]),
    );
  }
}
