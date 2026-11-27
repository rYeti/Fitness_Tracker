import 'package:ForgeForm/core/network/secure_token_storage.dart';
import 'package:ForgeForm/core/network/shared_http_adapter.dart';
import 'package:ForgeForm/core/network/token_refresh_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

class ApiClient {
  final Dio _dio;
  final Logger _logger;

  /// Whether a 401 should trigger a silent token refresh + retry.
  ///
  /// Must be false for [ApiClient]s used from the background sync isolate
  /// (see main.dart's Workmanager dispatcher): that isolate has its own
  /// [TokenRefreshService] instance, so a refresh triggered from there can
  /// race the foreground app's refresh. The server treats a reused
  /// already-rotated refresh token as a compromise signal and revokes the
  /// whole token chain, forcing a real logout for what was actually a
  /// harmless race. Background sync just lets a 401 fail the sync silently
  /// instead — the foreground app will refresh normally on its own.
  final bool allowTokenRefresh;

  /// Set once this client has learned its access token is dead for good.
  ///
  /// Every push catches a failure per row, so without this a session that has
  /// ended costs one request per pending row — 250 scheduled workouts were 250
  /// POSTs, each a 401. While it is set, requests to anything but `api/auth/`
  /// are answered locally with a 401 and never leave the device, so the rows
  /// stay dirty and the run ends quickly without touching the network. See
  /// docs/auth-session-expiry.md.
  ///
  /// Per instance on purpose: every sync run builds its own client, so a dead
  /// session costs one request per run, and a fresh sign-in needs no reset.
  bool _sessionEnded = false;

  /// The token the request that ended the session carried. A different stored
  /// token means somebody signed in again, which reopens a long-lived client.
  String? _endedToken;

  ApiClient({
    required String baseUrl,
    Map<String, String>? headers,
    this.allowTokenRefresh = true,
  }) : _dio = Dio(
        BaseOptions(
          baseUrl: baseUrl,
          headers: headers,
          contentType: 'application/json',
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
        ),
      ),

      _logger = Logger() {
    final shared = sharedHttpAdapter;
    if (shared != null) _dio.httpClientAdapter = shared;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await SecureTokenStorage.getToken();
          if (_sessionEnded && !options.path.contains('api/auth/')) {
            if (token == null || token == _endedToken) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 401),
                  type: DioExceptionType.badResponse,
                ),
                false,
              );
            }
            _sessionEnded = false;
            _endedToken = null;
          }
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
            options.extra['sentToken'] = token;
          }
          if (options.data != null && kDebugMode) {
            _logger.d('${options.method} ${options.path}');
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response != null) {
            _logger.e('${error.requestOptions.method} ${error.requestOptions.path} → ${error.response?.statusCode}');
          }

          final isAuthEndpoint = error.requestOptions.path.contains('api/auth/');
          final alreadyRetried = error.requestOptions.extra['retried'] == true;
          final sentToken = error.requestOptions.extra['sentToken'] as String?;
          if (error.response?.statusCode == 401 && !isAuthEndpoint) {
            if (allowTokenRefresh && !alreadyRetried) {
              final outcome = await TokenRefreshService.instance
                  .refreshIfNeeded(_dio.options.baseUrl);
              if (outcome == RefreshOutcome.refreshed) {
                final newToken = await SecureTokenStorage.getToken();
                final opts = error.requestOptions;
                opts.headers['Authorization'] = 'Bearer $newToken';
                opts.extra['retried'] = true;
                try {
                  final response = await _dio.fetch(opts);
                  return handler.resolve(response);
                } catch (_) {
                  return handler.next(error);
                }
              }
              if (outcome == RefreshOutcome.sessionEnded) {
                _endSession(sentToken);
              }
            } else if (!allowTokenRefresh && _isTokenRejection(error.response)) {
              // The background isolate cannot renew, so the only signal it
              // gets is the server's own verdict on the token.
              _endSession(sentToken);
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  String get baseUrl => _dio.options.baseUrl;

  void _endSession(String? sentToken) {
    _sessionEnded = true;
    _endedToken = sentToken;
  }

  /// Whether a 401 came from the auth middleware refusing the token, rather
  /// than from a controller refusing the request. JwtBearer's challenge names
  /// the scheme (`WWW-Authenticate: Bearer error="invalid_token"`); a
  /// controller's bare `Unauthorized()` — chat does this for "not your
  /// conversation", on a perfectly good token — carries no such header.
  static bool _isTokenRejection(Response? response) {
    final challenge = response?.headers.value('www-authenticate');
    return challenge != null && challenge.toLowerCase().startsWith('bearer');
  }

  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.get(
        path,
        queryParameters: queryParameters,
        options: options,
      );
      return response;
    } catch (e) {
      _logger.e('GET request failed: $e');
      rethrow;
    }
  }

  /// `GET api/Sync/changes`: every aggregate of the caller's that changed
  /// since [since], what was deleted since, and the `cursor` to send as
  /// [since] next time — or, with no [since], everything, and every deletion.
  /// See `docs/sync-architecture.md`, part three.
  ///
  /// [since] goes back exactly as the server wrote it; Dio encodes it, so an
  /// offset's `+` is not read as a space.
  Future<Map<String, dynamic>> getChanges(String? since) async {
    final response = await get(
      'api/Sync/changes',
      queryParameters: {if (since != null) 'since': since},
    );
    return (response.data as Map).cast<String, dynamic>();
  }

  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.post(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return response;
    } catch (e) {
      if (e is DioException && e.response != null) {
        _logger.e('POST request failed: $e\nResponse body: ${e.response?.data}');
      } else {
        _logger.e('POST request failed: $e');
      }
      rethrow;
    }
  }

  Future<Response> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.put(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return response;
    } catch (e) {
      _logger.e('PUT request failed: $e');
      rethrow;
    }
  }

  Future<Response> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await _dio.delete(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return response;
    } catch (e) {
      _logger.e('DELETE request failed: $e');
      rethrow;
    }
  }
}
