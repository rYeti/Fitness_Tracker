import 'package:dio/dio.dart';

import 'shared_http_adapter_web.dart'
    if (dart.library.io) 'shared_http_adapter_io.dart'
    as platform;

/// The one connection pool every Dio talking to the API uses, or null on the
/// web, where the browser already pools connections for the whole page.
///
/// A Dio's connections belong to its adapter. Each `ApiClient` built a Dio
/// with an adapter of its own, so the backend client, the push, the pull and
/// AccessProvider's status check each opened their own connections, closed
/// them after 3 s idle, and paid a fresh TLS handshake — about 7 KB of
/// certificate chain — for nearly every request. One start opened 24 of them
/// for answers of about 1 KB each (docs/mobile-data-usage.md §10).
///
/// Sharing the adapter shares only the connections. Interceptors and options
/// belong to the Dio, so each `ApiClient` keeps its own token handling and its
/// own record of a session that has ended.
///
/// Never close it: it is the pool of every client in the process.
HttpClientAdapter? get sharedHttpAdapter => platform.sharedHttpAdapter;
