import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api/dio_client.dart';
import '../auth/auth_provider.dart';

class TodayExerciseSummary {
  final String id;
  final String? catalogExerciseId;
  final String? legacyExerciseId;
  final String? mediaId;
  final String name;
  final String primaryMuscle;
  final String equipment;
  final int sets;
  final String reps;
  final int restSeconds;
  final String notes;
  final bool hasMedia;

  const TodayExerciseSummary({
    required this.id,
    this.catalogExerciseId,
    this.legacyExerciseId,
    this.mediaId,
    required this.name,
    this.primaryMuscle = '',
    this.equipment = '',
    required this.sets,
    required this.reps,
    required this.restSeconds,
    this.notes = '',
    this.hasMedia = false,
  });

  factory TodayExerciseSummary.fromJson(Map<String, dynamic> json) =>
      TodayExerciseSummary(
        id: json['id'] as String? ?? '',
        catalogExerciseId: json['catalog_exercise_id'] as String?,
        legacyExerciseId: json['legacy_exercise_id'] as String?,
        mediaId: json['media_id'] as String?,
        name: json['name'] as String? ?? '',
        primaryMuscle: json['primary_muscle'] as String? ?? '',
        equipment: json['equipment'] as String? ?? '',
        sets: (json['sets'] as num?)?.toInt() ?? 0,
        reps: json['reps'] as String? ?? '',
        restSeconds: (json['rest_seconds'] as num?)?.toInt() ?? 60,
        notes: json['notes'] as String? ?? '',
        hasMedia: json['has_media'] as bool? ?? false,
      );
}

class TodaySuggestion {
  final String assignmentId;
  final String assignmentTitle;
  final String goal;
  final int versionNumber;
  final String sessionId;
  final String sessionTitle;
  final int dayOfWeek;
  final bool exactDayMatch;
  final List<TodayExerciseSummary> exercises;

  const TodaySuggestion({
    required this.assignmentId,
    required this.assignmentTitle,
    this.goal = '',
    required this.versionNumber,
    required this.sessionId,
    required this.sessionTitle,
    required this.dayOfWeek,
    required this.exactDayMatch,
    this.exercises = const [],
  });

