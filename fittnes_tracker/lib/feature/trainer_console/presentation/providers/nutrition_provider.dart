import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';
import 'package:ForgeForm/core/nutrition/nutrition_targets.dart';
import 'package:ForgeForm/feature/food_tracking/data/models/meal_template.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/pane_reads.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/request_failure.dart';

/// How [NutritionProvider.sendMealTemplate] ended.
sealed class TemplateSend {
  const TemplateSend();
}

/// The server took it.
class TemplateSent extends TemplateSend {
  const TemplateSent();
}

/// A send of the same template is already in flight; nothing was sent now.
class TemplateSendAlreadySending extends TemplateSend {
  const TemplateSendAlreadySending();
}

class TemplateSendFailed extends TemplateSend {
  final ConsoleError error;
  const TemplateSendFailed(this.error);
}

class NutritionProvider extends ChangeNotifier {
  final TrainerConsoleRepository _repository;
  final Logger _logger = Logger();

  NutritionProvider({TrainerConsoleRepository? repository})
    : _repository = repository ?? TrainerConsoleRepository();

  ClientNutritionSummary? _summary;
  DateTime _selectedDate = DateTime.now();
  ConsoleError? _error;
  String? _loadedClientId;

  /// Every read of the summary, and every pin write. A refresh a pin write
  /// overlapped is read again once no write is in flight.
  late final _reads = PaneReads(
    onRefreshOwed: () {
      final clientId = _loadedClientId;
      if (clientId != null) unawaited(load(clientId, keepShown: true));
    },
  );

  ClientNutritionSummary? get summary => _summary;
  DateTime get selectedDate => _selectedDate;
  bool get isLoading => _reads.isLoading;
  ConsoleError? get error => _error;
  String? get loadedClientId => _loadedClientId;

  /// Whether the last refresh failed, so the day shown is older than it
  /// could be.
  bool get refreshFailed => _reads.refreshFailed && _error == null;

