import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';
import 'package:ForgeForm/feature/trainer_console/data/trainer_console_repository.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/console_error.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/plan_schedule.dart';
import 'package:ForgeForm/feature/trainer_console/domain/models/trainer_console_models.dart';
import 'package:ForgeForm/feature/trainer_console/presentation/providers/request_failure.dart';

/// How [ProgrammeAssigner.assign] ended.
sealed class ProgrammeAssignment {
  const ProgrammeAssignment();
}

/// The client has their copy; [plan] is it.
class ProgrammeAssigned extends ProgrammeAssignment {
  final WorkoutPlanSummary plan;
  const ProgrammeAssigned(this.plan);
}

/// The same programme is already on its way to the same client; nothing was
/// sent now, and the answer that counts is the first one's.
class ProgrammeAssignAlreadyRunning extends ProgrammeAssignment {
  const ProgrammeAssignAlreadyRunning();
}

class ProgrammeAssignFailed extends ProgrammeAssignment {
  final ConsoleError error;
  const ProgrammeAssignFailed(this.error);
}

/// Gives a client their own copy of a programme from the trainer's library.
///
/// It is the meal-template send ([NutritionProvider.sendMealTemplate]) for
/// programmes, and it is one object so the Programmes section and the Workout
/// Builder's "start from a programme" share a set of copy ids: a send from one
/// that failed in doubt is retried by the other under the same id.
///
/// The copy is stored under an id the console mints, and a retry names the same
/// one, so an assign whose answer was lost — the server may have made the whole
/// plan — can't leave the client two. The id is kept only where the copy may
/// exist (no answer, or a 5xx); after a refusal a kept id would be sent again
/// and refused again on every tap until the console was reloaded
/// (`docs/trainer-nutrition-targets.md` §8, `docs/trainer-programme-library.md`).
class ProgrammeAssigner extends ChangeNotifier {
  final TrainerConsoleRepository _repository;
  final Logger _logger = Logger();

  ProgrammeAssigner({TrainerConsoleRepository? repository})
    : _repository = repository ?? TrainerConsoleRepository();

  /// The assigns in flight, as `'$clientId/$programmeId'`.
  final Set<String> _running = {};

  /// The id each pair's copy is sent under, kept from an assign that may have
  /// reached the server and dropped once one is answered.
  final Map<String, String> _copyIds = {};

  bool isAssigning(String programmeId, String clientId) =>
      _running.contains(_key(programmeId, clientId));

  /// Assigns [programmeId] to [clientId]. Guarded before its first await, so a
  /// double tap sends once and answers [ProgrammeAssignAlreadyRunning], which is
  /// not a success.
  ///
  /// [schedule] is the copy's Cycle, its slots programme day ids; null is Free
  /// choice. A retry under a kept id gets the first copy as it is, so if the
  /// trainer changed the schedule in between, the plan answered is the truth.
  Future<ProgrammeAssignment> assign(
    String programmeId,
    String clientId, {
    required bool makeActive,
    PlanSchedule? schedule,
  }) async {
    final key = _key(programmeId, clientId);
    if (!_running.add(key)) return const ProgrammeAssignAlreadyRunning();
    final planId = _copyIds.putIfAbsent(key, () => const Uuid().v4());
    notifyListeners();

    ProgrammeAssignment outcome;
    try {
      final plan = await _repository.assignProgramme(
        programmeId,
        clientId: clientId,
        planId: planId,
        makeActive: makeActive,
        schedule: schedule,
      );
      _copyIds.remove(key);
      outcome = ProgrammeAssigned(plan);
    } catch (e, stackTrace) {
      _logger.e(
        'Failed to assign programme $programmeId to client $clientId',
        error: e,
        stackTrace: stackTrace,
      );
      if (!mayHaveReachedServer(e)) _copyIds.remove(key);
      outcome = ProgrammeAssignFailed(_errorFor(e));
    }
    _running.remove(key);
    notifyListeners();
    return outcome;
  }

  static ConsoleError _errorFor(Object e) {
    if (isLicenceLapsed(e)) return ConsoleError.licenceLapsed;
    if (e is WorkoutSaveException &&
        e.failure == WorkoutSaveFailure.unknownExercise) {
      return ConsoleError.programmeMissingExercise;
    }
    return ConsoleError.assignProgramme;
  }

  static String _key(String programmeId, String clientId) =>
      '$clientId/$programmeId';
}
