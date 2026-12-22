import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

Stream<void> authStorageEvents() {
  late StreamController<void> controller;
  final callback = ((web.StorageEvent event) {
    final key = event.key;
    if (key == null ||
        key.endsWith('.auth_access_token') ||
        key.endsWith('.auth_refresh_token')) {
      controller.add(null);
    }
  }).toJS;
  controller = StreamController<void>(
    onListen: () => web.window.addEventListener('storage', callback),
    onCancel: () => web.window.removeEventListener('storage', callback),
  );
  return controller.stream;
}
