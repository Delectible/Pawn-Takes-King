import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/book.dart';
import 'package:pawn_takes_king/core/puzzles.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/home_screen.dart';
import 'package:pawn_takes_king/core/online.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/core/wire.dart';
import 'package:pawn_takes_king/features/climb/climb_page.dart';
import 'package:pawn_takes_king/features/climb/rating_chart.dart';
import 'package:pawn_takes_king/features/games/faster_frames.dart';
import 'package:pawn_takes_king/features/games/look_through.dart';
import 'package:pawn_takes_king/features/games/review_page.dart';
import 'package:pawn_takes_king/features/play/why_page.dart';
import 'package:pawn_takes_king/features/settings/home_screen_card.dart';
import 'package:pawn_takes_king/features/train/exercise_page.dart';
import 'package:pawn_takes_king/features/train/train_page.dart';
import 'package:pawn_takes_king/main.dart' as app;
import 'package:pawn_takes_king/ui/board.dart';
import 'package:pawn_takes_king/ui/chance_bar.dart';
import 'package:pawn_takes_king/ui/look.dart';
import 'package:pawn_takes_king/ui/swipe.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

const sizes = {'small phone': Size(320, 568), 'phone': Size(390, 844), 'phone sideways': Size(844, 390), 'tablet': Size(820, 1180), 'desktop': Size(1440, 900)};

