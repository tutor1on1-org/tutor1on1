import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

// Bounded, timing-only diagnostics for slow foreground operations. Never include
// account identifiers, credentials, storage keys, payloads, or request bodies.
final _recent = <(String, int, bool, double)>[];
final _context = <String, String>{};
int _reportsSent = 0;
const _foregroundPhases = {
  'login.persist',
  'login.sync_including_lock',
  'logout.sync_including_lock',
  'logout.auth',
};

void note(String key, String value) {
  if (key == 'db_storage') _context[key] = value;
}

void record(String phase, int milliseconds, bool completed) {
  try {
    _record(phase, milliseconds, completed);
  } catch (_) {
    // Optional diagnostics must not affect the measured operation.
  }
}

void _record(String phase, int milliseconds, bool completed) {
  final now = web.window.performance.now();
  _recent.add((phase, milliseconds, completed, now));
  if (_recent.length > 160) _recent.removeAt(0);
  if (!_foregroundPhases.contains(phase) ||
      milliseconds < 1000 ||
      _reportsSent >= 6 ||
      const String.fromEnvironment('APP_LABEL') != 'agent_tutor' ||
      !const {'www.tutor1on1.org', 'tutor1on1.org'}
          .contains(web.window.location.hostname)) {
    return;
  }
  final operation = phase.startsWith('logout.') ? 'logout.' : 'login.';
  var start = now - milliseconds;
  for (final entry in _recent) {
    if (entry.$1 == '${operation}device' ||
        entry.$1 == '${operation}wait_for_tutor') {
      start = entry.$4 - entry.$2;
    }
  }
  final grouped = <String, List<int>>{};
  for (final entry in _recent) {
    if (entry.$4 < start) continue;
    final row = grouped.putIfAbsent(entry.$1, () => [0, 0, 0, 0]);
    row[0]++;
    row[1] += entry.$2;
    if (row[2] < entry.$2) row[2] = entry.$2;
    if (!entry.$3) row[3]++;
  }
  final entries = grouped.entries.toList()
    ..sort((a, b) => b.value[1].compareTo(a.value[1]));
  final report = <String, Object>{
    'v': 1,
    'release': RegExp(r'/releases/([a-zA-Z0-9.-]+)/')
            .firstMatch(web.document.baseURI)
            ?.group(1) ??
        'unversioned',
    'phase': phase,
    'ms': milliseconds,
    'ok': completed,
    'storage': _context['db_storage'] ?? 'unknown',
    'visible': web.document.visibilityState,
    'isolated': web.window.crossOriginIsolated,
    // Each row is [phase, count, total_ms, max_ms, failures].
    'timings': [
      for (final entry in entries.take(24)) [entry.key, ...entry.value],
    ],
  };
  final encoded = base64Url.encode(utf8.encode(jsonEncode(report)));
  if (encoded.length > 6000) return;
  _reportsSent++;
  unawaited(_sendReport(encoded));
}

Future<void> _sendReport(String encoded) async {
  final abort = web.AbortController();
  final timer = Timer(const Duration(seconds: 5), () => abort.abort());
  try {
    // This public health request is independent of auth and sync locks. The
    // existing access log receives only the bounded diagnostic summary.
    await web.window
        .fetch(
          'https://api.tutor1on1.org/health?client_sync_diag=$encoded'.toJS,
          web.RequestInit(
            method: 'GET',
            mode: 'no-cors',
            credentials: 'omit',
            cache: 'no-store',
            keepalive: true,
            signal: abort.signal,
          ),
        )
        .toDart;
  } catch (_) {
    // Diagnostic delivery must never change the outcome or duration of sync.
  } finally {
    timer.cancel();
  }
}

void mark(String phase) {
  web.window.performance.mark('tutor.startup.$phase');
}

void measure(String phase, String startMark) {
  web.window.performance.measure(
    'tutor.startup.$phase',
    'tutor.startup.$startMark'.toJS,
    'tutor.startup.$phase.end',
  );
}