  factory TodaySuggestion.fromJson(Map<String, dynamic> json) => TodaySuggestion(
        assignmentId: json['assignment_id'] as String? ?? '',
        assignmentTitle: json['assignment_title'] as String? ?? '',
        goal: json['goal'] as String? ?? '',
        versionNumber: (json['version_number'] as num?)?.toInt() ?? 1,
        sessionId: json['session_id'] as String? ?? '',
        sessionTitle: json['session_title'] as String? ?? '',
        dayOfWeek: (json['day_of_week'] as num?)?.toInt() ?? 0,
        exactDayMatch: json['exact_day_match'] as bool? ?? false,
        exercises: (json['exercises'] as List? ?? const [])
            .map((e) => TodayExerciseSummary.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class TodayAssignmentSummary {
  final String id;
  final String templateTitle;
  final String goal;
  final int versionNumber;
  final int sessionCount;
  final String status;

  const TodayAssignmentSummary({
    required this.id,
    required this.templateTitle,
    this.goal = '',
    required this.versionNumber,
    required this.sessionCount,
    required this.status,
  });

  factory TodayAssignmentSummary.fromJson(Map<String, dynamic> json) =>
      TodayAssignmentSummary(
        id: json['id'] as String? ?? '',
        templateTitle: json['template_title'] as String? ?? '',
        goal: json['goal'] as String? ?? '',
        versionNumber: (json['version_number'] as num?)?.toInt() ?? 1,
        sessionCount: (json['session_count'] as num?)?.toInt() ?? 0,
        status: json['status'] as String? ?? 'ACTIVE',
      );
}

class SetLogEntry {
  final String? id;
  final String? exerciseId;
  final String? catalogExerciseId;
  final String exerciseName;
  final int setNumber;
  final int repsDone;
  final double loadKg;
  final bool completed;

  const SetLogEntry({
    this.id,
    this.exerciseId,
    this.catalogExerciseId,
    required this.exerciseName,
    required this.setNumber,
    required this.repsDone,
    required this.loadKg,
    required this.completed,
  });

  factory SetLogEntry.fromJson(Map<String, dynamic> json) => SetLogEntry(
        id: json['id'] as String?,
        exerciseId: json['exercise_id'] as String?,
        catalogExerciseId: json['catalog_exercise_id'] as String?,
        exerciseName: json['exercise_name'] as String? ?? '',
        setNumber: (json['set_number'] as num?)?.toInt() ?? 1,
        repsDone: (json['reps_done'] as num?)?.toInt() ?? 0,
        loadKg: (json['load_kg'] as num?)?.toDouble() ?? 0.0,
        completed: json['completed'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        if (exerciseId != null && exerciseId!.isNotEmpty) 'exercise_id': exerciseId,
        if (catalogExerciseId != null && catalogExerciseId!.isNotEmpty)
          'catalog_exercise_id': catalogExerciseId,
        'exercise_name': exerciseName,
        'set_number': setNumber,
        'reps_done': repsDone,
        'load_kg': loadKg,
        'completed': completed,
      };
}

class WorkoutFeedbackEntry {
  final String id;
  final int difficultyRating;
  final String comment;
  final String createdAt;

  const WorkoutFeedbackEntry({
    this.id = '',
    required this.difficultyRating,
    this.comment = '',
    this.createdAt = '',
  });

  factory WorkoutFeedbackEntry.fromJson(Map<String, dynamic> json) =>
      WorkoutFeedbackEntry(
        id: json['id'] as String? ?? '',
        difficultyRating: (json['difficulty_rating'] as num?)?.toInt() ?? 3,
        comment: json['comment'] as String? ?? '',
        createdAt: json['created_at'] as String? ?? '',
      );
}

class ExecutedSessionEntry {
  final String id;
  final String assignmentId;
  final String assignmentTitle;
  final int versionNumber;
  final String clientIdempotencyKey;
  final String? sessionId;
  final String sessionTitle;
  final int dayIndex;
  final String startedAt;
  final String finishedAt;
  final int? rpe;
  final String notes;
  final double totalVolumeKg;
  final int completedSetsCount;
  final List<SetLogEntry> setLogs;
  final WorkoutFeedbackEntry? feedback;

  const ExecutedSessionEntry({
    required this.id,
    required this.assignmentId,
    required this.assignmentTitle,
    required this.versionNumber,
    required this.clientIdempotencyKey,
    this.sessionId,
    required this.sessionTitle,
    required this.dayIndex,
    required this.startedAt,
    required this.finishedAt,
    this.rpe,
    this.notes = '',
    this.totalVolumeKg = 0.0,
    this.completedSetsCount = 0,
    this.setLogs = const [],
    this.feedback,
  });

  factory ExecutedSessionEntry.fromJson(Map<String, dynamic> json) =>
      ExecutedSessionEntry(
        id: json['id'] as String? ?? '',
        assignmentId: json['assignment_id'] as String? ?? '',
        assignmentTitle: json['assignment_title'] as String? ?? '',
        versionNumber: (json['version_number'] as num?)?.toInt() ?? 1,
        clientIdempotencyKey: json['client_idempotency_key'] as String? ?? '',
        sessionId: json['session_id'] as String?,
        sessionTitle: json['session_title'] as String? ?? '',
        dayIndex: (json['day_index'] as num?)?.toInt() ?? 0,
        startedAt: json['started_at'] as String? ?? '',
        finishedAt: json['finished_at'] as String? ?? '',
        rpe: (json['rpe'] as num?)?.toInt(),
        notes: json['notes'] as String? ?? '',
        totalVolumeKg: (json['total_volume_kg'] as num?)?.toDouble() ?? 0.0,
        completedSetsCount: (json['completed_sets_count'] as num?)?.toInt() ?? 0,
        setLogs: (json['set_logs'] as List? ?? const [])
            .map((e) => SetLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        feedback: json['feedback'] is Map
            ? WorkoutFeedbackEntry.fromJson(
                Map<String, dynamic>.from(json['feedback'] as Map),
              )
            : null,
      );
}

class StudentTodayData {
  final String studentId;
  final int todayWeekday;
  final int weeklyCompletedCount;
  final TodaySuggestion? suggestedWorkout;
  final List<TodayAssignmentSummary> activeAssignments;
  final List<ExecutedSessionEntry> recentExecutions;

  const StudentTodayData({
    required this.studentId,
    required this.todayWeekday,
    required this.weeklyCompletedCount,
    this.suggestedWorkout,
    this.activeAssignments = const [],
    this.recentExecutions = const [],
  });

  factory StudentTodayData.fromJson(Map<String, dynamic> json) => StudentTodayData(
        studentId: json['student_id'] as String? ?? '',
        todayWeekday: (json['today_weekday'] as num?)?.toInt() ?? 0,
        weeklyCompletedCount:
            (json['weekly_completed_count'] as num?)?.toInt() ?? 0,
        suggestedWorkout: json['suggested_workout'] is Map
            ? TodaySuggestion.fromJson(
                Map<String, dynamic>.from(json['suggested_workout'] as Map),
              )
            : null,
        activeAssignments: (json['active_assignments'] as List? ?? const [])
            .map(
              (e) => TodayAssignmentSummary.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
        recentExecutions: (json['recent_executions'] as List? ?? const [])
            .map(
              (e) => ExecutedSessionEntry.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList(),
      );
}

class RecordExecutionRequest {
  final String assignmentId;
  final String clientIdempotencyKey;
  final String? sessionId;
  final String sessionTitle;
  final int dayIndex;
  final DateTime startedAt;
  final DateTime finishedAt;
  final int? rpe;
  final String notes;
  final List<SetLogEntry> setLogs;
  final int? difficultyRating;
  final String feedbackComment;

  const RecordExecutionRequest({
    required this.assignmentId,
    required this.clientIdempotencyKey,
    this.sessionId,
    required this.sessionTitle,
    required this.dayIndex,
    required this.startedAt,
    required this.finishedAt,
    this.rpe,
    this.notes = '',
    this.setLogs = const [],
    this.difficultyRating,
    this.feedbackComment = '',
  });

  factory RecordExecutionRequest.fromJson(Map<String, dynamic> json) {
    final fbMap = json['feedback'] is Map
        ? Map<String, dynamic>.from(json['feedback'] as Map)
        : null;
    return RecordExecutionRequest(
      assignmentId: json['assignment_id'] as String? ?? '',
      clientIdempotencyKey: json['client_idempotency_key'] as String? ?? '',
      sessionId: json['session_id'] as String?,
      sessionTitle: json['session_title'] as String? ?? '',
      dayIndex: (json['day_index'] as num?)?.toInt() ?? 0,
      startedAt: DateTime.tryParse(json['started_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      finishedAt: DateTime.tryParse(json['finished_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      rpe: (json['rpe'] as num?)?.toInt(),
      notes: json['notes'] as String? ?? '',
      setLogs: (json['set_logs'] as List? ?? const [])
          .map((e) => SetLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      difficultyRating: (fbMap?['difficulty_rating'] as num?)?.toInt(),
      feedbackComment: fbMap?['comment'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'assignment_id': assignmentId,
        'client_idempotency_key': clientIdempotencyKey,
        if (sessionId != null && sessionId!.isNotEmpty) 'session_id': sessionId,
        'session_title': sessionTitle,
        'day_index': dayIndex,
        'started_at': startedAt.toUtc().toIso8601String(),
        'finished_at': finishedAt.toUtc().toIso8601String(),
        if (rpe != null) 'rpe': rpe,
        'notes': notes,
        'set_logs': setLogs.map((e) => e.toJson()).toList(),
        if (difficultyRating != null)
          'feedback': {
            'difficulty_rating': difficultyRating,
            'comment': feedbackComment,
          },
      };
}

class RecordExecutionResult {
  final bool idempotentReplay;
  final ExecutedSessionEntry execution;

  const RecordExecutionResult({
    required this.idempotentReplay,
    required this.execution,
  });

  factory RecordExecutionResult.fromJson(Map<String, dynamic> json) =>
      RecordExecutionResult(
        idempotentReplay: json['idempotent_replay'] as bool? ?? false,
        execution: ExecutedSessionEntry.fromJson(
          Map<String, dynamic>.from(json['execution'] as Map? ?? const {}),
        ),
      );
}

String generateClientIdempotencyKey() {
  final rng = Random.secure();
  final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
  final randBytes = List<int>.generate(8, (_) => rng.nextInt(256));
  final hex = randBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'exec-$ts-$hex';
}

abstract class PendingExecutionStore {
  Future<List<RecordExecutionRequest>> loadAll();
  Future<void> upsert(RecordExecutionRequest req);
  Future<void> removeByKey(String key);
}

class InMemoryPendingExecutionStore implements PendingExecutionStore {
  final List<RecordExecutionRequest> _items = [];

  @override
  Future<List<RecordExecutionRequest>> loadAll() async =>
      List<RecordExecutionRequest>.from(_items);

  @override
  Future<void> upsert(RecordExecutionRequest req) async {
    _items.removeWhere((e) => e.clientIdempotencyKey == req.clientIdempotencyKey);
    _items.add(req);
  }

  @override
  Future<void> removeByKey(String key) async {
    _items.removeWhere((e) => e.clientIdempotencyKey == key);
  }
}

class SecurePendingExecutionStore implements PendingExecutionStore {
  static const _storageKey = 'pending_workout_executions';
  final FlutterSecureStorage _storage;

  const SecurePendingExecutionStore(this._storage);

  @override
  Future<List<RecordExecutionRequest>> loadAll() async {
    try {
      final raw = await _storage.read(key: _storageKey);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List? ?? const [];
      return list
          .map(
            (e) => RecordExecutionRequest.fromJson(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> upsert(RecordExecutionRequest req) async {
    final items = await loadAll();
    items.removeWhere((e) => e.clientIdempotencyKey == req.clientIdempotencyKey);
    items.add(req);
    await _storage.write(
      key: _storageKey,
      value: jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<void> removeByKey(String key) async {
    final items = await loadAll();
    items.removeWhere((e) => e.clientIdempotencyKey == key);
    if (items.isEmpty) {
      await _storage.delete(key: _storageKey);
      return;
    }
    await _storage.write(
      key: _storageKey,
      value: jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}

abstract class ExecutionService {
  Future<StudentTodayData> getToday();
  Future<RecordExecutionResult> recordExecution(RecordExecutionRequest req);
  Future<List<ExecutedSessionEntry>> listExecutions({
    String? studentId,
    int limit = 30,
  });
  Future<WorkoutFeedbackEntry> submitFeedback(
    String executionId, {
    required int difficultyRating,
    required String comment,
  });
}

class DioExecutionService implements ExecutionService {
  final DioClient _client;

  const DioExecutionService(this._client);

  @override
  Future<StudentTodayData> getToday() async {
    final res = await _client.dio.get<dynamic>('/student/today');
    return StudentTodayData.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  @override
  Future<RecordExecutionResult> recordExecution(
    RecordExecutionRequest req,
  ) async {
    final res = await _client.dio.post<dynamic>(
      '/student/executions',
      data: req.toJson(),
    );
    return RecordExecutionResult.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }

  @override
  Future<List<ExecutedSessionEntry>> listExecutions({
    String? studentId,
    int limit = 30,
  }) async {
    final res = await _client.dio.get<dynamic>(
      '/student/executions',
      queryParameters: {
        if (studentId != null && studentId.isNotEmpty) 'student_id': studentId,
        'limit': limit,
      },
    );
    final list = res.data as List? ?? const [];
    return list
        .map(
          (e) => ExecutedSessionEntry.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
  }

  @override
  Future<WorkoutFeedbackEntry> submitFeedback(
    String executionId, {
    required int difficultyRating,
    required String comment,
  }) async {
    final res = await _client.dio.post<dynamic>(
      '/student/executions/$executionId/feedback',
      data: {
        'difficulty_rating': difficultyRating,
        'comment': comment,
      },
    );
    return WorkoutFeedbackEntry.fromJson(
      Map<String, dynamic>.from(res.data as Map),
    );
  }
}

final pendingExecutionStoreProvider = Provider<PendingExecutionStore>((ref) {
  if (kIsWeb) {
    return InMemoryPendingExecutionStore();
  }
  return SecurePendingExecutionStore(ref.watch(secureStorageProvider));
});

final executionServiceProvider = Provider<ExecutionService>((ref) {
  return DioExecutionService(ref.watch(dioClientProvider));
});

class PendingExecutionsNotifier extends Notifier<List<RecordExecutionRequest>> {
  @override
  List<RecordExecutionRequest> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final store = ref.read(pendingExecutionStoreProvider);
    final loaded = await store.loadAll();
    if (loaded.isNotEmpty) {
      state = loaded;
    }
  }

  bool _shouldQueueError(Object err) {
    if (err is DioException) {
      final code = err.response?.statusCode;
      return code == null || code >= 500;
    }
    return false;
  }

  Future<RecordExecutionResult?> submitOrQueue(
    RecordExecutionRequest req,
  ) async {
    final service = ref.read(executionServiceProvider);
    final store = ref.read(pendingExecutionStoreProvider);
    try {
      final res = await service.recordExecution(req);
      await store.removeByKey(req.clientIdempotencyKey);
      state = state
          .where((e) => e.clientIdempotencyKey != req.clientIdempotencyKey)
          .toList();
      ref.invalidate(studentTodayProvider);
      ref.invalidate(studentExecutionsProvider);
      return res;
    } catch (e) {
      if (_shouldQueueError(e)) {
        await store.upsert(req);
        final updated =
            state
                .where((x) => x.clientIdempotencyKey != req.clientIdempotencyKey)
                .toList()
              ..add(req);
        state = updated;
        return null;
      }
      rethrow;
    }
  }

  Future<int> syncPending() async {
    final service = ref.read(executionServiceProvider);
    final store = ref.read(pendingExecutionStoreProvider);
    final current = List<RecordExecutionRequest>.from(state);
    var synced = 0;

    for (final req in current) {
      try {
        await service.recordExecution(req);
        await store.removeByKey(req.clientIdempotencyKey);
        state = state
            .where((e) => e.clientIdempotencyKey != req.clientIdempotencyKey)
            .toList();
        synced++;
      } catch (e) {
        if (!_shouldQueueError(e)) {
          rethrow;
        }
      }
    }

    if (synced > 0) {
      ref.invalidate(studentTodayProvider);
      ref.invalidate(studentExecutionsProvider);
    }
    return synced;
  }
}

final pendingExecutionsProvider =
    NotifierProvider<PendingExecutionsNotifier, List<RecordExecutionRequest>>(
  PendingExecutionsNotifier.new,
);

final studentTodayProvider = FutureProvider.autoDispose<StudentTodayData>((ref) {
  return ref.watch(executionServiceProvider).getToday();
});

final studentExecutionsProvider =
    FutureProvider.autoDispose<List<ExecutedSessionEntry>>((ref) {
  return ref.watch(executionServiceProvider).listExecutions();
});
