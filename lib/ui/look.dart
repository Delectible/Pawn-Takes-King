import 'package:flutter/material.dart';

import '../core/judge.dart';

/// The app's colours: a lilac board on a lilac-grey ground, plum ink, and
/// three path colours that stay apart on both square colours. Paths always
/// carry a letter too, never colour alone.
@immutable
class Look extends ThemeExtension<Look> {
  const Look({
    required this.ground, required this.card, required this.ink, required this.soft, required this.line,
    required this.light, required this.dark, required this.words, required this.good, required this.bad,
  });
  final Color ground, card, ink, soft, line, light, dark, good, bad;

  /// The path colours for text on [card].
  final List<Color> words;

  static const paths = [Color(0xFF08766A), Color(0xFFB85000), Color(0xFFAD1F6B)];
  static const red = Color(0xFFD9372C);

  static const day = Look(
    ground: Color(0xFFE6E0F0), card: Color(0xFFFCFAFF), ink: Color(0xFF241A35), soft: Color(0xFF62567A),
    line: Color(0xFFCDC3DE), light: Color(0xFFF1ECF9), dark: Color(0xFFA894C6), words: paths,
    good: Color(0xFF08766A), bad: Color(0xFFBF2A20),
  );
  static const night = Look(
    ground: Color(0xFF1B1526), card: Color(0xFF281F37), ink: Color(0xFFF2EDF9), soft: Color(0xFFB4A8C9),
    line: Color(0xFF43375A), light: Color(0xFFD2C7E4), dark: Color(0xFF806CA3),
    words: [Color(0xFF5CD0BC), Color(0xFFFFA25C), Color(0xFFF78ABF)],
    good: Color(0xFF5CD0BC), bad: Color(0xFFFF8A7E),
  );

  static Look of(BuildContext c) => Theme.of(c).extension<Look>()!;
  Color verdict(Verdict v) => v.isBad ? bad : v == Verdict.slip ? words[1] : good;

  @override
  Look copyWith() => this;
  @override
  Look lerp(Look? other, double t) => t < .5 ? this : other ?? this;

  ThemeData theme(Brightness b) => ThemeData(
    brightness: b,
    fontFamily: 'Gabarito',
    scaffoldBackgroundColor: ground,
    colorScheme: ColorScheme.fromSeed(seedColor: dark, brightness: b, surface: ground, onSurface: ink, primary: ink, onPrimary: card),
    extensions: [this],
    textTheme: TextTheme(
      headlineLarge: TextStyle(fontSize: 34, height: 1.05, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.5),
      titleLarge: TextStyle(fontSize: 21, height: 1.15, fontWeight: FontWeight.w800, color: ink),
      titleMedium: TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w600, color: ink),
      bodyLarge: TextStyle(fontSize: 16, height: 1.4, color: ink),
      bodyMedium: TextStyle(fontSize: 15, height: 1.35, color: ink),
      bodySmall: TextStyle(fontSize: 14, height: 1.3, color: soft),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card, indicatorColor: light.withValues(alpha: b == Brightness.light ? 1 : .18), height: 64,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Gabarito', fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
      iconTheme: WidgetStatePropertyAll(IconThemeData(color: ink)),
    ),
  );
}

extension LookText on BuildContext {
  Look get look => Look.of(this);
  TextTheme get type => Theme.of(this).textTheme;
}

/// The one button. [quiet] for everything that isn't the main thing to do.
class Btn extends StatelessWidget {
  const Btn(this.label, this.onTap, {super.key, this.icon, this.quiet = false, this.color, this.wide = false});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool quiet, wide;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final style = FilledButton.styleFrom(
      minimumSize: Size(wide ? double.infinity : 0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      backgroundColor: quiet ? Colors.transparent : color ?? l.ink,
      foregroundColor: quiet ? l.ink : color == null ? l.ground : Colors.white,
      disabledBackgroundColor: quiet ? Colors.transparent : l.line,
      disabledForegroundColor: l.soft.withValues(alpha: .7),
      side: quiet ? BorderSide(color: l.line, width: 1.5) : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontFamily: 'Gabarito', fontSize: 16, fontWeight: FontWeight.w600),
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return icon == null
        ? FilledButton(onPressed: onTap, style: style, child: text)
        : FilledButton.icon(onPressed: onTap, style: style, icon: Icon(icon, size: 20), label: text);
  }
}

/// Pages of text and choices: a centred column, never too wide.
class PageColumn extends StatelessWidget {
  const PageColumn({super.key, required this.children, this.width = 680});
  final List<Widget> children;
  final double width;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final side = ((box.maxWidth - width) / 2).clamp(16.0, double.infinity);
    return ListView(padding: EdgeInsets.fromLTRB(side, 20, side, 32), children: children);
  });
}

/// A pick-one row of chips.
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
        Semantics(
          button: true, selected: chosen(e.key),
          child: Material(
            color: chosen(e.key) ? l.ink : l.card,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onPick(e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Text(e.value, style: context.type.titleMedium!.copyWith(fontSize: 16, color: chosen(e.key) ? l.ground : l.ink)),
              ),
            ),
          ),
        ),
    ]);
  }
}
