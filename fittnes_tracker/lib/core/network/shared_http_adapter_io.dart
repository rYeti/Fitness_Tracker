import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// See `shared_http_adapter.dart`.
///
/// HTTP/1.1 carries one request at a time per connection, so a burst of
/// parallel requests still needs several. Four keeps a start's burst — the
/// console asks for about a dozen things at once — on four handshakes instead
/// of one each, and queues the rest briefly. An idle connection is kept for
/// 30 s, long enough to carry a start's later requests and a quick resume.
final HttpClientAdapter sharedHttpAdapter = IOHttpClientAdapter(
  createHttpClient: () => HttpClient()
    ..idleTimeout = const Duration(seconds: 30)
    ..maxConnectionsPerHost = 4,
);
