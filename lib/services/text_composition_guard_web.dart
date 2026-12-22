import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Supplements Flutter's composing range, which its web semantics input path
/// does not populate. Only observes the focused editor; never changes DOM input.
class TextCompositionGuard {
  TextCompositionGuard({
    required bool Function() isFocused,
    required void Function() onEnd,
  }) {
    _start = ((web.Event event) {
      if (isFocused()) {
        _pendingEnd?.cancel();
        _target = event.target;
      }
    }).toJS;
    _end = ((web.Event event) {
      if (_target != null && event.target == _target) {
        _target = null;
        _pendingEnd?.cancel();
        // Let Flutter process the final input/selection events first.
        _pendingEnd = Timer(Duration.zero, onEnd);
      }
    }).toJS;
    web.document.addEventListener('compositionstart', _start, true.toJS);
    web.document.addEventListener('compositionend', _end, true.toJS);
    web.document.addEventListener('focusout', _end, true.toJS);
  }

  late final JSFunction _start;
  late final JSFunction _end;
  web.EventTarget? _target;
  Timer? _pendingEnd;

  bool get isComposing => _target != null;

  void dispose() {
    _pendingEnd?.cancel();
    web.document.removeEventListener('compositionstart', _start, true.toJS);
    web.document.removeEventListener('compositionend', _end, true.toJS);
    web.document.removeEventListener('focusout', _end, true.toJS);
    _target = null;
  }
}
