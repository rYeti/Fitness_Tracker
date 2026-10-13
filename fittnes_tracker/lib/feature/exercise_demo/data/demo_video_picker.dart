import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:image_picker/image_picker.dart';

import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/data/demo_video_file.dart';

/// A video the trainer chose, not yet looked at.
///
/// On a phone or desktop it is a file on disk, read as a stream when it is
/// uploaded; in a browser there is no path, so it is held as bytes. Either way
/// it is at most the size cap, which the picker's caller checks before reading.
class PickedDemoVideo {
  final String name;
  final int length;

  /// `video/mp4` or `video/quicktime` for what we accept; whatever the
  /// platform said for anything else, which the caller then refuses.
  final String mime;
  final String? path;
  final Uint8List? bytes;

  const PickedDemoVideo({
    required this.name,
    required this.length,
    required this.mime,
    this.path,
    this.bytes,
  }) : assert(path != null || bytes != null);

  Stream<List<int>> openRead() =>
      bytes != null ? Stream.value(bytes!) : openDemoVideoRead(path!);
}

/// Where a trainer's video comes from. A seam: a test never opens a picker.
abstract class DemoVideoPicker {
  /// Whether recording straight from the camera is offered at all.
  bool get canRecord;

  /// Null when the trainer backed out.
  Future<PickedDemoVideo?> pick({bool record = false});
}

class PlatformDemoVideoPicker implements DemoVideoPicker {
  const PlatformDemoVideoPicker();

  static bool get _isPhone =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  bool get canRecord => _isPhone;

  @override
  Future<PickedDemoVideo?> pick({bool record = false}) async {
    if (_isPhone) {
      // The gallery, or the camera capped at the 30 seconds a demo may last.
      // The cap only applies to a recording; a gallery file is checked after.
      final file = await ImagePicker().pickVideo(
        source: record ? ImageSource.camera : ImageSource.gallery,
        maxDuration: const Duration(seconds: 30),
      );
      if (file == null) return null;
      return PickedDemoVideo(
        name: file.name,
        length: await file.length(),
        mime: demoVideoMime(file.name, reportedMime: file.mimeType),
        path: file.path,
      );
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      // A browser has no path to read from later, so the bytes come now.
      withData: kIsWeb,
    );
    final file = result?.files.single;
    if (file == null) return null;
    return PickedDemoVideo(
      name: file.name,
      length: file.size,
      mime: demoVideoMime(file.name),
      path: kIsWeb ? null : file.path,
      bytes: kIsWeb ? file.bytes : null,
    );
  }
}
