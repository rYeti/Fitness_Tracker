import 'package:web_socket_channel/web_socket_channel.dart';

/// The browser does TLS and pins nothing for a page (docs/device-encryption-
/// and-pinning.md §2), so neither does the web build.
Future<T> withApiHttp<T>(Uri api, Future<T> Function() body) => body();

Future<WebSocketChannel> Function(Uri, Map<String, String>?)?
apiWebSocketFactory(Uri api) => null;
