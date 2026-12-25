import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('ptk')
external _Ptk? get _ptk;

extension type _Ptk._(JSObject _) implements JSObject {
  external String way();
  external JSPromise<JSBoolean> add();
  external String get offline;
}

String homeWay() => _ptk?.way() ?? '';
Future<bool> askToAdd() async => (await _ptk!.add().toDart).toDart;
bool? offlineReady() => switch (_ptk?.offline) { 'yes' => true, 'no' => false, _ => null };
void onHomeChange(void Function() f) => web.window.addEventListener('ptk', ((web.Event _) => f()).toJS);
