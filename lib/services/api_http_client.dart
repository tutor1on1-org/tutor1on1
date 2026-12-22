import 'dart:async';

import 'package:http/http.dart' as http;

import 'startup_timing.dart';

class FirstPartyMetadataTimeout implements Exception {
  FirstPartyMetadataTimeout(this.path, this.timeout);

  final String path;
  final Duration timeout;

  @override
  String toString() =>
      'Request to $path exceeded ${timeout.inSeconds} seconds and was cancelled.';
}

Future<http.Response> sendFirstPartyMetadataRequest({
  required http.Client client,
  required String method,
  required Uri uri,
  Map<String, String>? headers,
  String? body,
  Duration timeout = const Duration(seconds: 15),
}) {
  return StartupTiming.measure('http.$method.${uri.path}', () async {
    final abort = Completer<void>();
    final request =
        http.AbortableRequest(method, uri, abortTrigger: abort.future);
    if (headers != null) request.headers.addAll(headers);
    if (body != null) request.body = body;
    final timer = Timer(timeout, () => abort.complete());
    try {
      // Await transport cancellation so timed-out requests release resources.
      return await http.Response.fromStream(await client.send(request));
    } on http.RequestAbortedException {
      throw FirstPartyMetadataTimeout(uri.path, timeout);
    } finally {
      timer.cancel();
    }
  });
}

Future<http.Response> sendFirstPartyMultipartRequest({
  required http.Client client,
  required Uri uri,
  required void Function(http.MultipartRequest request) configure,
  Duration timeout = const Duration(minutes: 2),
}) {
  return StartupTiming.measure('http.POST.${uri.path}', () async {
    final abort = Completer<void>();
    final request =
        http.AbortableMultipartRequest('POST', uri, abortTrigger: abort.future);
    configure(request);
    final timer = Timer(timeout, abort.complete);
    try {
      return await http.Response.fromStream(await client.send(request));
    } on http.RequestAbortedException {
      throw FirstPartyMetadataTimeout(uri.path, timeout);
    } finally {
      timer.cancel();
    }
  });
}
