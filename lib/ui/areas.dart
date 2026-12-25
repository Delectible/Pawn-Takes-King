import 'package:flutter/material.dart';

import '../main.dart';
import '../features/settings/settings_page.dart';
import 'look.dart';
import 'paper.dart';

/// The kinds of things to do, each with one colour and one piece wherever it
/// shows up: on its card, and across the top of its pages.
enum Area {
  play(Color(0xFFD42E1C), 'p'),
  climb(Color(0xFF55479C), 'q'),
  mistakes(Color(0xFFB0402A), 'p'),
  openings(Color(0xFF136F73), 'n'),
  endings(Color(0xFF7B3F61), 'k'),
  puzzles(Color(0xFF2B6CA3), 'r'),
  games(Color(0xFF6A5A2A), 'b');

  const Area(this.color, this.piece);
  final Color color;
  final String piece;
}

const _on = Color(0xFFFFF7E9);

/// The strip across the top of a page: its area's colour, so you always know
/// what you're looking at.
AppBar areaBar(BuildContext context, Area a, String title, {String? sub, List<Widget>? actions}) => AppBar(
  backgroundColor: a.color, foregroundColor: _on, scrolledUnderElevation: 0, toolbarHeight: 48, titleSpacing: 0,
  title: Row(children: [
    ExcludeSemantics(child: PieceIcon(a.piece, white: true, size: 30, shadow: false)),
    const SizedBox(width: 8),
    Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: context.type.titleMedium!.copyWith(color: _on), maxLines: 1, overflow: TextOverflow.ellipsis),
        if (sub != null) Text(sub, style: context.type.bodySmall!.copyWith(color: _on), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    ),
  ]),
  actions: actions,
);

/// Something to do: the area's colour and piece on the left, what it is, how
/// it stands, and one button that starts it. A chevron says that the card
/// itself opens more.
class AreaCard extends StatelessWidget {
  const AreaCard(this.area, {super.key, required this.title, this.text, this.go, this.onGo, this.onTap, this.child, this.side});
  final Area area;
  final String title;
  final String? text, go;
  final VoidCallback? onGo, onTap;

  /// More, under the button; and something next to the title.
  final Widget? child, side;

  @override
  Widget build(BuildContext context) {
    final t = context.type, l = context.look;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Sheet(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: Stack(children: [
          Positioned(left: 0, top: 0, bottom: 0, width: 62, child: ColoredBox(color: area.color)),
          Positioned(left: 5, top: 10, child: ExcludeSemantics(child: PieceIcon(area.piece, white: true, size: 52, shadow: false))),
          Padding(
            padding: const EdgeInsets.fromLTRB(76, 13, 12, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(title, style: t.titleLarge)),
                ?side,
                if (onTap != null) Icon(Icons.chevron_right, color: l.soft),
              ]),
              if (text != null) ...[const SizedBox(height: 3), Text(text!, style: t.bodyMedium)],
              if (go != null) ...[const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: Btn(go!, onGo, color: area.color))],
              if (child != null) ...[const SizedBox(height: 10), child!],
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The way to the settings, in the same corner everywhere.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, this.color});
  final Color? color;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Settings',
    icon: Icon(Icons.settings, color: color ?? context.look.ink, size: 26),
    onPressed: () => Navigator.push(context, page<void>(const SettingsPage())),
  );
}

/// The name of a tab, with the settings beside it.
class TabTitle extends StatelessWidget {
  const TabTitle(this.words, {super.key});
  final String words;
  @override
  Widget build(BuildContext context) => Row(children: [Expanded(child: Text(words, style: context.type.headlineLarge)), const SettingsButton()]);
}
