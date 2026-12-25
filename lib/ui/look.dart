import 'package:flutter/material.dart';

import '../core/judge.dart';
import 'art.dart';
import 'paper.dart';

/// The app's colours, each with one job: red acts (and is the pawn's side of
/// the story), ink is text and the king, warm paper is the ground, gold is
/// only for crowns, wins and promotion. The three paths have a colour, a
/// letter and a shape each, never colour alone.
@immutable
class Look extends ThemeExtension<Look> {
  const Look({
    required this.ground, required this.card, required this.ink, required this.soft, required this.line,
    required this.light, required this.dark, required this.words, required this.good, required this.bad,
    required this.nav, required this.shadow,
  });
  final Color ground, card, ink, soft, line, light, dark, good, bad, nav, shadow;

  /// The path colours for text on [card].
  final List<Color> words;

  /// Told apart with every kind of colour blindness (measured), and by shape.
  static const paths = [Color(0xFF0B7A3E), Color(0xFF5B2BB5), Color(0xFFB0187A)];
  static const red = redColor;

  static const day = Look(
    ground: Color(0xFFFBE8CC), card: Color(0xFFFFF7E9), ink: inkColor, soft: Color(0xFF655A72),
    line: Color(0xFFE5CBA6), light: Color(0xFFFFEFD8), dark: Color(0xFFF0977A), words: paths,
    good: Color(0xFF0B7A3E), bad: Color(0xFFBC2210), nav: inkColor, shadow: inkColor,
  );
  static const night = Look(
    ground: Color(0xFF17142B), card: Color(0xFF272146), ink: Color(0xFFFFEBD0), soft: Color(0xFFBDB0C4),
    line: Color(0xFF463C6E), light: Color(0xFFE2C4A6), dark: Color(0xFFA9523F),
    words: [Color(0xFF63D394), Color(0xFFBBA2FF), Color(0xFFFF8CCB)],
    good: Color(0xFF63D394), bad: Color(0xFFFF8573), nav: Color(0xFF0F0D1E), shadow: Color(0xFF07060F),
  );

  /// The boards to choose from: name, then light and dark squares by day and
  /// by night. The paths stay easy to see on each (test/core_test.dart).
  static const boards = [
    ('Coral', Color(0xFFFFEFD8), Color(0xFFF0977A), Color(0xFFE2C4A6), Color(0xFFA9523F)),
    ('Sand', Color(0xFFF7E9CC), Color(0xFFD2AC78), Color(0xFFDCC7A0), Color(0xFF8E6B3E)),
    ('Sea', Color(0xFFEBF2EF), Color(0xFF8FB9BC), Color(0xFFC9D8D6), Color(0xFF4B7780)),
  ];

  /// The same look with another board.
  Look on(int board) {
    final (_, a, b, c, d) = boards[board];
    final by = this == night;
    return Look(
      ground: ground, card: card, ink: ink, soft: soft, line: line, light: by ? c : a, dark: by ? d : b,
      words: words, good: good, bad: bad, nav: nav, shadow: shadow,
    );
  }

  static Look of(BuildContext c) => Theme.of(c).extension<Look>()!;
  Color verdict(Verdict v) => v.isBad ? bad : v == Verdict.slip ? soft : good;

  @override
  Look copyWith() => this;
  @override
  Look lerp(Look? other, double t) => t < .5 ? this : other ?? this;

  ThemeData theme(Brightness b) => ThemeData(
    brightness: b,
    fontFamily: 'Gabarito',
    scaffoldBackgroundColor: ground,
    splashFactory: InkRipple.splashFactory,
    colorScheme: ColorScheme.fromSeed(seedColor: red, brightness: b, surface: ground, onSurface: ink, primary: ink, onPrimary: card),
    extensions: [this],
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ink,
      contentTextStyle: TextStyle(fontFamily: 'Gabarito', fontSize: 16, height: 1.3, color: ground),
      actionTextColor: b == Brightness.dark ? const Color(0xFFB3200F) : const Color(0xFFF7B21B),
    ),
    dialogTheme: DialogThemeData(backgroundColor: card, shape: const CutBorder(cut: 22)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: ground, shape: const CutBorder(cut: 34), showDragHandle: false),
    textTheme: TextTheme(
      headlineLarge: TextStyle(fontFamily: 'Poster', fontSize: 42, height: 1, fontWeight: FontWeight.w900, color: ink),
      titleLarge: TextStyle(fontFamily: 'Poster', fontSize: 25, height: 1.1, fontWeight: FontWeight.w900, color: ink),
      titleMedium: TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w600, color: ink),
      bodyLarge: TextStyle(fontSize: 16, height: 1.4, color: ink),
      bodyMedium: TextStyle(fontSize: 15, height: 1.35, color: ink),
      bodySmall: TextStyle(fontSize: 14, height: 1.3, color: soft),
    ),
  );
}

