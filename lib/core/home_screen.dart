/// How this browser puts the app on the home screen (web/offline.js): empty
/// when it can't, or it's there already. Tests set it.
String homeWay() => testWay;
String testWay = '';

/// The browser's own question, where it has one.
Future<bool> askToAdd() async => true;

/// Is a copy kept for use without a connection? Null when it can't be.
bool? offlineReady() => null;

/// Either answer may have changed.
void onHomeChange(void Function() f) {}
