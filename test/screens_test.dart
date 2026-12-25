import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/book.dart';
import 'package:pawn_takes_king/core/puzzles.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/features/climb/climb_page.dart';
import 'package:pawn_takes_king/features/climb/rating_chart.dart';
import 'package:pawn_takes_king/features/games/look_through.dart';
import 'package:pawn_takes_king/features/games/review_page.dart';
import 'package:pawn_takes_king/features/play/why_page.dart';
import 'package:pawn_takes_king/features/train/exercise_page.dart';
import 'package:pawn_takes_king/features/train/train_page.dart';
import 'package:pawn_takes_king/main.dart' as app;
import 'package:pawn_takes_king/ui/board.dart';
import 'package:pawn_takes_king/ui/chance_bar.dart';
import 'package:pawn_takes_king/ui/look.dart';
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
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const app.App());
    await t.pump();
  }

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
      await t.tap(find.widgetWithText(Btn, 'Bring my games').hitTestable().first);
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
      await t.tap(find.byTooltip('Start'));
      await t.pump();
      await t.tap(find.byTooltip('Forward one move'));
      await t.pump();
      await press('Play on from here');
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      expect(Store.it.current!['f'], contains('4P3'));
      expect(Store.it.current!['m'], isNotEmpty);
      expect(find.widgetWithText(Btn, 'Show me the paths'), findsOneWidget);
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
      expect(find.widgetWithText(Btn, 'Paths'), findsNothing);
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
      await t.tap(find.widgetWithText(Btn, 'Paths'));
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