extension LookText on BuildContext {
  Look get look => Look.of(this);
  TextTheme get type => Theme.of(this).textTheme;
}

/// The one button: a slip of paper on its shadow, pressed down into it.
/// [quiet] for everything that isn't the main thing to do.
class Btn extends StatefulWidget {
  const Btn(this.label, this.onTap, {super.key, this.quiet = false, this.color, this.wide = false, this.big = false});
  final String label;
  final VoidCallback? onTap;
  final bool quiet, wide, big;
  final Color? color;
  @override
  State<Btn> createState() => _BtnState();
}

class _BtnState extends State<Btn> {
  bool _down = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final l = context.look, on = widget.onTap != null, quiet = widget.quiet;
    final back = quiet ? l.card : !on ? l.line : widget.color ?? l.ink;
    final front = !on ? l.soft : quiet ? l.ink : widget.color == null ? l.ground : Colors.white;
    final depth = quiet || !on ? 0.0 : widget.big ? 5.0 : 3.0, push = _down && on ? depth : 0.0;
    final edge = _focus ? BorderSide(color: widget.color == null && !quiet ? Look.red : l.ink, width: 3) : quiet ? BorderSide(color: l.line, width: 1.5) : BorderSide.none;
    return Semantics(
      button: true, enabled: on,
      child: FocusableActionDetector(
        enabled: on,
        mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (f) => setState(() => _focus = f),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: on ? (_) => setState(() => _down = true) : null,
          onTapUp: on ? (_) => setState(() => _down = false) : null,
          onTapCancel: on ? () => setState(() => _down = false) : null,
          child: Padding(
            padding: EdgeInsets.only(right: depth, bottom: depth),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 70),
              transform: Matrix4.translationValues(push, push, 0),
              constraints: BoxConstraints(minHeight: widget.big ? 60 : 46, minWidth: widget.wide ? double.infinity : 0),
              padding: EdgeInsets.symmetric(horizontal: widget.big ? 20 : 15, vertical: 8),
              decoration: ShapeDecoration(
                color: back,
                shape: CutBorder(cut: widget.big ? 16 : 11, side: edge),
                shadows: [if (depth > push) BoxShadow(color: l.shadow, offset: Offset(depth - push, depth - push))],
              ),
              child: Center(
                widthFactor: 1, heightFactor: 1,
                child: Text(
                  widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: widget.big
                      ? TextStyle(fontFamily: 'Poster', fontSize: 28, height: 1.1, fontWeight: FontWeight.w900, color: front)
                      : TextStyle(fontFamily: 'Gabarito', fontSize: 16, height: 1.2, fontWeight: FontWeight.w600, color: front),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pages of text and choices: a centred column, never too wide.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.children, this.width = 680, this.scroll});
  final List<Widget> children;
  final double width;
  final ScrollController? scroll;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final side = ((box.maxWidth - width) / 2).clamp(16.0, double.infinity);
    return ListView(controller: scroll, padding: EdgeInsets.fromLTRB(side, 20, side, 32), children: children);
  });
}

/// A pick-one row of slips.
class Picks<T> extends StatelessWidget {
  const Picks({super.key, required this.options, required this.chosen, required this.onPick});
  final Map<T, String> options;
  final bool Function(T) chosen;
  final ValueChanged<T> onPick;
  @override
  Widget build(BuildContext context) {
    final l = context.look;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final e in options.entries)
        Sheet(
          selected: chosen(e.key),
          color: chosen(e.key) ? l.ink : l.card,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: () => onPick(e.key),
          // A choice carries its tick: a button never does.
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (chosen(e.key)) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.check, size: 18, color: l.ground)),
            Flexible(child: Text(e.value, style: context.type.titleMedium!.copyWith(fontSize: 16, color: chosen(e.key) ? l.ground : l.ink))),
          ]),
        ),
    ]);
  }
}