  /// Nothing after today can have been eaten yet, so the day-switcher stops
  /// there rather than paging into empty future days.
  bool get canGoForward {
    final today = DateTime.now();
    final selected = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    );
    return selected.isBefore(DateTime(today.year, today.month, today.day));
  }

  /// The pin set the trainer last asked for, per client: what their latest
  /// toggle put on screen. Pins are the trainer's per client, not per day,
  /// and each write sends the whole set.
  ///
  /// Kept in a field of its own rather than read off the summary on screen.
  /// A day switch clears the summary before it reads, so the one read that
  /// most needed the guard — pin, then page to another day at once — found
  /// nothing to keep, took the old pins from a GET served before the PUT
  /// committed, and showed the pin as lost although it had saved.
  final Map<String, List<String>> _pinsWanted = {};

  /// The clients whose wanted set has yet to be sent, in the order they
  /// were toggled. A toggle made while a write is in flight waits here.
  final Set<String> _pinsUnsent = {};

  /// The client whose pin write is in flight, if one is. One at a time, for
  /// every client: [_sendWantedPins] sends the next only once this one has
  /// settled.
  ///
  /// Toggles used to send a write each, all at once. Each write sends the
  /// whole set, so which one the server kept depended on the order they
  /// were applied in, and two that both succeeded could answer in the other
  /// order: the set confirmed last was then the older one, and a later
  /// failure put the wrong pins back. One write at a time makes the answers
  /// arrive in the order the writes were sent.
  String? _pinWriteFor;

  /// The last pin set the server confirmed, per client: the last write that
  /// succeeded, or what a read that no write overlapped returned. What the
  /// pins go back to when the last write fails.
  ///
  /// Not the set on screen when that write was sent, which may be an
  /// optimistic one the server never held.
  final Map<String, List<String>> _pinsConfirmed = {};

  /// Loads [clientId]'s summary for the selected day.
  ///
  /// [keepShown] is a refresh of the client and day already on screen — the
  /// console heard that their data changed. The summary stays up while it
  /// reads, and a failed read keeps it rather than replacing it with an error,
  /// and sets [refreshFailed] (`docs/sync-architecture.md`, part four). For
  /// another client, or before the first load has settled, it is an ordinary
  /// load ([PaneReads]).
  Future<void> load(String clientId, {bool keepShown = false}) async {
    final read = _reads.start(
      keepShown: keepShown,
      shown: _loadedClientId == clientId,
    );
    final requestedDate = _selectedDate;
    if (read.isLoad) {
      _error = null;
      // Drop the old client's numbers immediately — showing one client's
      // intake under another's name is worse than a skeleton.
      _summary = null;
      if (_loadedClientId != clientId) {
        // A new visit: a targets or template write still in flight was made
        // in the last one, and its answer must not land in this one.
        _clientGeneration++;
        _savingTargets = false;
        _targetsError = null;
        _sendingTemplateIds.clear();
      }
      _loadedClientId = clientId;
      notifyListeners();
    }

    try {
      final summary = await _repository.getClientNutritionSummary(
        clientId,
        requestedDate,
      );
      // Ignore a slow response the trainer has already navigated away from,
      // or one a later read has overtaken.
      if (!read.settle()) return;
      _summary = _withPinsKept(clientId, summary, read);
      _error = null;
    } catch (e, stackTrace) {
      // The trainer only ever sees "could not load"; without this the cause
      // never surfaced anywhere, which is how a server-side 500 went unnoticed.
      _logger.e(
        'Nutrition summary failed for client $clientId on $requestedDate',
        error: e,
        stackTrace: stackTrace,
      );
      if (!read.settle(failed: true)) return;
      if (read.isLoad) _error = ConsoleError.loadNutrition;
    }
    notifyListeners();
  }

  void previousDay(String clientId) {
    _selectedDate = _selectedDate.subtract(const Duration(days: 1));
    load(clientId);
  }

  void nextDay(String clientId) {
    if (!canGoForward) return;
    _selectedDate = _selectedDate.add(const Duration(days: 1));
    load(clientId);
  }

  /// Transient — cleared as soon as another pin toggle is attempted, and
  /// distinct from [error]: a failed pin write shouldn't replace the whole
  /// screen with an error view when the trainer can just try again.
  ConsoleError? _pinError;
  ConsoleError? get pinError => _pinError;

  /// [summary] as read for [clientId], with the pins a pin write it
  /// overlapped has settled — or is settling — in place of its own.
  ///
  /// A read a pin write overlapped can't tell whether its pins are from
  /// before the write or after. A refresh like that is dropped and read again
  /// ([PaneReads.write]); this is for a load, such as a day switch, which is
  /// applied. While the client's pins are still being sent it shows what the
  /// trainer last asked for, and once they aren't, what the server confirmed.
  ClientNutritionSummary _withPinsKept(
    String clientId,
    ClientNutritionSummary summary,
    PaneRead read,
  ) {
    if (read.overlappedWrite && _pinsWanted.containsKey(clientId)) {
      final sending =
          _pinWriteFor == clientId || _pinsUnsent.contains(clientId);
      final pins = sending ? _pinsWanted[clientId] : _pinsConfirmed[clientId];
      if (pins != null) return _withPins(summary, pins);
    }
    _pinsConfirmed[clientId] = summary.pinnedNutrients;
    return summary;
  }

  /// Adds or removes [key] from the pinned set, optimistically — the bar
  /// list updates immediately rather than waiting on a round trip — and
  /// sends the set, or leaves it to go next if a pin write is in flight.
  /// If the last write for the client fails with nothing more asked for,
  /// puts back the last set the server confirmed and surfaces [pinError];
  /// never leaves the UI claiming a selection the server never saved.
  Future<void> togglePin(String clientId, String key) async {
    final current = _summary;
    if (current == null) return;

    final shown = current.pinnedNutrients;
    final after =
        shown.contains(key)
            ? shown.where((k) => k != key).toList()
            : [...shown, key];

    _pinError = null;
    _summary = _withPins(current, after);
    _pinsWanted[clientId] = after;
    _pinsUnsent.add(clientId);
    notifyListeners();

    if (_pinWriteFor != null) return;
    await _sendWantedPins();
  }

  /// Sends each client's wanted set, one write at a time, until none is
  /// left unsent.
  ///
  /// When a write settles and the trainer has asked that client for another
  /// set meanwhile, that set goes next, and this write's outcome is
  /// superseded: a failure says nothing, since the next write sends the
  /// pins again. Only when the write that settled is the last one for the
  /// client does its outcome stand, and a failure then puts back what the
  /// server confirmed.
  Future<void> _sendWantedPins() async {
    while (_pinsUnsent.isNotEmpty) {
      final clientId = _pinsUnsent.first;
      _pinsUnsent.remove(clientId);
      final keys = _pinsWanted[clientId]!;
      _pinWriteFor = clientId;
      final saved = await _reads.write(() async {
        try {
          await _repository.setClientNutrientPins(clientId, keys);
          return true;
        } catch (e, stackTrace) {
          _logger.e(
            'Failed to save nutrient pins for client $clientId',
            error: e,
            stackTrace: stackTrace,
          );
          return false;
        }
      });
      _pinWriteFor = null;
      if (saved) _pinsConfirmed[clientId] = keys;

      // Toggled again while this was in flight. Toggled back to the same
      // set, there is nothing more to send.
      if (_pinsUnsent.contains(clientId)) {
        if (!listEquals(_pinsWanted[clientId], keys)) continue;
        _pinsUnsent.remove(clientId);
      }
      if (!saved) _putConfirmedPinsBack(clientId);
    }
  }

  /// The last write for [clientId] failed: what the trainer asked for is
  /// not what the server holds, so the pins go back to what it confirmed.
  void _putConfirmedPinsBack(String clientId) {
    final confirmed = _pinsConfirmed[clientId] ?? const <String>[];
    // Only on screen if this is still the client being shown — a slow
    // failure for a client the trainer has since left must not rewrite what
    // they're looking at now. Any day of theirs: pins aren't per day.
    if (_loadedClientId != clientId) return;
    final shownNow = _summary;
    if (shownNow != null) _summary = _withPins(shownNow, confirmed);
    _pinError = ConsoleError.saveNutrientPins;
    notifyListeners();
  }

  // ── Nutrition targets and meal templates ─────────────────────────────────

  /// Bumped when the pane moves to another client. A write captures it when
  /// it starts and applies its answer only if it is unchanged — the visit,
  /// not the client id, because coming back to the same client is a new
  /// visit too (as in the Workout Builder's `_write`).
  int _clientGeneration = 0;

  bool _savingTargets = false;
  ConsoleError? _targetsError;

  /// Whether a targets write is in flight. Each one carries the whole state,
  /// so only one goes at a time: the editor's buttons wait on this.
  bool get savingTargets => _savingTargets;

  /// Why the last targets write failed; null once another is attempted.
  ConsoleError? get targetsError => _targetsError;

  /// Forgets a failed write's error. The editor calls it as it opens: the
  /// error belongs to the attempt that made it, and is cleared only by the
  /// next attempt or a client switch otherwise, so it came back on the next
  /// visit to the sheet before anything had been touched.
  void clearTargetsError() {
    if (_targetsError == null) return;
    _targetsError = null;
    notifyListeners();
  }

  /// Sets [clientId]'s targets, or clears them when [targets] is null.
  ///
  /// Nothing changes on screen until the server has answered: the targets
  /// card keeps showing what the server last confirmed, and a failure leaves
  /// it that way with [targetsError] set, so there is nothing to put back.
  /// On success the summary is read again (kept on screen), because the
  /// day's goal, its macro targets and the week's bars all follow from them.
  /// Returns whether the write succeeded in this visit.
  Future<bool> saveTargets(String clientId, NutritionTargets? targets) async {
    if (_savingTargets) return false;
    final generation = _clientGeneration;
    _savingTargets = true;
    _targetsError = null;
    notifyListeners();

    ConsoleError? failure;
    await _reads.write(() async {
      try {
        if (targets == null) {
          await _repository.clearClientNutritionTargets(clientId);
        } else {
          await _repository.setClientNutritionTargets(clientId, targets);
        }
      } catch (e, stackTrace) {
        _logger.e(
          'Failed to save nutrition targets for client $clientId',
          error: e,
          stackTrace: stackTrace,
        );
        failure =
            isLicenceLapsed(e)
                ? ConsoleError.licenceLapsed
                : (targets == null
                    ? ConsoleError.clearNutritionTargets
                    : ConsoleError.saveNutritionTargets);
      }
    });

    // Moved to another client meanwhile: their pane has its own state, and
    // the load that started it already cleared this write's flags.
    if (generation != _clientGeneration) return false;
    _savingTargets = false;
    _targetsError = failure;
    notifyListeners();
    if (failure != null) return false;
    unawaited(load(clientId, keepShown: true));
    return true;
  }

  /// The templates being sent right now, by template id, so each row's
  /// button can wait on its own send.
  final Set<String> _sendingTemplateIds = {};

  /// The id each template's copy is sent under, kept from a failed send so
  /// its retry names the same copy, and dropped once one succeeds — a send
  /// whose answer was lost then can't leave the client two copies.
  final Map<String, String> _copyIds = {};

  /// The trainer's console meal library, to send from. Read when the sheet
  /// that lists it opens; not part of the pane's live state.
  Future<List<TrainerMealTemplate>> mealTemplates() =>
      _repository.getMealTemplates();

  /// Saves [template] to the library under [id] — a create when [existing]
  /// is false. Answers the error to show, or null once saved. The caller
  /// mints [id] when the form opens, so a create that is sent again after
  /// a lost answer lands on the meal it made instead of making a second.
  Future<ConsoleError?> saveMealTemplate(
    MealTemplate template,
    String id, {
    required bool existing,
  }) async {
    final body = TrainerMealTemplate.requestBody(template, id);
    try {
      if (existing) {
        await _repository.updateMealTemplate(id, body);
      } else {
        await _repository.createMealTemplate(body);
      }
      return null;
    } catch (e, stackTrace) {
      _logger.e('Failed to save meal template $id', error: e, stackTrace: stackTrace);
      return isLicenceLapsed(e)
          ? ConsoleError.licenceLapsed
          : ConsoleError.saveMealTemplate;
    }
  }

  /// Removes a meal from the library. Copies already sent are the clients' own
  /// and stay. Answers the error to show, or null once deleted.
  Future<ConsoleError?> deleteMealTemplate(String id) async {
    try {
      await _repository.deleteMealTemplate(id);
      return null;
    } catch (e, stackTrace) {
      _logger.e('Failed to delete meal template $id', error: e, stackTrace: stackTrace);
      return isLicenceLapsed(e)
          ? ConsoleError.licenceLapsed
          : ConsoleError.deleteMealTemplate;
    }
  }

  bool isSendingTemplate(String templateId) =>
      _sendingTemplateIds.contains(templateId);

  /// Sends [clientId] a copy of the trainer's template [templateId]. Guarded
  /// per template before its first await, so a double tap sends once — and
  /// answers [TemplateSend.alreadySending], which is not a success: the
  /// first send is still in flight and its own answer is the one that counts.
  Future<TemplateSend> sendMealTemplate(
    String clientId,
    String templateId,
  ) async {
    if (!_sendingTemplateIds.add(templateId)) {
      return const TemplateSendAlreadySending();
    }
    final generation = _clientGeneration;
    final key = '$clientId/$templateId';
    final copyId = _copyIds.putIfAbsent(key, () => const Uuid().v4());
    notifyListeners();

    TemplateSend outcome = const TemplateSent();
    try {
      await _repository.sendMealTemplate(
        clientId,
        templateId: templateId,
        copyId: copyId,
      );
      _copyIds.remove(key);
    } catch (e, stackTrace) {
      _logger.e(
        'Failed to send meal template $templateId to client $clientId',
        error: e,
        stackTrace: stackTrace,
      );
      // The id is kept only where the copy may exist: a retry then resolves
      // to it instead of making a second. After an answer that says it never
      // will — a 410 because the client deleted the copy, a 409, a 404 — a
      // kept id would be sent again and refused again, on every tap, until
      // the console was reloaded.
      if (!mayHaveReachedServer(e)) _copyIds.remove(key);
      outcome = TemplateSendFailed(
        isLicenceLapsed(e)
            ? ConsoleError.licenceLapsed
            : ConsoleError.sendMealTemplate,
      );
    }
    if (generation == _clientGeneration) {
      _sendingTemplateIds.remove(templateId);
      notifyListeners();
    }
    return outcome;
  }

  static ClientNutritionSummary _withPins(
    ClientNutritionSummary summary,
    List<String> pins,
  ) => ClientNutritionSummary(
    date: summary.date,
    calorieGoal: summary.calorieGoal,
    dayTargets: summary.dayTargets,
    targets: summary.targets,
    isTrainingDay: summary.isTrainingDay,
    totalCalories: summary.totalCalories,
    macros: summary.macros,
    loggedMeals: summary.loggedMeals,
    sevenDayTrend: summary.sevenDayTrend,
    micronutrients: summary.micronutrients,
    micronutrientsLocked: summary.micronutrientsLocked,
    pinnedNutrients: pins,
  );
}
