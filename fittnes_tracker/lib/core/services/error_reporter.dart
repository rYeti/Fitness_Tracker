import 'dart:async';

import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/core/network/shared_http_adapter.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Sends uncaught Dart errors to `POST api/client-errors`, which logs them.
/// Best-effort: a report that fails is dropped, never retried and never
/// thrown. Debug builds don't send: the console already shows the error.
/// See docs/error-reporting.md.
///
/// Its own [Dio] rather than `ApiClient`, whose refresh-and-retry would run
/// for a report and whose failures could themselves be reported.
class ErrorReporter {
  ErrorReporter._();

  /// An error thrown in `build()` fires on every frame; one run sends at most
  /// this many reports, each distinct error once.
  static const _maxPerRun = 20;
  static final _seen = <String>{};
  static String? _version;
  static final _dio = Dio(
    BaseOptions(
      baseUrl: serverUrlDefault,
      contentType: 'application/json',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  )..httpClientAdapter = sharedHttpAdapter ?? HttpClientAdapter();

  /// Called once per isolate, before anything that can fail.
  static void install() {
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      report(details.exception, details.stack,
          context: details.context?.toDescription());
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error, stack);
      return true;
    };
  }

  static void report(Object error, StackTrace? stack, {String? context}) {
    if (kDebugMode) return;
    unawaited(_send(error, stack, context).catchError((_) {}));
  }

  static Future<void> _send(
    Object error,
    StackTrace? stack,
    String? context,
  ) async {
    final trace = stack?.toString() ?? '';
    final key = '${error.runtimeType}|${trace.split('\n').first}';
    if (_seen.length >= _maxPerRun || !_seen.add(key)) return;

    _version ??= await PackageInfo.fromPlatform()
        .then((info) => '${info.version}+${info.buildNumber}');
    final token = await SecureTokenStorage.getToken();
    await _dio.post<void>(
      'api/client-errors',
      // Trimmed to the API's limits, which would refuse the whole report.
      data: {
        'type': _cut('${error.runtimeType}', 200),
        'message': _cut('$error', 2000),
        'stack': _cut(trace, 8000),
        'context': context == null ? null : _cut(context, 500),
        'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        'version': _cut(_version!, 32),
      },
      options: Options(
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ),
    );
  }

  static String _cut(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);
}
