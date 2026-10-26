import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';
import 'package:ForgeForm/feature/exercise_demo/data/demo_video_picker.dart';
import 'package:ForgeForm/feature/exercise_demo/data/demo_video_probe.dart';
import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_api.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

const enabledCaps = ExerciseMediaCapabilities(
  enabled: true,
  maxBytes: 40 * 1024 * 1024,
  maxDurationSeconds: 30,
  contentTypes: ['video/mp4', 'video/quicktime'],
);

ExerciseMedia media({
  String id = 'media-1',
  String exerciseId = 'ex-squat',
  String? cues,
  int durationMs = 12000,
  int byteLength = 5 * 1024 * 1024,
}) => ExerciseMedia(
  id: id,
  exerciseId: exerciseId,
  contentType: 'video/mp4',
  byteLength: byteLength,
  durationMs: durationMs,
  width: 1920,
  height: 1080,
  cues: cues,
  updatedAt: DateTime.utc(2026, 10, 7),
);

ClientExerciseMedia clientMedia({
  String exerciseId = 'ex-squat',
  String mediaId = 'media-1',
  String? cues,
  int durationMs = 18000,
  int width = 1920,
  int height = 1080,
}) => ClientExerciseMedia(
  exerciseId: exerciseId,
  mediaId: mediaId,
  contentType: 'video/mp4',
  byteLength: 5 * 1024 * 1024,
  durationMs: durationMs,
  width: width,
  height: height,
  cues: cues,
  updatedAt: DateTime.utc(2026, 10, 7),
);

PickedDemoVideo picked({
  String name = 'squat.mp4',
  int length = 5 * 1024 * 1024,
  String mime = 'video/mp4',
}) => PickedDemoVideo(
  name: name,
  length: length,
  mime: mime,
  bytes: Uint8List(8),
);

/// A server in memory. Every call is recorded, and failures are queued per call.
class FakeExerciseDemoApi extends ExerciseDemoApi {
  FakeExerciseDemoApi() : super(client: ApiClient(baseUrl: 'http://localhost'));

  ExerciseMediaCapabilities caps = enabledCaps;
  final List<ExerciseMedia> stored = [];
  final List<String> calls = [];
  final List<Map<String, Object?>> mints = [];
  Object? loadError;

  /// Popped one per call; null means succeed.
  final List<Object?> mintErrors = [];
  final List<Object?> confirmErrors = [];
  Object? setCuesError;
  Object? deleteError;
  Object? urlError;
  Completer<void>? loadGate;

  /// What `for-me` answers, and whether it fails; every call is counted.
  List<ClientExerciseMedia> forMeList = [];
  Object? forMeError;
  int forMeCalls = 0;
  Completer<void>? forMeGate;

  /// Held until completed, so a test can look at the sheet while it waits.
  Completer<void>? urlGate;

  @override
  Future<ExerciseMediaCapabilities> capabilities() async {
    calls.add('capabilities');
    await loadGate?.future;
    if (loadError != null) throw loadError!;
    return caps;
  }

  @override
  Future<List<ExerciseMedia>> mine() async {
    calls.add('mine');
    await loadGate?.future;
    if (loadError != null) throw loadError!;
    return List.of(stored);
  }

  @override
  Future<List<ClientExerciseMedia>> forMe() async {
    forMeCalls++;
    calls.add('for-me');
    await forMeGate?.future;
    if (forMeError != null) throw forMeError!;
    return List.of(forMeList);
  }

  @override
  Future<ExerciseMediaMint> mint({
    required String id,
    required String exerciseId,
    required int byteLength,
    required String contentType,
    required int durationMs,
    required int width,
    required int height,
    String? cues,
  }) async {
    calls.add('mint:$id');
    mints.add({
      'id': id,
      'exerciseId': exerciseId,
      'byteLength': byteLength,
      'contentType': contentType,
      'durationMs': durationMs,
      'width': width,
      'height': height,
      'cues': cues,
    });
    if (mintErrors.isNotEmpty) {
      final error = mintErrors.removeAt(0);
      if (error != null) throw error;
    }
    return ExerciseMediaMint(
      uploadUrl: Uri.parse('https://bucket.test/exercise-media/$id'),
      contentType: contentType,
    );
  }

