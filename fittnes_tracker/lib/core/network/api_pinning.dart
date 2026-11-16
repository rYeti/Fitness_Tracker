/// Certificate pinning for the API's connections (docs/device-encryption-and-
/// pinning.md §2). The Dio side is `sharedHttpAdapter`; this is SignalR's.
library;

export 'api_pinning_web.dart' if (dart.library.io) 'api_pinning_io.dart';
