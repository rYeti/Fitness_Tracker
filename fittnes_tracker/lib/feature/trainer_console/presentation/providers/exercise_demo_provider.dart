import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';
import 'package:ForgeForm/feature/exercise_demo/data/demo_video_picker.dart';
import 'package:ForgeForm/feature/exercise_demo/data/demo_video_probe.dart';
import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_api.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/demo_video_check.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

enum DemoUploadPhase {
  idle,

  /// Looking at the file: its size and type, then opening it in a player.
  checking,
  uploading,

  /// Sent, and waiting for the server to look at what arrived.
  confirming,
  failed,
}

/// Where one exercise's upload has got to. Held per exercise, so two exercises
/// can be mid-upload and the trainer can leave the editor and come back.
@immutable
class DemoUploadState {
  final DemoUploadPhase phase;

  /// 0..1 while [phase] is [DemoUploadPhase.uploading]; null otherwise.
  final double? progress;
  final DemoFailure? failure;

  /// What was picked, kept so the editor can say what it was and so a retry
  /// does not ask the trainer to pick it again.
  final PickedDemoVideo? picked;
  final DemoVideoInfo? info;

  const DemoUploadState({
    this.phase = DemoUploadPhase.idle,
    this.progress,
    this.failure,
    this.picked,
    this.info,
  });

  static const idle = DemoUploadState();

  bool get isBusy =>
      phase == DemoUploadPhase.checking ||
      phase == DemoUploadPhase.uploading ||
      phase == DemoUploadPhase.confirming;
}

/// The trainer's demo videos: what they have, and the upload in flight.
///
/// Built once at the console shell, like the other providers: a trainer's
/// videos belong to *them*, not to the client being looked at, so switching
/// client does not touch any of this. See docs/exercise-demo-videos.md.
///
/// The server decides who may attach anything (a paid plan that is not
/// lapsed); this class only reports what it was told. Whether to *offer* the
/// button is the screen's call, from the plan it already has.
class ExerciseDemoProvider extends ChangeNotifier {
  ExerciseDemoProvider({
    ExerciseDemoApi? api,
    ChatAttachmentTransfer? transfer,
    DemoVideoPicker? picker,
    DemoVideoProbe? probe,
    Uuid? uuid,
  }) : _api = api ?? ExerciseDemoApi(),
       _transfer = transfer ?? ChatAttachmentTransfer(),
       _picker = picker ?? const PlatformDemoVideoPicker(),
       _probe = probe ?? const MediaKitDemoVideoProbe(),
       _uuid = uuid ?? const Uuid();

  final ExerciseDemoApi _api;
  final ChatAttachmentTransfer _transfer;
  final DemoVideoPicker _picker;
  final DemoVideoProbe _probe;
  final Uuid _uuid;

  /// A server that has not answered yet is a server that has not said yes.
  ExerciseMediaCapabilities _capabilities = ExerciseMediaCapabilities.disabled;
  final Map<String, ExerciseMedia> _media = {};
  final Map<String, DemoUploadState> _uploads = {};

  /// The id minted for an exercise's attempt, kept until it succeeds so a
  /// retry mints the *same* row and overwrites the same object rather than
  /// leaving a second upload for the sweep to collect.
  final Map<String, String> _pendingIds = {};
  final Map<String, CancelToken> _tokens = {};

  bool _loaded = false;
  bool _loadFailed = false;
  Future<void>? _loading;
  bool _disposed = false;

  ExerciseMediaCapabilities get capabilities => _capabilities;
  bool get isLoaded => _loaded;
  bool get isLoading => _loading != null;

  /// Whether the last load failed. What was loaded before stays shown.
  bool get loadFailed => _loadFailed;
  bool get canRecord => _picker.canRecord;

  /// The trainer's live demo for [exerciseId], or null.
  ExerciseMedia? mediaFor(String exerciseId) => _media[exerciseId];

  DemoUploadState uploadFor(String exerciseId) =>
      _uploads[exerciseId] ?? DemoUploadState.idle;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _setUpload(String exerciseId, DemoUploadState state) {
    _uploads[exerciseId] = state;
    _emit();
  }

  // ── Loading ──────────────────────────────────────────────────────────────

  /// Reads what the server will accept and what this trainer already has.
  ///
  /// A second call while one is running joins it. A failure keeps whatever was
  /// shown before and sets [loadFailed], so a background refresh never turns
  /// a populated screen into an error.
  Future<void> load() =>
      _loading ??= _doLoad().whenComplete(() {
        _loading = null;
        _emit();
      });

