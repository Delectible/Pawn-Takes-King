import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Hands the browser a file to save.
void saveFile(String name, String text) {
  final url = web.URL.createObjectURL(web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: 'application/json')));
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.append(a);
  a
    ..click()
    ..remove();
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}

/// Lets you choose one; null when you change your mind.
Future<String?> pickFile([String kinds = '.json,application/json']) {
  final done = Completer<String?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = kinds;
  input
    ..onchange = ((web.Event _) {
      final f = input.files?.item(0);
      if (f == null) return done.complete(null);
      f.text().toDart.then((t) => done.complete(t.toDart), onError: done.completeError).ignore();
    }).toJS
    ..oncancel = ((web.Event _) => done.complete(null)).toJS
    ..click();
  return done.future;
}
