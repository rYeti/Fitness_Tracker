import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'api_pinning_io.dart';
import 'server_config.dart';

/// See `shared_http_adapter.dart`.
///
/// HTTP/1.1 carries one request at a time per connection, so a burst of
/// parallel requests still needs several. Four keeps a start's burst — the
/// console asks for about a dozen things at once — on four handshakes instead
/// of one each, and queues the rest briefly. An idle connection is kept for
/// 30 s, long enough to carry a start's later requests and a quick resume.
///
/// It is the API's pool and nobody else's, which is what lets it be pinned:
/// on a phone talking to production its connections trust only the CA keys
/// in `api_pins.dart` (docs/device-encryption-and-pinning.md §2).
final HttpClientAdapter sharedHttpAdapter = IOHttpClientAdapter(
  createHttpClient: () => newApiHttpClient(Uri.parse(serverUrlDefault))
    ..idleTimeout = const Duration(seconds: 30)
    ..maxConnectionsPerHost = 4,
);
