import 'dart:js_interop';
import 'dart:math';

import 'package:web/web.dart' as web;

import 'sound.dart' show Knock;

export 'sound.dart' show Knock;

web.AudioContext? _c;
web.AudioBuffer? _noise;

/// Browsers only play after a tap: called from one.
void wakeSound() {
  try {
    final c = _c ??= web.AudioContext();
    if (c.state != 'running') c.resume().toDart.then((_) {}, onError: (_) {}).ignore();
  } catch (_) {
    // No sound here.
  }
}

/// Wood on wood, made here rather than loaded: a short click of filtered
/// noise and a low thump under it. [after] in seconds.
void knock(Knock k, {double after = 0}) {
  final c = _c;
  if (c == null || c.state != 'running') return;
  final t = c.currentTime + after;
  void hit(double at, double pitch, double loud) {
    if (_noise == null) {
      final n = (c.sampleRate * .06).round(), r = Random(3);
      final b = _noise = c.createBuffer(1, n, c.sampleRate);
      final d = b.getChannelData(0).toDart;
      for (var i = 0; i < n; i++) {
        d[i] = (r.nextDouble() * 2 - 1) * exp(-i / n * 9);
      }
      // In WebAssembly toDart may be a copy: give it back.
      b.copyToChannel(d.toJS, 0);
    }
    final click = c.createBufferSource()..buffer = _noise, band = c.createBiquadFilter()..type = 'bandpass', g = c.createGain();
    band
      ..frequency.value = 900 * pitch
      ..Q.value = 1.3;
    g.gain.value = loud * 1.5;
    click.connect(band);
    band.connect(g);
    g.connect(c.destination);
    click.start(at);
    final thump = c.createOscillator(), low = c.createGain();
    thump.frequency
      ..setValueAtTime(210 * pitch, at)
      ..exponentialRampToValueAtTime(90 * pitch, at + .07);
    low.gain
      ..setValueAtTime(loud * .5, at)
      ..exponentialRampToValueAtTime(.001, at + .09);
    thump.connect(low);
    low.connect(c.destination);
    thump
      ..start(at)
      ..stop(at + .1);
  }

  switch (k) {
    case Knock.move:
      hit(t, 1, .5);
    case Knock.take:
      hit(t, 1.25, .6);
      hit(t + .06, .8, .5);
    case Knock.check:
      hit(t, 1, .5);
      hit(t + .11, 1.7, .4);
    case Knock.end:
      hit(t, .9, .55);
      hit(t + .16, .75, .55);
      hit(t + .36, .55, .65);
  }
}
