import 'package:flutter/material.dart';

import '../../core/frames.dart' if (dart.library.js_interop) '../../core/frames_web.dart' as frames;
import '../../ui/look.dart';

/// The switch for the faster-frames trial. Not there where it can't help.
class FasterFrames extends StatefulWidget {
  const FasterFrames({super.key, this.offered, this.on, this.says, this.set});

  /// Given by tests; else the browser says.
  final bool? offered, on;
  final ({int hz, int shown, int late})? Function()? says;
  final ValueChanged<bool>? set;
  @override
  State<FasterFrames> createState() => _FasterFramesState();
}

class _FasterFramesState extends State<FasterFrames> {
  late final bool _on = widget.on ?? frames.fasterOn;
  String? _said;

  void _measure() {
    final s = (widget.says ?? () => frames.fasterSays)();
    setState(() => _said = s == null || s.hz == 0
        ? 'Not known yet, or it isn’t working here. Scroll for a few seconds and tap again.'
        : '${s.hz} frames a second. ${s.late} of ${s.shown} came late.');
  }

  @override
  Widget build(BuildContext context) {
    if (!(widget.offered ?? frames.fasterOffered) && !_on) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Faster frames, a trial', style: context.type.titleLarge),
        const SizedBox(height: 4),
        Text(
          _on
              ? 'On. Turn it off if anything jumps or flickers. Battery saver holds the screen to 60.'
              : 'Chrome draws 60 frames a second, even on a 120 screen. This gets around that. It uses more battery, and the app starts again.',
          style: context.type.bodyMedium,
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Btn(_on ? 'Turn it off' : 'Turn it on', () => (widget.set ?? frames.setFaster)(!_on), quiet: _on),
          if (_on) Btn('How fast is it?', _measure, quiet: true),
        ]),
        if (_said != null) ...[const SizedBox(height: 10), Semantics(liveRegion: true, child: Text(_said!, style: context.type.titleMedium))],
      ]),
    );
  }
}
