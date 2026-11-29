import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/dio_client.dart';
import '../auth/auth_provider.dart';

class BodyMeasurementItem {
  final String id;
  final String site;
  final String labelPT;
  final double valueCm;

  const BodyMeasurementItem({
    this.id = '',
    required this.site,
    this.labelPT = '',
    required this.valueCm,
  });

  factory BodyMeasurementItem.fromJson(Map<String, dynamic> json) =>
      BodyMeasurementItem(
        id: json['id'] as String? ?? '',
        site: json['site'] as String? ?? '',
        labelPT: json['label_pt'] as String? ?? '',
        valueCm: (json['value_cm'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'site': site,
        'value_cm': valueCm,
      };
}

class AssessmentItem {
  final String id;
  final String organizationId;
  final String studentId;
  final String assessedOn;
  final String method;
  final double? weightKg;
  final double? heightCm;
  final double? bmi;
  final double? bodyFatPct;
  final double? leanMassKg;
  final String notes;
  final List<BodyMeasurementItem> measurements;

  const AssessmentItem({
    required this.id,
    this.organizationId = '',
    required this.studentId,
    required this.assessedOn,
    required this.method,
    this.weightKg,
    this.heightCm,
    this.bmi,
    this.bodyFatPct,
    this.leanMassKg,
    this.notes = '',
    this.measurements = const [],
  });

  factory AssessmentItem.fromJson(Map<String, dynamic> json) => AssessmentItem(
        id: json['id'] as String? ?? '',
        organizationId: json['organization_id'] as String? ?? '',
        studentId: json['student_id'] as String? ?? '',
        assessedOn: json['assessed_on'] as String? ?? '',
        method: json['method'] as String? ?? 'GENERAL',
        weightKg: (json['weight_kg'] as num?)?.toDouble(),
        heightCm: (json['height_cm'] as num?)?.toDouble(),
        bmi: (json['bmi'] as num?)?.toDouble(),
        bodyFatPct: (json['body_fat_pct'] as num?)?.toDouble(),
        leanMassKg: (json['lean_mass_kg'] as num?)?.toDouble(),
        notes: json['notes'] as String? ?? '',
        measurements: (json['measurements'] as List? ?? const [])
            .map((e) =>
                BodyMeasurementItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class WeightSeriesPoint {
  final String date;
  final double weightKg;

  const WeightSeriesPoint({required this.date, required this.weightKg});

  factory WeightSeriesPoint.fromJson(Map<String, dynamic> json) =>
      WeightSeriesPoint(
        date: json['date'] as String? ?? '',
        weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 0,
      );
}

class MeasurementPoint {
  final String date;
  final double valueCm;

  const MeasurementPoint({required this.date, required this.valueCm});

  factory MeasurementPoint.fromJson(Map<String, dynamic> json) =>
      MeasurementPoint(
        date: json['date'] as String? ?? '',
        valueCm: (json['value_cm'] as num?)?.toDouble() ?? 0,
      );
}

class MeasurementSiteSeries {
  final String site;
  final String labelPT;
  final List<MeasurementPoint> points;

  const MeasurementSiteSeries({
    required this.site,
    required this.labelPT,
    this.points = const [],
  });

  factory MeasurementSiteSeries.fromJson(Map<String, dynamic> json) =>
      MeasurementSiteSeries(
        site: json['site'] as String? ?? '',
        labelPT: json['label_pt'] as String? ?? '',
        points: (json['points'] as List? ?? const [])
            .map((e) =>
                MeasurementPoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class WeeklyEvolutionPoint {
  final String weekStart;
  final int sessionsCount;
  final double totalVolumeKg;
  final int totalSets;

  const WeeklyEvolutionPoint({
    required this.weekStart,
    required this.sessionsCount,
    required this.totalVolumeKg,
    required this.totalSets,
  });

  factory WeeklyEvolutionPoint.fromJson(Map<String, dynamic> json) =>
      WeeklyEvolutionPoint(
        weekStart: json['week_start'] as String? ?? '',
        sessionsCount: (json['sessions_count'] as num?)?.toInt() ?? 0,
        totalVolumeKg: (json['total_volume_kg'] as num?)?.toDouble() ?? 0,
        totalSets: (json['total_sets'] as num?)?.toInt() ?? 0,
      );
}

class ExerciseTrendPoint {
  final String date;
  final double maxLoadKg;
  final double totalVolumeKg;

  const ExerciseTrendPoint({
    required this.date,
    required this.maxLoadKg,
    required this.totalVolumeKg,
  });

  factory ExerciseTrendPoint.fromJson(Map<String, dynamic> json) =>
      ExerciseTrendPoint(
        date: json['date'] as String? ?? '',
        maxLoadKg: (json['max_load_kg'] as num?)?.toDouble() ?? 0,
        totalVolumeKg: (json['total_volume_kg'] as num?)?.toDouble() ?? 0,
      );
}

class ExercisePR {
  final String exerciseName;
  final double maxLoadKg;
  final int repsAtMaxLoad;
  final double maxSetVolumeKg;
  final String achievedAt;
  final List<ExerciseTrendPoint> trend;

  const ExercisePR({
    required this.exerciseName,
    required this.maxLoadKg,
    required this.repsAtMaxLoad,
    required this.maxSetVolumeKg,
    this.achievedAt = '',
    this.trend = const [],
  });

  factory ExercisePR.fromJson(Map<String, dynamic> json) => ExercisePR(
        exerciseName: json['exercise_name'] as String? ?? '',
        maxLoadKg: (json['max_load_kg'] as num?)?.toDouble() ?? 0,
        repsAtMaxLoad: (json['reps_at_max_load'] as num?)?.toInt() ?? 0,
        maxSetVolumeKg: (json['max_set_volume_kg'] as num?)?.toDouble() ?? 0,
        achievedAt: json['achieved_at'] as String? ?? '',
        trend: (json['trend'] as List? ?? const [])
            .map((e) =>
                ExerciseTrendPoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class StudentEvolutionSummary {
  final double? latestWeightKg;
  final double? weightDeltaKg;
  final double? latestBMI;
  final double? latestBodyFatPct;
  final int totalAssessments;
  final int sessionsLast8Weeks;
  final double totalVolumeLast8Weeks;

  const StudentEvolutionSummary({
    this.latestWeightKg,
    this.weightDeltaKg,
    this.latestBMI,
    this.latestBodyFatPct,
    this.totalAssessments = 0,
    this.sessionsLast8Weeks = 0,
    this.totalVolumeLast8Weeks = 0,
  });

  factory StudentEvolutionSummary.fromJson(Map<String, dynamic> json) =>
      StudentEvolutionSummary(
        latestWeightKg: (json['latest_weight_kg'] as num?)?.toDouble(),
        weightDeltaKg: (json['weight_delta_kg'] as num?)?.toDouble(),
        latestBMI: (json['latest_bmi'] as num?)?.toDouble(),
        latestBodyFatPct: (json['latest_body_fat_pct'] as num?)?.toDouble(),
        totalAssessments: (json['total_assessments'] as num?)?.toInt() ?? 0,
        sessionsLast8Weeks:
            (json['sessions_last_8_weeks'] as num?)?.toInt() ?? 0,
        totalVolumeLast8Weeks:
            (json['total_volume_last_8_weeks'] as num?)?.toDouble() ?? 0,
      );
}

class StudentEvolutionData {
  final String studentId;
  final String disclaimer;
  final StudentEvolutionSummary summary;
  final List<WeightSeriesPoint> weightSeries;
  final List<MeasurementSiteSeries> measurementSeries;
  final List<WeeklyEvolutionPoint> weeklyActivity;
  final List<ExercisePR> personalRecords;
  final List<AssessmentItem> assessments;

  const StudentEvolutionData({
    required this.studentId,
    required this.disclaimer,
    required this.summary,
    this.weightSeries = const [],
    this.measurementSeries = const [],
    this.weeklyActivity = const [],
    this.personalRecords = const [],
    this.assessments = const [],
  });

  factory StudentEvolutionData.fromJson(Map<String, dynamic> json) =>
      StudentEvolutionData(
        studentId: json['student_id'] as String? ?? '',
        disclaimer: json['disclaimer'] as String? ??
            'Indicadores exclusivamente informativos; não constituem diagnóstico clínico.',
        summary: StudentEvolutionSummary.fromJson(
          Map<String, dynamic>.from(json['summary'] as Map? ?? const {}),
        ),
        weightSeries: (json['weight_series'] as List? ?? const [])
            .map((e) =>
                WeightSeriesPoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        measurementSeries: (json['measurement_series'] as List? ?? const [])
            .map((e) => MeasurementSiteSeries.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
        weeklyActivity: (json['weekly_activity'] as List? ?? const [])
            .map((e) => WeeklyEvolutionPoint.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
        personalRecords: (json['personal_records'] as List? ?? const [])
            .map((e) => ExercisePR.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        assessments: (json['assessments'] as List? ?? const [])
            .map((e) =>
                AssessmentItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class StudentOperationalStatus {
  final String studentId;
  final String fullName;
  final String email;
  final String? lastExecutionAt;
  final String? lastAssessmentOn;
  final bool hasActiveWorkout;
  final int activeWorkouts;
  final double? latestWeightKg;
  final bool isActive14d;
  final bool assessmentPending;

  const StudentOperationalStatus({
    required this.studentId,
    required this.fullName,
    required this.email,
    this.lastExecutionAt,
    this.lastAssessmentOn,
    this.hasActiveWorkout = false,
    this.activeWorkouts = 0,
    this.latestWeightKg,
    this.isActive14d = false,
    this.assessmentPending = true,
  });

  factory StudentOperationalStatus.fromJson(Map<String, dynamic> json) =>
      StudentOperationalStatus(
        studentId: json['student_id'] as String? ?? '',
        fullName: json['full_name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        lastExecutionAt: json['last_execution_at'] as String?,
        lastAssessmentOn: json['last_assessment_on'] as String?,
        hasActiveWorkout: json['has_active_workout'] as bool? ?? false,
        activeWorkouts: (json['active_workouts'] as num?)?.toInt() ?? 0,
        latestWeightKg: (json['latest_weight_kg'] as num?)?.toDouble(),
        isActive14d: json['is_active_14d'] as bool? ?? false,
        assessmentPending: json['assessment_pending'] as bool? ?? true,
      );
}

class RecentFeedbackItem {
  final String executionId;
  final String studentId;
  final String studentName;
  final String sessionTitle;
  final int difficultyRating;
  final String comment;
  final String createdAt;

  const RecentFeedbackItem({
    required this.executionId,
    required this.studentId,
    required this.studentName,
    required this.sessionTitle,
    required this.difficultyRating,
    this.comment = '',
    this.createdAt = '',
  });

  factory RecentFeedbackItem.fromJson(Map<String, dynamic> json) =>
      RecentFeedbackItem(
        executionId: json['execution_id'] as String? ?? '',
        studentId: json['student_id'] as String? ?? '',
        studentName: json['student_name'] as String? ?? '',
        sessionTitle: json['session_title'] as String? ?? '',
        difficultyRating: (json['difficulty_rating'] as num?)?.toInt() ?? 0,
        comment: json['comment'] as String? ?? '',
        createdAt: json['created_at'] as String? ?? '',
      );
}

class ExpiringAssignmentItem {
  final String assignmentId;
  final String studentId;
  final String studentName;
  final String templateTitle;
  final String validUntil;

  const ExpiringAssignmentItem({
    required this.assignmentId,
    required this.studentId,
    required this.studentName,
    required this.templateTitle,
    required this.validUntil,
  });

  factory ExpiringAssignmentItem.fromJson(Map<String, dynamic> json) =>
      ExpiringAssignmentItem(
        assignmentId: json['assignment_id'] as String? ?? '',
        studentId: json['student_id'] as String? ?? '',
        studentName: json['student_name'] as String? ?? '',
        templateTitle: json['template_title'] as String? ?? '',
        validUntil: json['valid_until'] as String? ?? '',
      );
}

class TrainerDashboardKPIs {
  final int totalStudents;
  final int activeStudents14d;
  final int inactiveStudents14d;
  final int studentsWithoutWorkout;
  final double adherencePct7d;
  final int executionsLast7d;
  final int pendingAssessmentsCount;
  final int expiringWorkoutsCount;
  final List<StudentOperationalStatus> students;
  final List<RecentFeedbackItem> recentFeedbacks;
  final List<ExpiringAssignmentItem> expiringAssignments;

  const TrainerDashboardKPIs({
    this.totalStudents = 0,
    this.activeStudents14d = 0,
    this.inactiveStudents14d = 0,
    this.studentsWithoutWorkout = 0,
    this.adherencePct7d = 0,
    this.executionsLast7d = 0,
    this.pendingAssessmentsCount = 0,
    this.expiringWorkoutsCount = 0,
    this.students = const [],
    this.recentFeedbacks = const [],
    this.expiringAssignments = const [],
  });

  factory TrainerDashboardKPIs.fromJson(Map<String, dynamic> json) =>
      TrainerDashboardKPIs(
        totalStudents: (json['total_students'] as num?)?.toInt() ?? 0,
        activeStudents14d: (json['active_students_14d'] as num?)?.toInt() ?? 0,
        inactiveStudents14d:
            (json['inactive_students_14d'] as num?)?.toInt() ?? 0,
        studentsWithoutWorkout:
            (json['students_without_workout'] as num?)?.toInt() ?? 0,
        adherencePct7d: (json['adherence_pct_7d'] as num?)?.toDouble() ?? 0,
        executionsLast7d: (json['executions_last_7d'] as num?)?.toInt() ?? 0,
        pendingAssessmentsCount:
            (json['pending_assessments_count'] as num?)?.toInt() ?? 0,
        expiringWorkoutsCount:
            (json['expiring_workouts_count'] as num?)?.toInt() ?? 0,
        students: (json['students'] as List? ?? const [])
            .map((e) => StudentOperationalStatus.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
        recentFeedbacks: (json['recent_feedbacks'] as List? ?? const [])
            .map((e) =>
                RecentFeedbackItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        expiringAssignments: (json['expiring_assignments'] as List? ?? const [])
            .map((e) => ExpiringAssignmentItem.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

abstract class AssessmentService {
  Future<TrainerDashboardKPIs> getTrainerDashboard();
  Future<StudentEvolutionData> getStudentEvolution({String? studentId});
  Future<AssessmentItem> createAssessment({
    String? studentId,
    required String method,
    String? assessedOn,
    double? weightKg,
    double? heightCm,
    double? bodyFatPct,
    double? leanMassKg,
    String notes = '',
    List<BodyMeasurementItem> measurements = const [],
  });
  Future<void> deleteAssessment(String assessmentId);
  Future<void> recordWeight({String? studentId, required double weightKg});
}

class DioAssessmentService implements AssessmentService {
  final Dio _dio;

  DioAssessmentService(this._dio);

  @override
  Future<TrainerDashboardKPIs> getTrainerDashboard() async {
    final res = await _dio.get<Map<String, dynamic>>('/dashboard/trainer');
    return TrainerDashboardKPIs.fromJson(res.data ?? const {});
  }

  @override
  Future<StudentEvolutionData> getStudentEvolution({String? studentId}) async {
    final path = (studentId == null || studentId.isEmpty || studentId == 'me')
        ? '/evolution/me'
        : '/students/$studentId/evolution';
    final res = await _dio.get<Map<String, dynamic>>(path);
    return StudentEvolutionData.fromJson(res.data ?? const {});
  }

  @override
  Future<AssessmentItem> createAssessment({
    String? studentId,
    required String method,
    String? assessedOn,
    double? weightKg,
    double? heightCm,
    double? bodyFatPct,
    double? leanMassKg,
    String notes = '',
    List<BodyMeasurementItem> measurements = const [],
  }) async {
    final path = (studentId == null || studentId.isEmpty || studentId == 'me')
        ? '/assessments'
        : '/students/$studentId/assessments';
    final payload = <String, dynamic>{
      'method': method,
      if (assessedOn != null && assessedOn.isNotEmpty) 'assessed_on': assessedOn,
      if (weightKg != null) 'weight_kg': weightKg,
      if (heightCm != null) 'height_cm': heightCm,
      if (bodyFatPct != null) 'body_fat_pct': bodyFatPct,
      if (leanMassKg != null) 'lean_mass_kg': leanMassKg,
      if (notes.isNotEmpty) 'notes': notes,
      if (measurements.isNotEmpty)
        'measurements': measurements.map((m) => m.toJson()).toList(),
    };
    final res = await _dio.post<Map<String, dynamic>>(path, data: payload);
    return AssessmentItem.fromJson(res.data ?? const {});
  }

  @override
  Future<void> deleteAssessment(String assessmentId) async {
    await _dio.delete<void>('/assessments/$assessmentId');
  }

  @override
  Future<void> recordWeight({String? studentId, required double weightKg}) async {
    final path = (studentId == null || studentId.isEmpty || studentId == 'me')
        ? '/weight-entries'
        : '/students/$studentId/weight-entries';
    await _dio.post<Map<String, dynamic>>(path, data: {'weight_kg': weightKg});
  }
}

final assessmentServiceProvider = Provider<AssessmentService>((ref) {
  return DioAssessmentService(ref.watch(dioClientProvider));
});

final trainerDashboardProvider =
    FutureProvider.autoDispose<TrainerDashboardKPIs>((ref) async {
  return ref.watch(assessmentServiceProvider).getTrainerDashboard();
});

final studentEvolutionProvider = FutureProvider.autoDispose
    .family<StudentEvolutionData, String?>((ref, studentId) async {
  return ref
      .watch(assessmentServiceProvider)
      .getStudentEvolution(studentId: studentId);
});
