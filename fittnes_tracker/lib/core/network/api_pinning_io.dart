import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_pins.dart';

/// A TLS context that trusts only [pins] — no system roots, no CA a user or
/// an employer installed. See [ApiPin.pem] for why the pin is a trust anchor.
SecurityContext pinnedSecurityContext(Iterable<ApiPin> pins) {
  final context = SecurityContext(withTrustedRoots: false);
  for (final pin in pins) {
    context.setTrustedCertificatesBytes(utf8.encode(pin.pem));
  }
  return context;
}

final _isMobile = Platform.isAndroid || Platform.isIOS;
SecurityContext? _apiContext;

/// The `HttpClient` for connections to [api]: pinned when [pinsApplyTo] says
/// so, otherwise the platform's ordinary one.
HttpClient newApiHttpClient(Uri api) =>
    pinsApplyTo(api, mobile: _isMobile)
        ? HttpClient(context: _apiContext ??= pinnedSecurityContext(apiPins))
        : HttpClient();

/// Runs [body] — a SignalR `start()` — so that every `package:http` client it
/// creates for [api] is pinned. signalr_hub makes its own (`Client()`) for the
/// negotiate request, long polling and server-sent events, and offers no way
/// to hand it one; `runWithClient` is `package:http`'s own hook for that.
Future<T> withApiHttp<T>(Uri api, Future<T> Function() body) =>
    pinsApplyTo(api, mobile: _isMobile)
        ? http.runWithClient(body, () => IOClient(newApiHttpClient(api)))
        : body();

/// The WebSocket for SignalR, opened through [newApiHttpClient]: dart:io's
/// `WebSocket.connect` otherwise uses a client of its own. Null where nothing
/// is pinned, which leaves signalr_hub's default in place.
Future<WebSocketChannel> Function(Uri, Map<String, String>?)?
apiWebSocketFactory(Uri api) {
  if (!pinsApplyTo(api, mobile: _isMobile)) return null;
  return (uri, headers) async => IOWebSocketChannel(
    await WebSocket.connect(
      uri.toString(),
      headers: headers,
      customClient: newApiHttpClient(api),
    ),
  );
}
