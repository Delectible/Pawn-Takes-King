import 'package:flutter/material.dart';

import '../../core/files.dart' if (dart.library.js_interop) '../../core/files_web.dart';
import '../../core/store.dart';
import '../../ui/look.dart';

/// Save and restore: everything in one file.
class KeepGames extends StatefulWidget {
  const KeepGames({super.key});
  @override
  State<KeepGames> createState() => _KeepGamesState();
}

class _KeepGamesState extends State<KeepGames> {
  String? _said;

  void _save() {
    final s = Store.it, d = s.now();
    String two(int n) => '$n'.padLeft(2, '0');
    saveFile('pawn-takes-king-${d.year}-${two(d.month)}-${two(d.day)}.json', s.backup());
    setState(() => _said = 'Saved. Keep the file somewhere safe.');
  }

  Future<void> _load() async {
    String say;
    try {
      final f = await pickFile();
      if (f == null) return;
      final r = Store.it.restore(f);
      say = r.games + r.puzzles == 0
          ? 'You already had everything in that file.'
          : 'Added ${r.games} ${r.games == 1 ? 'game' : 'games'} and ${r.puzzles} ${r.puzzles == 1 ? 'puzzle' : 'puzzles'}.';
    } on FormatException {
      say = 'That isn’t a file saved from Pawn Takes King. Nothing was changed.';
    } catch (e) {
      debugPrint('restore: $e');
      say = 'The file couldn’t be read. Nothing was changed.';
    }
    if (mounted) setState(() => _said = say);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('Keep your games', style: context.type.titleLarge),
    const SizedBox(height: 4),
    Text(
      'Save everything to a file, and load it here or on another device. Loading adds to what you have. The file isn’t locked: anyone who has it can read it.',
      style: context.type.bodyMedium,
    ),
    const SizedBox(height: 12),
    Wrap(spacing: 8, runSpacing: 8, children: [Btn('Save to a file', _save), Btn('Load a file', _load, quiet: true)]),
    if (_said != null) ...[const SizedBox(height: 10), Semantics(liveRegion: true, child: Text(_said!, style: context.type.titleMedium))],
  ]);
}
