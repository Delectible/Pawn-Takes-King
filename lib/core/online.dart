import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'wire.dart' if (dart.library.js_interop) 'wire_web.dart';

/// Your training, saved on our server under your Chess.com name, and the same
/// on every device where you type it. This device's private key says which
/// training it has open; a name can be taken off it again.
class Online extends ChangeNotifier {
  Online(this._p, this.store, {Wire? send, this.wait = const Duration(seconds: 5), this.between = const Duration(seconds: 25)}) : _send = send ?? wire {
    try {
      final j = jsonDecode(_p.getString('online') ?? '{}') as Map<String, dynamic>;
      _key = j['key'] as String? ?? '';
      _rev = j['rev'] as int? ?? 0;
      _dirty = j['dirty'] as bool? ?? false;
      off = j['off'] as bool? ?? false;
      savedAt = j['at'] as int?;
    } catch (e) {
      debugPrint('online: $e');
    }
    store.onChange = _changed;
  }
  static Online? it;

  final SharedPreferences _p;
  final Store store;
  final Wire _send;

  /// How long after a change it's saved, and the least time between two.
  final Duration wait, between;

  String _key = '';
  int _rev = 0;
  bool _dirty = false;

  /// You chose to keep it on this device only.
  bool off = false;

  /// When it was last the same here and there, and whether the last try failed.
  int? savedAt;
  bool failed = false, busy = false;

  /// Deleted from another device: said once.
  bool gone = false;

  /// Where this training is open: the kind of device, last seen, this one.
  List<({String kind, DateTime seen, bool here})> devices = [];

  bool get on => _key.isNotEmpty && !off;

  /// There's a name and no online copy yet: it's made at the next chance.
  bool get toStart => !on && !off && store.name.isNotEmpty;

  /// Started by itself for a name from before 0.8.0: said once, on home.
  final started = ValueNotifier('');

  Timer? _soon;
  DateTime _last = DateTime(2000);
  Future<void> _queue = Future.value();

  void _write() => _p.setString('online', jsonEncode({'key': _key, 'rev': _rev, 'dirty': _dirty, 'off': off, 'at': ?savedAt}));

  Future<T> _alone<T>(Future<T> Function() f) {
    final out = _queue.then((_) async {
      busy = true;
      notifyListeners();
      try {
        return await f();
      } finally {
        busy = false;
        notifyListeners();
      }
    });
    _queue = out.then((_) {}, onError: (_) {});
    return out;
  }

  void _changed() {
    if (!on && !toStart) return;
    if (on && !_dirty) {
      _dirty = true;
      _write();
    }
    if (_soon?.isActive ?? false) return;
    final since = DateTime.now().difference(_last), rest = between - since;
    _soon = Timer(rest > wait ? rest : wait, () => sync().ignore());
  }

  /// Makes here and there the same. False when it couldn't: it's tried again.
  Future<bool> sync() async {
    if (!toStart) return _alone(_same);
    final name = store.name;
    _last = DateTime.now();
    if (!await open(name)) return false;
    started.value = name;
    return true;
  }

  Future<bool> _same() async {
    if (!on) return false;
    _soon?.cancel();
    _last = DateTime.now();
    try {
      for (var i = 0; i < 4; i++) {
        final had = _dirty, mark = store.changes;
        final a = had ? await _send('save', key: _key, rev: _rev, text: store.backup(), packed: true) : await _send('read', key: _key, rev: _rev);
        if (a.status == 410) return _wasDeleted();
        if (a.status == 409) {
          // Trained in two places: both are kept.
          final b = await _send('read', key: _key);
          if (b.status == 410) return _wasDeleted();
          if (b.status != 200 && b.status != 204) break;
          // Unlinked elsewhere: that account's games don't come back from here.
          if (b.name == '' && store.name.isNotEmpty) store.forgetSite();
          if (b.body.isNotEmpty) store.restore(b.body);
          _rev = b.rev;
          _named(b.name);
          _write();
          continue;
        }
        if (a.status != 200 && a.status != 204) break;
        // Something was played meanwhile: it isn't written over.
        if (!had && a.status == 200) {
          if (store.changes != mark) continue;
          store.take(a.body);
        }
        _rev = a.rev;
        if (had) _dirty = store.changes != mark;
        // A training with a name and nothing in it yet.
        if (!had && a.rev == 0) {
          _dirty = true;
          continue;
        }
        _named(a.name);
        savedAt = DateTime.now().millisecondsSinceEpoch;
        failed = false;
        _write();
        if (_dirty) _changed();
        return true;
      }
    } catch (e) {
      debugPrint('online: $e');
    }
    failed = true;
    return false;
  }

