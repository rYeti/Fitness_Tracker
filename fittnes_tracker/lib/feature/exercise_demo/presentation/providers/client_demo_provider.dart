import 'package:flutter/foundation.dart';

import 'package:ForgeForm/feature/exercise_demo/data/exercise_demo_api.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/client_exercise_media.dart';
import 'package:ForgeForm/feature/exercise_demo/domain/models/exercise_media.dart';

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
class ClientDemoProvider extends ChangeNotifier {
  ClientDemoProvider({
    ExerciseDemoApi? api,
    DateTime Function()? now,
    this.minInterval = const Duration(minutes: 10),
  }) : _api = api ?? ExerciseDemoApi(),
       _now = now ?? DateTime.now;

  final ExerciseDemoApi _api;
  final DateTime Function() _now;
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
    } catch (_) {
      // See the class comment. `_readAt` stays as it was, so the next screen
      // that opens asks again rather than waiting out the interval.
    }
  }

  /// Fresh address for [mediaId]. Throws [ExerciseDemoException].
  Future<ExerciseMediaUrl> urlFor(String mediaId) => _api.url(mediaId);

  /// Forgets everything: another account is about to sign in.
  void clear() {
    _generation++;
    _inFlight = null;
    _readAt = null;
    if (_byExercise.isEmpty) return;
    _byExercise = const {};
    notifyListeners();
  }
}
