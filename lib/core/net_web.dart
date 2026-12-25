import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'net.dart' show NetFail;

export 'net.dart' show NetFail;

Future<String> getText(String url) async {
  final web.Response r;
  try {
    r = await web.window.fetch(url.toJS, // The browser's own copy may be old: ask if there's a newer one.
      web.RequestInit(credentials: 'omit', cache: 'no-cache', referrerPolicy: 'no-referrer')).toDart;
  } catch (_) {
    throw const NetFail(0);
  }
  if (!r.ok) throw NetFail(r.status);
  return (await r.text().toDart).toDart;
}