  void _named(String? n) {
    if (n != null) store.rename(n);
  }

  bool _wasDeleted() {
    _shut();
    off = gone = true;
    _write();
    return false;
  }

  void _shut() {
    _soon?.cancel();
    _key = '';
    _rev = 0;
    _dirty = false;
    savedAt = null;
    devices = [];
    failed = false;
  }

  void _about(String body) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    devices = [
      for (final d in (j['devices'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
        (kind: d['kind'] as String, seen: DateTime.fromMillisecondsSinceEpoch(d['seen'] as int), here: d['here'] as bool),
    ];
  }

  /// Which devices have it open. Quietly nothing without a connection.
  Future<void> look() => _alone(() async {
    if (!on) return;
    try {
      final a = await _send('info', key: _key);
      if (a.status == 200) _about(a.body);
    } catch (e) {
      debugPrint('online: $e');
    }
  });

  static String _newKey() {
    final r = Random.secure();
    return [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Is there a training under [name]? Null when the server can't be reached.
  Future<bool?> known(String name) => _alone(() async {
    try {
      final a = await _send('open', key: _key.isEmpty ? _newKey() : _key, text: jsonEncode({'name': name, 'ask': true}));
      return a.status == 200 ? (jsonDecode(a.body) as Map<String, dynamic>)['found'] as bool : null;
    } catch (e) {
      debugPrint('online: $e');
      return null;
    }
  });

  /// Opens the training saved under [name], or starts one. What's on this
  /// device is added to it; when [fresh] it's another person's or account's,
  /// and goes from the device instead, saved online first if that's on.
  /// False when the server can't be reached: nothing changed then.
  Future<bool> open(String name, {bool fresh = false}) => _alone(() async {
    try {
      if (fresh && on && _dirty && !await _same()) return false;
      final key = _key.isEmpty ? _newKey() : _key;
      final a = await _send('open', key: key, text: jsonEncode({'name': name}));
      if (a.status != 200) return false;
      final j = jsonDecode(a.body) as Map<String, dynamic>;
      _key = key;
      _rev = 0;
      off = gone = false;
      if (fresh) store.clear();
      // Told apart by _same: an empty one there is filled, a full one joined.
      _dirty = !store.isBare;
      store.rename(j['name'] as String);
      _about(a.body);
      _write();
      await _same();
      return true;
    } catch (e) {
      debugPrint('online: $e');
      return false;
    }
  });

  /// The name no longer opens this training, and what came from that account
  /// goes from it. False without a connection: nothing changed then.
  Future<bool> unlink() => _alone(() async {
    if (on) {
      try {
        final a = await _send('unlink', key: _key);
        if (a.status == 410) return _wasDeleted();
        if (a.status != 200) return false;
        _about(a.body);
      } catch (e) {
        debugPrint('online: $e');
        return false;
      }
    }
    store.forgetSite();
    if (on) await _same();
    return true;
  });

  /// Deletes the online copy. What's on the devices stays there.
  Future<bool> stop() => _alone(() async {
    if (on) {
      try {
        final a = await _send('delete', key: _key);
        if (a.status != 200 && a.status != 410) return false;
      } catch (_) {
        return false;
      }
    }
    _shut();
    off = true;
    gone = false;
    _write();
    return true;
  });
}
