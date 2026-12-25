/// What the server said. [body] is unpacked text, empty when there was none.
class Answer {
  const Answer(this.status, {this.rev = 0, this.name, this.body = ''});
  final int status, rev;
  final String? name;
  final String body;
}

/// One call to our own server; packed text both ways. Throws when there's no
/// connection. Tests put their own in `Online`.
typedef Wire = Future<Answer> Function(String what, {required String key, int rev, String? text, bool packed});

/// Not in a browser: there's no server to ask.
Future<Answer> wire(String what, {required String key, int rev = 0, String? text, bool packed = false}) async => throw StateError('no server');

/// When the page is put away, and when it or the connection is back.
void onSight(void Function(bool shown) f) {}

