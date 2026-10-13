import 'package:dio/dio.dart';

/// Whether a failed request may still have created what it asked for: it never
/// got an answer (a timeout, a dropped connection), or the server answered with
/// an error of its own. Any other answer — a 4xx — is a refusal, and nothing was
/// made.
///
/// What decides whether a write that carries the id of the thing it creates may
/// be sent again under the same id (docs/trainer-nutrition-targets.md §8): kept
/// where the thing may exist, so the retry resolves to it, and dropped after a
/// refusal, which a retry would only meet again.
bool mayHaveReachedServer(Object e) {
  if (e is! DioException) return false;
  final status = e.response?.statusCode;
  return status == null || status >= 500;
}

/// A write the server refused because the trainer's licence has lapsed
/// (`RequireEntitledLicenceFilter`'s 402) — worth saying, since retrying can't
/// help.
bool isLicenceLapsed(Object e) =>
    e is DioException && e.response?.statusCode == 402;
