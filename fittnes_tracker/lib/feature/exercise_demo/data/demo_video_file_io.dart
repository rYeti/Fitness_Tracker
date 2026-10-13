import 'dart:io';

/// Reads [path] as a stream, so a 40 MB video is never held in memory whole.
Stream<List<int>> openDemoVideoRead(String path) => File(path).openRead();