  Future<void> _doLoad() async {
    // The first notification waits a microtask. Callers start a load from
    // `initState`, and a listener told synchronously — mid-build — is marked
    // dirty while the framework is building, which is an assertion in debug
    // and a missed update in release. `isLoading` is already true by then.
    await Future<void>.value();
    _emit();
    try {
      final results = await Future.wait<Object>([
        _api.capabilities(),
        _api.mine(),
      ]);
      _capabilities = results[0] as ExerciseMediaCapabilities;
      final mine = results[1] as List<ExerciseMedia>;
      _media
        ..clear()
        ..addEntries(mine.map((m) => MapEntry(m.exerciseId, m)));
      _loaded = true;
      _loadFailed = false;
    } catch (_) {
      _loadFailed = true;
    }
  }

  // ── Attaching ────────────────────────────────────────────────────────────

  /// Asks for a file, then attaches it. Backing out of the picker changes nothing.
  Future<void> choose(String exerciseId, {bool record = false}) async {
    if (uploadFor(exerciseId).isBusy) return;
    final PickedDemoVideo? picked;
    try {
      picked = await _picker.pick(record: record);
    } catch (_) {
      _setUpload(
        exerciseId,
        const DemoUploadState(
          phase: DemoUploadPhase.failed,
          failure: DemoFailure.unplayable,
        ),
      );
      return;
    }
    if (picked == null) return;
    await _attach(exerciseId, picked);
  }

  /// Runs the same file again after a failure, under the same id.
  Future<void> retry(String exerciseId) async {
    final state = uploadFor(exerciseId);
    final picked = state.picked;
    if (state.phase != DemoUploadPhase.failed || picked == null) return;
    await _attach(exerciseId, picked, info: state.info);
  }

  /// Drops a failure the trainer has read, back to the plain editor.
  void dismissFailure(String exerciseId) {
    if (uploadFor(exerciseId).phase != DemoUploadPhase.failed) return;
    _pendingIds.remove(exerciseId);
    _setUpload(exerciseId, DemoUploadState.idle);
  }

  /// Stops an upload in flight. The row the server holds is unconfirmed and
  /// never served; its sweep removes it.
  void cancel(String exerciseId) {
    _tokens[exerciseId]?.cancel();
  }

