/// Tests and phones: no network yet.
Future<String> getText(String url) => throw const NetFail(0);

/// A page that didn't come: 0 when there was no answer at all.
class NetFail implements Exception {
  const NetFail(this.status);
  final int status;
}
