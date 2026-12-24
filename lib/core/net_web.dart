import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'net.dart' show NetFail;

export 'net.dart' show NetFail;

Future<String> getText(String url) async {
  final web.Response r;
  try {
    r = await web.window.fetch(url.toJS, web.RequestInit(credentials: 'omit', referrerPolicy: 'no-referrer')).toDart;
  } catch (_) {
    throw const NetFail(0);
  }
  if (!r.ok) throw NetFail(r.status);
  return (await r.text().toDart).toDart;
}
