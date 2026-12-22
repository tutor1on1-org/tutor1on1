import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

// Only token rotation is serialized across tabs. Learning requests and page
// startup never wait for a browser business-data lock.
Future<T> authLock<T>(Future<T> Function() action) async {
  late T result;
  (Object, StackTrace)? failure;
  final abort = web.AbortController();
  final timer = Timer(const Duration(seconds: 20), () => abort.abort());
  try {
    await web.window.navigator.locks
        .request(
          'agent-tutor-auth',
          web.LockOptions(mode: 'exclusive', signal: abort.signal),
          ((web.Lock? lock) {
            timer.cancel();
            return action().then<JSAny?>((value) {
              result = value;
              return null;
            }, onError: (Object error, StackTrace stack) {
              failure = (error, stack);
              return null;
            }).toJS;
          }).toJS,
        )
        .toDart;
  } finally {
    timer.cancel();
  }
  if (failure != null) Error.throwWithStackTrace(failure!.$1, failure!.$2);
  return result;
}