  Future<void> _attach(
    String exerciseId,
    PickedDemoVideo picked, {
    DemoVideoInfo? info,
  }) async {
    if (uploadFor(exerciseId).isBusy) return;
    final caps = _capabilities;

    DemoUploadState failed(DemoFailure f, [DemoVideoInfo? known]) =>
        DemoUploadState(
          phase: DemoUploadPhase.failed,
          failure: f,
          picked: picked,
          info: known ?? info,
        );

    // Type and size are known without opening anything, so they are refused
    // first, before a player is started for a file that cannot be used.
    final early = checkDemoVideo(
      mime: picked.mime,
      byteLength: picked.length,
      caps: caps,
    );
    if (early != null) {
      _setUpload(exerciseId, failed(early));
      return;
    }

    _setUpload(
      exerciseId,
      DemoUploadState(phase: DemoUploadPhase.checking, picked: picked),
    );
    var known = info ?? await _probe.probe(picked);
    if (known == null) {
      _setUpload(exerciseId, failed(DemoFailure.unplayable));
      return;
    }
    final tooLong = checkDemoVideo(
      mime: picked.mime,
      byteLength: picked.length,
      caps: caps,
      info: known,
    );
    if (tooLong != null) {
      _setUpload(exerciseId, failed(tooLong, known));
      return;
    }

    final token = CancelToken();
    _tokens[exerciseId] = token;
    try {
      await _send(exerciseId, picked, known, token);
    } on ExerciseDemoException catch (e) {
      _setUpload(exerciseId, failed(e.failure, known));
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        // Not a failure: the trainer changed their mind. The id is kept, so
        // choosing the same file again reuses the row.
        _setUpload(exerciseId, DemoUploadState.idle);
      } else {
        _setUpload(exerciseId, failed(DemoFailure.uploadFailed, known));
      }
    } catch (_) {
      _setUpload(exerciseId, failed(DemoFailure.uploadFailed, known));
    } finally {
      _tokens.remove(exerciseId);
    }
  }

  Future<void> _send(
    String exerciseId,
    PickedDemoVideo picked,
    DemoVideoInfo info,
    CancelToken token,
  ) async {
    // The player could not say how big the picture is; the server needs a
    // shape for the placeholder, and 16:9 is what almost every phone records.
    final width = info.width ?? 1280;
    final height = info.height ?? 720;

    Future<ExerciseMediaMint> mint() => _api.mint(
      id: _pendingIds.putIfAbsent(exerciseId, _uuid.v4),
      exerciseId: exerciseId,
      byteLength: picked.length,
      contentType: picked.mime,
      durationMs: info.duration.inMilliseconds,
      width: width,
      height: height,
      cues: _media[exerciseId]?.cues,
    );

    ExerciseMediaMint minted;
    try {
      minted = await mint();
    } on ExerciseDemoException catch (e) {
      // The id is already somewhere it must not be reused (another trainer's,
      // or this trainer's live video). A fresh one is the honest way forward.
      if (e.code != 'id_in_use' && e.code != 'already_confirmed') rethrow;
      _pendingIds.remove(exerciseId);
      minted = await mint();
    }

    Future<void> put(ExerciseMediaMint target) {
      _setUpload(
        exerciseId,
        DemoUploadState(
          phase: DemoUploadPhase.uploading,
          progress: 0,
          picked: picked,
          info: info,
        ),
      );
      return _transfer.uploadStream(
        target.uploadUrl,
        picked.openRead(),
        length: picked.length,
        contentType: target.contentType,
        cancelToken: token,
        onProgress: (sent, total) {
          if (total <= 0) return;
          final fraction = (sent / total).clamp(0.0, 1.0);
          final shown = uploadFor(exerciseId).progress;
          // 2% steps: a 40 MB upload reports thousands of callbacks.
          if (shown != null && fraction < 1 && fraction - shown < 0.02) return;
          _setUpload(
            exerciseId,
            DemoUploadState(
              phase: DemoUploadPhase.uploading,
              progress: fraction,
              picked: picked,
              info: info,
            ),
          );
        },
      );
    }

    await put(minted);
    _setUpload(
      exerciseId,
      DemoUploadState(
        phase: DemoUploadPhase.confirming,
        picked: picked,
        info: info,
      ),
    );

    ExerciseMedia confirmed;
    try {
      confirmed = await _api.confirm(_pendingIds[exerciseId]!);
    } on ExerciseDemoException catch (e) {
      // The server found nothing, or less than was declared: the PUT did not
      // land. Once more, to the same address, before calling it a failure.
      if (e.code != 'upload_missing') rethrow;
      await put(minted);
      confirmed = await _api.confirm(_pendingIds[exerciseId]!);
    }

    _media[exerciseId] = confirmed;
    _pendingIds.remove(exerciseId);
    _setUpload(exerciseId, DemoUploadState.idle);
  }

  // ── The rest of the editor ───────────────────────────────────────────────

  /// Saves the cues, returning what went wrong or null.
  Future<DemoFailure?> setCues(String exerciseId, String? cues) async {
    final media = _media[exerciseId];
    if (media == null) return DemoFailure.notFound;
    final text = (cues == null || cues.trim().isEmpty) ? null : cues.trim();
    if (text == media.cues) return null;
    try {
      _media[exerciseId] = await _api.setCues(media.id, text);
      _emit();
      return null;
    } on ExerciseDemoException catch (e) {
      return e.failure == DemoFailure.uploadFailed
          ? DemoFailure.saveCuesFailed
          : e.failure;
    } catch (_) {
      return DemoFailure.saveCuesFailed;
    }
  }

  /// Takes the demo away, returning what went wrong or null.
  Future<DemoFailure?> remove(String exerciseId) async {
    final media = _media[exerciseId];
    if (media == null) return null;
    try {
      await _api.delete(media.id);
      _media.remove(exerciseId);
      _emit();
      return null;
    } on ExerciseDemoException catch (e) {
      return e.failure == DemoFailure.uploadFailed
          ? DemoFailure.removeFailed
          : e.failure;
    } catch (_) {
      return DemoFailure.removeFailed;
    }
  }

  /// A fresh address to play the trainer's own demo from.
  Future<ExerciseMediaUrl> previewUrl(String exerciseId) {
    final media = _media[exerciseId];
    if (media == null) throw const ExerciseDemoException(DemoFailure.notFound);
    return _api.url(media.id);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final token in _tokens.values) {
      token.cancel();
    }
    super.dispose();
  }
}
