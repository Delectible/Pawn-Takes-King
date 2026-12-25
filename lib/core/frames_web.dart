import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

JSObject? get _frames => globalContext['fasterFrames'] as JSObject?;

/// Chrome on Android, which holds pages to 60 frames a second.
bool get fasterOffered => _frames?['offered'].dartify() == true;

/// This page started with it on.
bool get fasterOn => _frames?['on'].dartify() == true;

/// How it's going: frames a second (0 while not known, or when the page's own
/// frames took over), pictures shown and how many came late. Null: it's off.
({int hz, int shown, int late})? get fasterSays {
  final f = _frames;
  if (f == null || !fasterOn) return null;
  int n(String k) => ((f[k].dartify() as num?) ?? 0).round();
  return (hz: f['clock'].dartify() == 'worker' ? n('hz') : 0, shown: n('shown'), late: n('slipped'));
}

/// It's chosen before the app loads, so the page starts again.
void setFaster(bool on) {
  _frames?.callMethod('set'.toJS, on.toJS);
  web.window.location.reload();
}
