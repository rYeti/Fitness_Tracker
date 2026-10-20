import 'package:dio/dio.dart';

/// The machine-readable reason in an API refusal's body, e.g. `seat_limit_reached`
/// from `{ "error": "seat_limit_reached", … }`, or null when [error] isn't a
/// refusal that carries one: not a Dio error, no answer at all (offline, timed
/// out), a body that isn't a JSON object, or an `error` that isn't a string.
///
/// The API's newer endpoints answer every refusal a client must tell apart this
/// way; its `message` is English only and never shown. Read it here, once,
/// rather than unwrapping `response.data` at each call site — a body that isn't
/// shaped as expected is then one decision, not eight.
String? apiErrorCode(Object? error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  final code = data is Map ? data['error'] : null;
  return code is String ? code : null;
}
