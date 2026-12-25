import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Asks the browser not to clear what's saved when it runs short of room.
/// Firefox would ask you a question for it: left alone there.
void keepSafe() {
  if (web.window.navigator.userAgent.contains('Firefox')) return;
  try {
    web.window.navigator.storage.persist().toDart.then((_) {}, onError: (_) {}).ignore();
  } catch (_) {
    // An old browser: it works without.
  }
}

/// After everything was erased.
void startAgain() {
  web.window.localStorage.removeItem('ptk.frames');
  web.window.location.reload();
}

/// The strips round the page follow light or dark as chosen in the app.
void pageColour(int rgb) {
  final all = web.document.querySelectorAll('meta[name=theme-color]');
  for (var i = 0; i < all.length; i++) {
    (all.item(i)! as web.HTMLMetaElement).content = '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }
}
