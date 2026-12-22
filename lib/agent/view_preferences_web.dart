import 'package:web/web.dart' as web;

String? readViewPreferences(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeViewPreferences(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {
    // Browser restrictions must not prevent using the tree for this visit.
  }
}
