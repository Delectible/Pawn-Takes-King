import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'wire.dart' show Answer;

export 'wire.dart' show Answer, Wire;

@JS('Response')
extension type _Body._(JSObject _) implements JSObject {
  external factory _Body(web.ReadableStream s);
  external JSPromise<JSArrayBuffer> arrayBuffer();
  external JSPromise<JSString> text();
}

Future<Answer> wire(String what, {required String key, int rev = 0, String? text, bool packed = false}) async {
  JSAny? body = text?.toJS;
  if (packed && text != null) {
    final s = web.Blob([text.toJS].toJS).stream().pipeThrough(web.CompressionStream('gzip') as web.ReadableWritablePair);
    body = await _Body(s).arrayBuffer().toDart;
  }
  final h = web.Headers()
    ..set('X-Key', key)
    ..set('X-Rev', '$rev')
    ..set('Content-Type', 'application/octet-stream');
  final r = await web.window.fetch('/api/$what'.toJS, web.RequestInit(method: 'POST', headers: h, body: body, credentials: 'omit', cache: 'no-store', referrerPolicy: 'no-referrer')).toDart;
  var out = '';
  if (r.status == 200) {
    if (r.headers.get('content-type') == 'application/octet-stream') {
      out = (await _Body(r.body!.pipeThrough(web.DecompressionStream('gzip') as web.ReadableWritablePair)).text().toDart).toDart;
    } else {
      out = (await r.text().toDart).toDart;
    }
  }
  return Answer(r.status, rev: int.tryParse(r.headers.get('x-rev') ?? '') ?? 0, name: r.headers.get('x-name'), body: out);
}

void onSight(void Function(bool shown) f) {
  web.document.addEventListener('visibilitychange', ((web.Event _) => f(web.document.visibilityState == 'visible')).toJS);
  web.window.addEventListener('online', ((web.Event _) => f(true)).toJS);
}
