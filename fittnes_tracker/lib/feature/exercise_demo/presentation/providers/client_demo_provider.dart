import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'package:ForgeForm/feature/chat/data/chat_attachment_transfer.dart';
import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_api.dart';
import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_store.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

/// Wi-Fi or ethernet, never mobile data: what a demo may be downloaded over
/// without being asked. The web caches nothing, so it is never asked.
Future<bool> onUnmeteredNetwork() async {
  if (kIsWeb) return false;
  final now = await Connectivity().checkConnectivity();
  return now.contains(ConnectivityResult.wifi) ||
      now.contains(ConnectivityResult.ethernet);
}

/// The trainee's side: which of their exercises have a demo video from their
/// trainer, and a short-lived address to play one from.
///
/// Not a synced table (`docs/exercise-demo-videos.md` §10): the trainee only
/// reads it, the server owns it, and it is one small list. It is read when a
/// screen that can show a demo opens, at most every [minInterval].
///
/// **A failed read changes nothing.** The trainee did nothing wrong when the
/// server was unreachable, so the list they already have stays and no error is
/// shown: a demo button that vanishes mid-workout because the gym's Wi-Fi
/// dropped is worse than a stale one, and the stale one fails on its own, in
/// the sheet, with a retry.
///
/// With a store (native only) the list and the videos survive a restart, so a
/// phone that starts offline still has its buttons and plays what it has
/// downloaded. A video is fetched ahead only on an unmetered network
/// ([prefetch]); on mobile data one is fetched only by being watched.
class ClientDemoProvider extends ChangeNotifier {
  ClientDemoProvider({
    ExerciseDemoApi? api,
    DateTime Function()? now,
    this.minInterval = const Duration(minutes: 10),
    ExerciseDemoStore? store,
    ChatAttachmentTransfer? transfer,
    Future<bool> Function()? isUnmetered,
  }) : _api = api ?? ExerciseDemoApi(),
       _now = now ?? DateTime.now,
       _store = store,
       _transfer = transfer,
       _unmetered = isUnmetered ?? onUnmeteredNetwork;

  final ExerciseDemoApi _api;
  final DateTime Function() _now;
  final ExerciseDemoStore? _store;
  final Future<bool> Function() _unmetered;

  /// Built on first use: a Dio is a connection pool, and most sessions never
  /// download a demo.
  ChatAttachmentTransfer? _transfer;
  bool _prefetching = false;
  final Duration minInterval;

  Map<String, ClientExerciseMedia> _byExercise = const {};
  DateTime? _readAt;
  Future<void>? _inFlight;

  /// Bumped by [clear], so a read that was under way when the account changed
  /// is dropped instead of filling the next account's list.
  int _generation = 0;

  /// The demo for the exercise the server calls [serverId], if any.
  ClientExerciseMedia? mediaFor(String? serverId) =>
      serverId == null ? null : _byExercise[serverId];

  bool get hasAny => _byExercise.isNotEmpty;

  /// Fills the list from the device when nothing has been read yet, so a phone
  /// that starts offline still shows its buttons.
  Future<void> restore() async {
    final generation = _generation;
    final saved = await _store?.savedList() ?? const [];
    if (saved.isEmpty || _byExercise.isNotEmpty || generation != _generation) {
      return;
    }
    _byExercise = {for (final m in saved) m.exerciseId: m};
    notifyListeners();
  }

  /// Where [mediaId] is stored on this device, or null (always, on the web).
  Future<String?> cachedPath(String mediaId) async =>
      await _store?.pathFor(mediaId);

  /// Downloads the demos of [serverIds] that are not stored yet, one at a time,
  /// and only while the network is unmetered (asked again before each, since a
  /// phone leaves Wi-Fi mid-queue). Silent: a demo that did not arrive is
  /// streamed when watched.
  Future<void> prefetch(Iterable<String?> serverIds) async {
    final store = _store;
    if (store == null || _prefetching) return;
    _prefetching = true;
    final generation = _generation;
    try {
      for (final id in serverIds) {
        final media = mediaFor(id);
        if (media == null || await store.pathFor(media.mediaId) != null) {
          continue;
        }
        if (!await _unmetered()) return;
        final url = await _api.url(media.mediaId);
        // The length the server confirmed when the trainer's upload landed.
        final bytes = await (_transfer ??= ChatAttachmentTransfer()).download(
          url.url,
          maxBytes: media.byteLength,
        );
        // Not the next account's disk: the sign-out that moved on has wiped it.
        if (generation != _generation) return;
        await store.put(media.mediaId, bytes);
      }
    } catch (_) {
      // Offline, an address that expired, a video that is gone.
    } finally {
      _prefetching = false;
    }
  }

  /// Reads the list, unless one was read within [minInterval] (or [force]).
  /// A call made while a read is in flight joins it.
  Future<void> refresh({bool force = false}) {
    final running = _inFlight;
    if (running != null) return running;
    final readAt = _readAt;
    if (!force && readAt != null && _now().difference(readAt) < minInterval) {
      return Future.value();
    }
    final generation = _generation;
    final read = _read(generation);
    _inFlight = read;
    return read.whenComplete(() {
      if (identical(_inFlight, read)) _inFlight = null;
    });
  }

  Future<void> _read(int generation) async {
    try {
      final list = await _api.forMe();
      if (generation != _generation) return;
      _byExercise = {for (final m in list) m.exerciseId: m};
      _readAt = _now();
      notifyListeners();
      // Also drops the files of anything the list no longer names.
      if (generation == _generation) await _store?.saveList(list);
    } catch (_) {
      // See the class comment. `_readAt` stays as it was, so the next screen
      // that opens asks again rather than waiting out the interval.
    }
  }

  /// Fresh address for [mediaId]. Throws [ExerciseDemoException].
  Future<ExerciseMediaUrl> urlFor(String mediaId) => _api.url(mediaId);

  /// Forgets the list: another account is about to sign in. The stored videos
  /// stay (they are costly to fetch, and the next read drops any that are not
  /// that account's) unless [wipeFiles], which is a sign-out.
  Future<void> clear({bool wipeFiles = false}) async {
    _generation++;
    _inFlight = null;
    _readAt = null;
    if (_byExercise.isNotEmpty) {
      _byExercise = const {};
      notifyListeners();
    }
    try {
      await _store?.clear(wipeFiles: wipeFiles);
    } catch (_) {
      // Nothing to clear is not a failed sign-out.
    }
  }
}
