import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

import 'package:ForgeForm/core/network/server_config.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_file.dart';

/// The two pictures of a built-in exercise (start and end position), and a
/// copy of each on the device once it has been seen.
///
/// An exercise's `imageUrl` holds a key, `catalogue/<id>`, never an address.
/// Only a key of that shape is ever turned into a request. The API stores any
/// string there, and a custom exercise (or a trainer's copy of one) could
/// otherwise make the device fetch from any host. docs/built-in-exercise-images.md §3.
///
/// shortcut: kept files are never evicted, at most the whole catalogue
/// (~65 MB) for someone who opens every exercise; add eviction if that matters.
class CatalogueImages {
  /// [baseDir] and [dio] are for tests.
  CatalogueImages({
    String baseUrl = catalogueMediaUrl,
    Future<String?> Function()? baseDir,
    Dio? dio,
  }) : _baseUrl = baseUrl,
       _baseDir = baseDir ?? _supportDir,
       // Bare, like the attachment transfer: the bucket is not the API, so no
       // bearer token and no refresh-on-401.
       _dio = dio ?? Dio();

  final String _baseUrl;
  final Future<String?> Function() _baseDir;
  final Dio _dio;

  static final _key = RegExp(r'^catalogue/[A-Za-z0-9_-]+$');

  static Future<String?> _supportDir() async {
    if (kIsWeb) return null; // the browser's HTTP cache keeps them there
    final support = await getApplicationSupportDirectory();
    return '${support.path}/exercise_images';
  }

  /// The two frames' addresses, or null when [key] is not a picture key or
  /// this build has no picture host.
  List<Uri>? urlsFor(String? key) {
    if (_baseUrl.isEmpty || key == null || !_key.hasMatch(key)) return null;
    final root = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
    return [
      for (final frame in [0, 1]) Uri.parse('$root$key/$frame.jpg'),
    ];
  }

  /// The bytes at [url]: the device's copy when it has a whole one, otherwise
  /// downloaded and kept. Throws when it can be neither read nor fetched.
  Future<Uint8List> load(Uri url) async {
    final base = await _baseDir();
    // `.../catalogue/Barbell_Squat/0.jpg` → `Barbell_Squat_0.jpg`.
    final segments = url.pathSegments;
    final file =
        base == null
            ? null
            : '$base/${segments[segments.length - 2]}_${segments.last}';

    final kept = file == null ? null : await readAttachmentBytes(file);
    if (kept != null && _isWholeJpeg(kept)) return kept;

    final response = await _dio.getUri<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = Uint8List.fromList(response.data!);
    if (file != null && _isWholeJpeg(bytes)) {
      await writeAttachmentBytes(file, bytes);
    }
    return bytes;
  }

  /// A write the app was killed in the middle of leaves a file without the
  /// JPEG end marker; it is fetched again rather than shown half-drawn.
  static bool _isWholeJpeg(Uint8List b) =>
      b.length > 4 && b[b.length - 2] == 0xFF && b[b.length - 1] == 0xD9;
}