/// Taps a square of the board on show.
Future<void> tapSquare(WidgetTester t, String s, {bool white = true}) async {
  final r = t.getRect(find.byType(Board).hitTestable().last), u = r.shortestSide / 8;
  final o = r.center - Offset(u * 4, u * 4);
  final f = white ? fileOf(s) : 7 - fileOf(s), k = white ? 7 - rankOf(s) : rankOf(s);
  await t.tapAt(o + Offset((f + .5) * u, (k + .5) * u));
  await t.pump();
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    Store.it = Store(await SharedPreferences.getInstance());
    for (final w in ['Regular', 'SemiBold', 'ExtraBold']) {
      await (FontLoader('Gabarito')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Gabarito-$w.ttf').readAsBytesSync())))).load();
    }
    await (FontLoader('Poster')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/Poster.ttf').readAsBytesSync())))).load();
  });

  Future<void> open(WidgetTester t, Size size) async {
    SharedPreferences.setMockInitialValues({});
    Store.it = Store(await SharedPreferences.getInstance())
      ..picked = {'italian', 'sicilian', 'qgd', 'open'}
      ..help = Help.paths
      ..saveYou();
    app.engine = FakeEngine({});
    await t.runAsync(Book.load); // big files load off the test's clock
    await t.runAsync(Pack.load);
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const app.App());
    await t.pump();
  }

  testWidgets('a piece picked up hovers, let go it lands, and then nothing draws', (t) async {
    await t.pumpWidget(const SizedBox());
    var at = Pos.start();
    await t.pumpWidget(MaterialApp(
      theme: Look.day.theme(Brightness.light),
      home: StatefulBuilder(
        builder: (c, set) => Board(pos: at, onMove: (m) => set(() => at = at.play(m))),
      ),
    ));
    await t.pumpAndSettle();
    final hover = find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_HoverPainter');
    expect(hover, findsNothing);
    await tapSquare(t, 'g1');
    await t.pump(const Duration(seconds: 3));
    // It goes on for as long as it's held.
    expect(hover, findsOneWidget);
    expect(t.binding.hasScheduledFrame, true);
    // Another one: the first goes down while this one goes up.
    await tapSquare(t, 'b1');
    expect(hover, findsNWidgets(2));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    expect(hover, findsOneWidget);
    // Let go.
    await tapSquare(t, 'b1');
    await t.pumpAndSettle();
    expect(hover, findsNothing);
    expect(t.binding.hasScheduledFrame, false);
    // Moved.
    await tapSquare(t, 'g1');
    await t.pump(const Duration(milliseconds: 500));
    await tapSquare(t, 'f3');
    await t.pumpAndSettle();
    expect(at.at('f3'), ('n', true));
    expect(hover, findsNothing);
    // Dragged: the board around it isn't built again for each step.
    at = Pos.start();
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(theme: Look.day.theme(Brightness.light), home: Board(pos: at, onMove: (m) => at = at.play(m))));
    final r = t.getRect(find.byType(Board)), u = r.shortestSide / 8, o = r.center - Offset(u * 4, u * 4);
    final g = await t.startGesture(o + Offset(4.5 * u, 6.5 * u));
    await g.moveBy(Offset(0, -u * .5));
    await t.pump();
    final painter = t.widget<CustomPaint>(find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_PiecesPainter')).painter;
    for (var i = 0; i < 6; i++) {
      await g.moveBy(Offset(0, -u * .25));
      await t.pump();
    }
    expect(t.widget<CustomPaint>(find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_PiecesPainter')).painter, same(painter));
    await g.up();
    expect(at.at('e4'), ('p', true));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('faster frames: only where offered, and it says how fast', (t) async {
    bool? set;
    Future<void> show(Widget w) => t.pumpWidget(MaterialApp(key: UniqueKey(), theme: Look.day.theme(Brightness.light), home: Scaffold(body: SizedBox(width: 288, child: SingleChildScrollView(child: w)))));
    await show(const FasterFrames());
    expect(find.byType(Btn), findsNothing);
    await show(FasterFrames(offered: true, on: false, set: (v) => set = v));
    expect(find.text('How fast is it?'), findsNothing);
    await t.tap(find.text('Turn it on'));
    expect(set, true);
    var hz = 0;
    await show(FasterFrames(offered: true, on: true, set: (v) => set = v, says: () => (hz: hz, shown: 900, late: 4)));
    await t.tap(find.text('How fast is it?'));
    await t.pump();
    expect(find.textContaining('Not known yet'), findsOneWidget);
    hz = 120;
    await t.tap(find.text('How fast is it?'));
    await t.pump();
    expect(find.text('120 frames a second. 4 of 900 came late.'), findsOneWidget);
    await t.tap(find.text('Turn it off'));
    expect(set, false);
  });

  for (final e in sizes.entries) {
    testWidgets('endings to repeat, a trend, and where you left your line: ${e.key}', (t) async {
      await open(t, e.value);
      final s = Store.it, nav = t.state<NavigatorState>(find.byType(Navigator).first);
      GameRecord g(int i, List<String> marks) => GameRecord(
        id: 'b$i', at: DateTime(2026, 3, 1).subtract(Duration(days: i)), white: true, level: 0, moves: uciLine('e4 e5 Nf3 Nc6 Bc4 Bc5 Ng5 Nh6'), result: 'lost',
        opening: 'Italian Game', notes: [], from: 'file', marks: marks,
      );
      s
        ..plan = {'end/queen': 1}
        ..brought = [for (var i = 0; i < 40; i++) g(i, i < 20 ? (i < 4 ? ['mh'] : []) : ['mh'])]
        ..tell(900);
      await t.pumpAndSettle();
      Future<void> see(Finder f) async {
        await t.scrollUntilVisible(f, 80, scrollable: find.byType(Scrollable).last);
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        expect(f, findsOneWidget);
      }

      nav.push(app.page<void>(const EndingsPage([]))).ignore();
      await t.pumpAndSettle();
      await see(find.textContaining('Time to play it again'));
      nav.pop();
      await t.pumpAndSettle();
      nav.push(app.page<void>(const ClimbPage())).ignore();
      await t.pumpAndSettle();
      await see(find.text('Pieces left to be taken: 4, before that 20.'));
      nav.pop();
      await t.pumpAndSettle();
      nav.push(app.page<void>(OpeningPage(openings.first))).ignore();
      await t.pumpAndSettle();
      await see(find.text('Rook and pawn: win'));
      nav.pop();
      await t.pumpAndSettle();
      nav.push(app.page<void>(ReviewPage(game: s.brought.first))).ignore();
      await t.pumpAndSettle();
      await see(find.text('Where you left your line'));
      await t.tap(find.text('Where you left your line'));
      await t.pumpAndSettle();
      await see(find.text('Here you left your line'));
      expect(find.textContaining('goes 4. c3'), findsOneWidget);
      nav.pop();
      await t.pumpAndSettle();
    });
    testWidgets('the home screen is offered once, then waits on Train and in the settings: ${e.key}', (t) async {
      await open(t, e.value);
      testWay = 'ios';
      HomeOffer.it = HomeOffer(await SharedPreferences.getInstance());
      addTearDown(() {
        testWay = '';
        HomeOffer.it = null;
      });
      Future<void> start() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(const app.App());
        await t.pump(const Duration(seconds: 7));
        await t.pumpAndSettle();
      }

      await start();
      await t.tap(find.text('Add to home screen').hitTestable());
      await t.pumpAndSettle();
      expect(find.textContaining('Tap the Share button').hitTestable(), findsOneWidget);
      expect(find.textContaining('Connect Chess.com here first'), findsOneWidget);
      await t.ensureVisible(find.text('Got it'));
      await t.tap(find.text('Got it'));
      await t.pumpAndSettle();
      await start();
      expect(find.text('Add to home screen').hitTestable(), findsNothing, reason: 'said once');
      await t.tap(find.text('Train').last);
      await t.pumpAndSettle();
      final no = find.text('Not now');
      await t.scrollUntilVisible(no, 80, scrollable: find.byType(Scrollable).last);
      await t.ensureVisible(no);
      await t.pumpAndSettle();
      await t.tap(no);
      await t.pumpAndSettle();
      expect(no, findsNothing);
      await t.drag(find.byType(Scrollable).last, const Offset(0, 4000));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Settings').hitTestable());
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.widgetWithText(Btn, 'Add to home screen'), 80, scrollable: find.byType(Scrollable).last);
      expect(find.text('Like an app'), findsOneWidget);
    });
    testWidgets('saved online: on, another account, unlinked, stopped: ${e.key}', (t) async {
      await open(t, e.value);
      final s = Store.it, asked = <String>[];
      final names = <String>{'other_one'};
      var at = 0;
      final o = Online.it = Online(await SharedPreferences.getInstance(), s, send: (what, {required key, rev = 0, text, packed = false}) async {
        final about = jsonEncode({'found': false, 'name': s.name, 'devices': [{'kind': 'iPhone', 'seen': 0, 'here': true}, {'kind': 'Windows computer', 'seen': 0, 'here': false}]});
        if (what == 'open') {
          final j = jsonDecode(text!) as Map<String, dynamic>, name = j['name'] as String, found = names.contains(name);
          if (j['ask'] == true) return Answer(200, body: jsonEncode({'found': found}));
          names.add(name);
          asked.add(name);
          at = 0;
          return Answer(200, body: jsonEncode({...jsonDecode(about) as Map<String, dynamic>, 'found': found, 'name': name}));
        }
        asked.add(what);
        return switch (what) {
          'save' => Answer(200, rev: ++at, name: s.name),
          'read' => Answer(204, rev: at = at == 0 ? 1 : at, name: s.name),
          _ => Answer(200, body: about),
        };
      });
      addTearDown(() => Online.it = null);
      Future<void> press(String x) async {
        if (find.text(x).evaluate().isEmpty) {
          await t.drag(find.byType(Scrollable).last, const Offset(0, 4000));
          await t.pumpAndSettle();
          await t.scrollUntilVisible(find.text(x), 80, scrollable: find.byType(Scrollable).last);
        }
        await t.ensureVisible(find.text(x).last);
        await t.pumpAndSettle();
        await t.tap(find.text(x).last);
        await t.pumpAndSettle();
      }

      s
        ..picked = {'italian'}
        ..name = 'a_rather_long_username_there'
        ..saveYou();
      expect((o.toStart, asked.length), (true, 0));
      // The app starts again, with a name from before.
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(const app.App());
      await t.pumpAndSettle();
      expect(find.textContaining('is now saved online').hitTestable(), findsOneWidget);
      expect((o.on, asked.first), (true, s.name));
      ScaffoldMessenger.of(t.element(find.byType(Scaffold).first)).removeCurrentSnackBar();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Settings').hitTestable());
      await t.pumpAndSettle();
      expect(find.textContaining('Windows computer'), findsOneWidget);
      // Another account: this one is saved, then goes from the device.
      await press('Another account');
      await t.enterText(find.byType(TextField).first, 'other_one');
      await press('Get my games');
      expect(find.text('Switch to other_one?'), findsOneWidget);
      await press('Cancel');
      expect((s.name, s.picked.length), ('a_rather_long_username_there', 1));
      await press('Get my games');
      await press('Switch');
      expect((s.name, s.picked.length), ('other_one', 0));
      expect(find.textContaining('Your training is back'), findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
      await press('Unlink');
      await press('Unlink');
      expect((s.name, o.on, asked.contains('unlink')), ('', true, true));
      await press('Stop saving online');
      await press('Stop and delete it');
      expect((o.on, o.off, asked.last), (false, true, 'delete'));
    });
    testWidgets('settings, openings and today’s training fit: ${e.key}', (t) async {
      await open(t, e.value);
      final s = Store.it, nav = t.state<NavigatorState>(find.byType(Navigator).first);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Settings').hitTestable());
      await t.pumpAndSettle();
      Future<void> press(String x, {bool button = false}) async {
        final f = button ? find.widgetWithText(Btn, x) : find.text(x);
        await t.scrollUntilVisible(f, 80, scrollable: find.byType(Scrollable).last);
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      expect(find.text('Connect Chess.com').hitTestable(), findsOneWidget);
      await press('Off');
      await press('Sea');
      await press('Dark');
      expect(s.feel.value, const Feel(sounds: false, board: 2, mode: 'dark'));
      expect(Look.of(t.element(find.text('Dark'))).dark, Look.boards[2].$5);
      expect(Store(await SharedPreferences.getInstance()).feel.value, s.feel.value, reason: 'kept');
      await press('Delete everything', button: true);
      await t.tap(find.text('Keep it'));
      await t.pumpAndSettle();
      nav.pop();
      await t.pumpAndSettle();
      nav.push(app.page<void>(const OpeningsPage())).ignore();
      await t.pumpAndSettle();
      await t.drag(find.byType(Scrollable).last, const Offset(0, -4000));
      await t.pumpAndSettle();
      nav.pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Train').last);
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).hitTestable(), const Offset(0, -3000));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).hitTestable(), const Offset(0, 3000));
      await t.pumpAndSettle();
      expect(find.text('About ten minutes: 2 opening lines and 8 puzzles.'), findsOneWidget);
      await t.tap(find.widgetWithText(Btn, 'Start'));
      await t.pumpAndSettle();
      expect(find.text('1 of 10'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('the board by keyboard: arrows, and moves typed', (t) async {
    await open(t, sizes['desktop']!);
    var at = Pos.start();
    await t.pumpWidget(MaterialApp(
      theme: Look.day.theme(Brightness.light),
      home: StatefulBuilder(builder: (c, set) => Board(pos: at, onMove: (m) => set(() => at = at.play(m)))),
    ));
    await t.pump();
    Future<void> keys(List<LogicalKeyboardKey> k) async {
      for (final x in k) {
        await t.sendKeyEvent(x);
        await t.pump();
      }
    }

    // The first arrow shows the square, e2.
    await keys([LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.enter, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.enter]);
    expect(at.at('e4'), ('p', true));
    Future<void> type(String m) async {
      for (final c in m.split('')) {
        final low = c.toLowerCase();
        await t.sendKeyEvent(LogicalKeyboardKey(low.codeUnitAt(0)), character: c);
      }
      await t.pump();
    }

    for (final m in ['e5', 'Nf3', 'Nc6', 'Bc4', 'Nf6', 'O-O', 'Nxe4']) {
      await type(m);
    }
    expect(at.at('g1'), ('k', true));
    expect(at.at('e4'), ('n', false));
    final sem = t.ensureSemantics();
    await t.pumpAndSettle();
    t.semantics.tap(find.semantics.byLabel('d2, white pawn'));
    await t.pump(const Duration(milliseconds: 600));
    t.semantics.tap(find.semantics.byLabel('d4, can go here'));
    await t.pumpAndSettle();
    expect(at.at('d4'), ('p', true));
    sem.dispose();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('no screen draws while nothing happens', (t) async {
    await open(t, sizes['phone']!);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, false);
    for (final tab in ['Train', 'Games', 'Play']) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      expect(t.binding.hasScheduledFrame, false, reason: tab);
    }
  });

  testWidgets('the swipe waits for a slow page, and draws one page at a time', (t) async {
    await open(t, sizes['phone']!);
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(app.page<void>(const Scaffold(body: Text('new page')))).ignore();
    var over = 0, done = false;
    SwipeRoute.done.then((_) => done = true).ignore();
    // Until the red covers all, the new page isn't built.
    await t.pump();
    while (find.text('new page', skipOffstage: false).evaluate().isEmpty) {
      expect(find.widgetWithText(Btn, 'Play'), findsOneWidget);
      expect(++over, lessThan(20));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(over, greaterThan(5));
    // A frame that takes half a second skips nothing: the red still leaves.
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    var off = 0;
    while (t.any(find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_Red'))) {
      expect(find.widgetWithText(Btn, 'Play'), findsNothing, reason: 'the old page isn’t drawn');
      expect(++off, lessThan(30));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(off, greaterThan(8));
    await t.pump();
    expect(done, true);
    // Back: never both.
    nav.pop();
    var both = 0, frames = 0;
    for (; frames < 40; frames++) {
      await t.pump(const Duration(milliseconds: 16));
      if (t.any(find.text('new page')) && t.any(find.widgetWithText(Btn, 'Play'))) both++;
    }
    expect(both, lessThan(2));
    expect(find.text('new page', skipOffstage: false), findsNothing);
    expect(find.widgetWithText(Btn, 'Play'), findsOneWidget);
    // Back before it has even arrived.
    nav.push(app.page<void>(const Scaffold(body: Text('new page')))).ignore();
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    nav.pop();
    await t.pumpAndSettle();
    expect(find.widgetWithText(Btn, 'Play'), findsOneWidget);
    await SwipeRoute.done;
  });

  for (final e in sizes.entries) {
    testWidgets('every screen fits: ${e.key}', (t) async {
      await open(t, e.value);
      await t.tap(find.text('Train').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Games').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Play').last);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(Btn, 'Play'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(PathBadge), findsAtLeastNWidgets(2), reason: 'paths on show');
      final board = t.getRect(find.byType(Board).last);
      expect(board.left >= 0 && board.right <= e.value.width && board.bottom <= e.value.height, true, reason: '$board');
      expect(board.shortestSide, greaterThan(e.value.shortestSide * .55));
      await t.tap(find.byType(PathBadge).first);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Watch it'), findsOneWidget);
      await tapSquare(t, 'e2');
      await tapSquare(t, 'e4');
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(Store.it.current!['m'], startsWith('e2e4 '));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('a line: wrong move shows the right one, then it runs to the end', (t) async {
    await open(t, sizes['phone']!);
    final o = openingById('scandi')!, d = o.drills.first;
    t.state<NavigatorState>(find.byType(Navigator)).push(app.page<void>(ExercisePage([Exercise.drill(o, d)]))).ignore();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    await tapSquare(t, 'e7', white: false);
    await tapSquare(t, 'e5', white: false);
    expect(find.textContaining('this line goes d5'), findsOneWidget);
    for (var i = 1; i < d.moves.length; i += 2) {
      await tapSquare(t, d.moves[i].substring(0, 2), white: false);
      await tapSquare(t, d.moves[i].substring(2, 4), white: false);
      await t.pump(const Duration(seconds: 1));
    }
    expect(find.text('Got there'), findsOneWidget);
    expect(Store.it.drillBox['scandi/Main line'], 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a puzzle solved first time lifts your level', (t) async {
    await open(t, sizes['desktop']!);
    final p = PackPuzzle('x', '6k1/5ppp/8/8/8/8/5PPP/R4K2 b - - 0 1', ['g8h8', 'a1a8'], 900, Phase.ending, '', 'backRankMate', const []);
    t.state<NavigatorState>(find.byType(Navigator)).push(app.page<void>(ExercisePage.pack([p]))).ignore();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    await tapSquare(t, 'a1');
    await tapSquare(t, 'a8');
    expect(find.text('Solved'), findsOneWidget);
    expect(Store.it.rating, greaterThan(900));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('every opening page fits a small phone', (t) async {
    await open(t, sizes['small phone']!);
    for (final o in openings) {
      final nav = t.state<NavigatorState>(find.byType(Navigator));
      nav.push(app.page<void>(OpeningPage(o))).ignore();
      await t.pumpAndSettle();
      nav.pop();
      await t.pumpAndSettle();
    }
  });

  testWidgets('with less motion asked for, everything still works, at once', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await open(t, sizes['phone']!);
    await t.tap(find.widgetWithText(Btn, 'Play'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(Board), findsOneWidget);
    await tapSquare(t, 'e2');
    await tapSquare(t, 'e4');
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(Store.it.current!['m'], startsWith('e2e4 '));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  for (final e in sizes.entries) {
    testWidgets('bringing games in, looking back and playing on fit: ${e.key}', (t) async {
      await open(t, e.value);
      Store.it.picked = {};
      Store.it.help = Help.guess;
      Store.it.saveYou();
      LookThrough.it = LookThrough(() => app.engine, Store.it);
      addTearDown(() => LookThrough.it = null);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(Btn, 'Connect Chess.com').hitTestable().first);
      await t.pumpAndSettle();
      Future<void> press(String s) async {
        // A list only makes what's near the screen.
        for (var i = 0; i < 20 && find.text(s).evaluate().isEmpty; i++) {
          await t.drag(find.byType(ListView).last, const Offset(0, -120));
          await t.pump();
        }
        await t.ensureVisible(find.text(s).last);
        await t.pump(const Duration(milliseconds: 400));
        await t.tap(find.text(s).last);
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
      }

      await press('Paste instead');
      const m = '1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qh4 Be7 5. Qg3 O-O 6. Nf3 d6 0-1';
      await t.enterText(find.byType(TextField).last, '[White "A rather long name here"]\n[Black "other"]\n[BlackElo "1300"]\n[Result "0-1"]\n\n$m');
      await press('Read these games');
      LookThrough.it!.hold();
      await press('A rather long name here');
      await t.pump(const Duration(seconds: 1));
      expect(Store.it.brought.single.result, 'lost');
      expect(find.textContaining('Added 1 game.'), findsOneWidget);
      LookThrough.it!.release();
      await t.pump(const Duration(seconds: 1));
      await press('Done');
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Games').last);
      await t.pumpAndSettle();
      await press('Lost against a 1300');
      await t.pump(const Duration(seconds: 1));
      // The words beside the board come once the swipe is over.
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.byTooltip('Start'));
      await t.pump();
      await t.tap(find.byTooltip('Forward one move'));
      await t.pump(const Duration(seconds: 1));
      await press('Play on from here');
      // The swipe first, then the game starts.
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(Store.it.current!['f'], contains('4P3'));
      expect(Store.it.current!['m'], isNotEmpty);
      expect(find.widgetWithText(Btn, 'Show paths'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('the bar and the reasons fit a look back: ${e.key}', (t) async {
      await open(t, e.value);
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      final g = GameRecord(
        id: '1', at: DateTime(2026), white: false, level: 1, moves: uciLine('e4 e5 Nf3 Nf6 Nxe5 Ke7 Nc3 a6 Nc4 a5'), result: 'lost', opening: 'Petrov’s Defense',
        notes: [MoveNote(ply: 5, before: 44, after: 12, best: 'd7d6', pv: ['d7d6', 'e5f3', 'f6e4'], reply: ['b1c3', 'a7a6'])]);
      nav.push(app.page<void>(ReviewPage(game: g))).ignore();
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('You 44%, they 56%'), findsOneWidget, reason: 'as the note says');
      final bar = t.getRect(find.byType(ChanceBar)), board = t.getRect(find.byType(Board).last);
      expect(bar.left >= 0 && bar.right <= board.left && board.right <= e.value.width && bar.height == board.height, true, reason: '$bar $board');
      await t.tap(find.byTooltip('Forward one move'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('You 12%, they 88%'), findsOneWidget);
      final stuck = find.text('Your king is stuck in the middle: it can’t castle any more.');
      await t.ensureVisible(stuck);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(stuck);
      await t.pump();
      expect(t.widget<Board>(find.byType(Board).last).marks.keys, ['e7']);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('the climb and an ending fit: ${e.key}', (t) async {
      await open(t, e.value);
      final s = Store.it, nav = t.state<NavigatorState>(find.byType(Navigator).first), now = DateTime.now();
      Future<void> show(Widget w) async {
        nav.push(app.page<void>(w)).ignore();
        await t.pump();
        await t.pump(const Duration(seconds: 1));
      }

      await show(const ClimbPage());
      expect(find.text('Connect Chess.com'), findsOneWidget);
      nav.pop();
      await t.pump(const Duration(seconds: 1));
      for (final (i, r) in [1190, 1150, 1203, 1240, 1236].indexed) {
        s.saveSite({
          'chess_rapid': {'last': {'rating': r, 'date': now.subtract(Duration(days: 40 - i * 10)).millisecondsSinceEpoch ~/ 1000}, 'best': {'rating': 1304}, 'record': {'win': 1040, 'loss': 1035, 'draw': 105}},
          'chess_blitz': {'last': {'rating': 900, 'date': 1}},
          'tactics': {'highest': {'rating': 2100}},
        });
      }
      s
        ..bring([for (var i = 0; i < 12; i++) GameRecord(id: 'b$i', at: now, white: false, level: 0, moves: [], result: 'lost', opening: 'Sicilian Defense', notes: [], from: 'file', marks: ['oh', 'ex'], onTime: true)])
        ..climbIn('Chess.com/rapid');
      await show(const ClimbPage());
      expect(find.text('1236'), findsOneWidget);
      expect(find.text('You reached 1200! 164 points to 1400.'), findsOneWidget);
      await t.scrollUntilVisible(find.byType(RatingChart), 100, scrollable: find.byType(Scrollable).last);
      await t.tapAt(t.getCenter(find.byType(RatingChart)));
      await t.pump();
      for (var i = 0; i < 14; i++) {
        await t.drag(find.byType(Scrollable).last, const Offset(0, -250));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('1200 to 1400, you'), findsOneWidget);
      nav.pop();
      await t.pump(const Duration(seconds: 1));
      await show(const EndingsPage(['hold', 'outside']));
      await t.tap(find.text('King and pawn: hold'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(find.byTooltip('Help on your turn'), findsNothing);
      expect(find.widgetWithText(Btn, 'Help (won’t count)'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('why a move was bad, and the help sheet, fit: ${e.key}', (t) async {
      await open(t, e.value);
      final from = uciLine('f3 e5').fold(Pos.start(), (Pos p, m) => p.play(m));
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => WhyPage(from: from, played: 'g2g4', reply: const ['d8h4'], chance: 0))).ignore();
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 3));
      expect(find.text('They answer Qh4#.'), findsOneWidget);
      expect(find.text('Checkmate.'), findsOneWidget);
      nav.pop();
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(Btn, 'Play'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      await t.tap(find.byTooltip('Help on your turn'));
      await t.pump(const Duration(milliseconds: 500));
      await t.ensureVisible(find.text('On my own'));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('On my own'));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(PathBadge), findsNothing);
      expect(Store.it.help, Help.off);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }
}
