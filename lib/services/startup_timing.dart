import 'package:flutter/foundation.dart';

import 'startup_timing_stub.dart'
    if (dart.library.js_interop) 'startup_timing_web.dart' as platform;

class StartupTiming {
  static final Set<String> _milestones = {};
  static int _measurementId = 0;

  static void markOnce(String phase) {
    if (_milestones.add(phase)) {
      platform.mark(phase);
      debugPrint('[Tutor startup] $phase');
    }
  }

  static Future<T> measure<T>(String phase, Future<T> Function() action) async {
    final watch = Stopwatch()..start();
    final startMark = '$phase.${_measurementId++}.start';
    platform.mark(startMark);
    var completed = false;
    try {
      final result = await action();
      completed = true;
      return result;
    } finally {
      platform.mark('$phase.end');
      platform.measure(phase, startMark);
      debugPrint('[Tutor startup] $phase: ${watch.elapsedMilliseconds} ms '
          '(${completed ? 'complete' : 'failed'})');
      platform.record(phase, watch.elapsedMilliseconds, completed);
    }
  }

  static Future<T> trace<T>(String phase, Future<T> Function() action) async {
    final watch = Stopwatch()..start();
    var completed = false;
    try {
      final result = await action();
      completed = true;
      return result;
    } finally {
      platform.record(phase, watch.elapsedMilliseconds, completed);
    }
  }

  static void recordDuration(String phase, Duration duration) =>
      platform.record(phase, duration.inMilliseconds, true);

  static void note(String key, String value) => platform.note(key, value);
}