  @override
  Future<ExerciseMedia> confirm(String id) async {
    calls.add('confirm:$id');
    if (confirmErrors.isNotEmpty) {
      final error = confirmErrors.removeAt(0);
      if (error != null) throw error;
    }
    final mint = mints.lastWhere((m) => m['id'] == id);
    final confirmed = media(
      id: id,
      exerciseId: mint['exerciseId']! as String,
      cues: mint['cues'] as String?,
      durationMs: mint['durationMs']! as int,
      byteLength: mint['byteLength']! as int,
    );
    stored
      ..removeWhere((m) => m.exerciseId == confirmed.exerciseId)
      ..add(confirmed);
    return confirmed;
  }

  @override
  Future<ExerciseMedia> setCues(String id, String? cues) async {
    calls.add('cues:$id:$cues');
    if (setCuesError != null) throw setCuesError!;
    final index = stored.indexWhere((m) => m.id == id);
    stored[index] = stored[index].withCues(cues);
    return stored[index];
  }

  @override
  Future<void> delete(String id) async {
    calls.add('delete:$id');
    if (deleteError != null) throw deleteError!;
    stored.removeWhere((m) => m.id == id);
  }

  @override
  Future<ExerciseMediaUrl> url(String id) async {
    calls.add('url:$id');
    await urlGate?.future;
    if (urlError != null) throw urlError!;
    return ExerciseMediaUrl(
      url: Uri.parse('https://bucket.test/play/$id'),
      expiresAt: DateTime.utc(2026, 10, 7, 12, 15),
    );
  }
}

/// A bucket that records the PUT and can be told to fail or to stall.
class FakeTransfer extends ChatAttachmentTransfer {
  final List<Map<String, Object?>> puts = [];
  final List<Object?> errors = [];
  Completer<void>? gate;
  List<(int, int)> progress = const [];

  /// Addresses downloaded, in order; [downloadError] fails the next one.
  final List<Uri> downloads = [];
  Object? downloadError;
  Future<void> Function(Uri url)? onDownload;

  @override
  Future<Uint8List> download(
    Uri url, {
    required int maxBytes,
    void Function(int received, int total)? onProgress,
  }) async {
    downloads.add(url);
    await onDownload?.call(url);
    if (downloadError != null) throw downloadError!;
    return Uint8List.fromList([1, 2, 3, 4]);
  }

  @override
  Future<void> uploadStream(
    Uri url,
    Stream<List<int>> body, {
    required int length,
    String contentType = 'application/octet-stream',
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    puts.add({
      'url': url.toString(),
      'length': length,
      'contentType': contentType,
    });
    for (final (sent, total) in progress) {
      onProgress?.call(sent, total);
    }
    if (gate != null) {
      await Future.any([
        gate!.future,
        if (cancelToken != null)
          cancelToken.whenCancel.then<void>((_) {
            throw DioException.requestCancelled(
              requestOptions: RequestOptions(path: url.toString()),
              reason: 'cancelled',
            );
          }),
      ]);
    }
    if (errors.isNotEmpty) {
      final error = errors.removeAt(0);
      if (error != null) throw error;
    }
  }
}

class FakePicker implements DemoVideoPicker {
  FakePicker([this.next]);
  PickedDemoVideo? next;
  @override
  bool canRecord = false;
  final List<bool> requests = [];

  @override
  Future<PickedDemoVideo?> pick({bool record = false}) async {
    requests.add(record);
    return next;
  }
}

class FakeProbe implements DemoVideoProbe {
  FakeProbe([
    this.result = const DemoVideoInfo(
      duration: Duration(seconds: 12),
      width: 1920,
      height: 1080,
    ),
  ]);
  DemoVideoInfo? result;
  int probes = 0;

  @override
  Future<DemoVideoInfo?> probe(PickedDemoVideo video) async {
    probes++;
    return result;
  }
}

/// A refusal as the server words it.
ExerciseDemoException refusal(
  DemoFailure failure, {
  int? status,
  String? code,
}) => ExerciseDemoException(failure, statusCode: status, code: code);
