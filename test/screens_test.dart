import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pawn_takes_king/core/book.dart';
import 'package:pawn_takes_king/core/puzzles.dart';
import 'package:pawn_takes_king/core/repertoire.dart';
import 'package:pawn_takes_king/core/rules.dart';
import 'package:pawn_takes_king/core/store.dart';
import 'package:pawn_takes_king/features/play/why_page.dart';
import 'package:pawn_takes_king/features/train/exercise_page.dart';
import 'package:pawn_takes_king/features/train/train_page.dart';
import 'package:pawn_takes_king/main.dart' as app;
import 'package:pawn_takes_king/ui/board.dart';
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
