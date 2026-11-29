import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fit_brother_app/core/router/app_router.dart';
import 'package:fit_brother_app/features/assessments/assessments_provider.dart';
import 'package:fit_brother_app/features/assessments/student_evolution_screen.dart';
import 'package:fit_brother_app/features/auth/auth_provider.dart';
import 'package:fit_brother_app/features/auth/invite_accept_screen.dart';
import 'package:fit_brother_app/features/auth/login_screen.dart';
import 'package:fit_brother_app/features/auth/password_reset_screen.dart';
import 'package:fit_brother_app/features/catalog/catalog_provider.dart';
import 'package:fit_brother_app/features/catalog/exercise_catalog_screen.dart';
import 'package:fit_brother_app/features/dashboard/dashboard_screen.dart';
import 'package:fit_brother_app/features/executions/executions_provider.dart';
import 'package:fit_brother_app/features/executions/student_shell_screen.dart';
import 'package:fit_brother_app/features/executions/workout_execution_screen.dart';
import 'package:fit_brother_app/features/students/create_student_screen.dart';
import 'package:fit_brother_app/features/students/students_provider.dart';
import 'package:fit_brother_app/features/workouts/plan_detail_screen.dart';
import 'package:fit_brother_app/features/workouts/workout_templates_screen.dart';
import 'package:fit_brother_app/features/workouts/workouts_provider.dart';
import 'package:fit_brother_app/main.dart';

class _TestAuthNotifier extends AuthNotifier {
  final AuthState _initial;

  _TestAuthNotifier(this._initial);

  @override
  AuthState build() => _initial;
}

class _FakeWorkoutBuilderService implements WorkoutBuilderService {
  String? lastLegacyExerciseId;
  bool clonedCalled = false;

  final List<WorkoutTemplateSummary> _templates = [
    const WorkoutTemplateSummary(
      id: 'tpl-1',
      organizationId: 'org-1',
      title: 'Hipertrofia Base AB',
      description: 'Treino base para hipertrofia',
      goal: 'Hipertrofia',
      latestVersionNumber: 1,
      sessionCount: 2,
      exerciseCount: 4,
    ),
  ];

  final List<WorkoutAssignmentSummary> _assignments = const [
    WorkoutAssignmentSummary(
      id: 'asgn-1',
      templateId: 'tpl-1',
      workoutVersionId: 'ver-1',
      studentId: 'stu-1',
      studentName: 'João Silva',
      templateTitle: 'Hipertrofia Base AB',
      goal: 'Hipertrofia',
      versionNumber: 1,
      validFrom: '2026-04-01',
      status: 'ACTIVE',
      sessionCount: 2,
    ),
  ];

  @override
  Future<List<WorkoutTemplateSummary>> listTemplates({bool includeArchived = false}) async {
    return List<WorkoutTemplateSummary>.from(_templates);
  }

  @override
  Future<WorkoutTemplateDetail> getTemplate(String id) async {
    return WorkoutTemplateDetail(
      summary: _templates.first,
      sessions: const [],
      versions: const [],
    );
  }

  @override
  Future<WorkoutTemplateDetail> createTemplate({
    required String title,
    required String description,
    required String goal,
    required List<BuilderSessionItem> sessions,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<WorkoutTemplateDetail> updateTemplate(
    String id, {
    required String title,
    required String description,
    required String goal,
    bool? isArchived,
    required List<BuilderSessionItem> sessions,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<WorkoutTemplateDetail> cloneTemplate(String id, {String title = ''}) async {
    clonedCalled = true;
    final copy = WorkoutTemplateSummary(
      id: 'tpl-2',
      organizationId: 'org-1',
      title: title.isEmpty ? 'Cópia de Hipertrofia Base AB' : title,
      goal: 'Hipertrofia',
      latestVersionNumber: 0,
      sessionCount: 2,
      exerciseCount: 4,
    );
    _templates.add(copy);
    return WorkoutTemplateDetail(summary: copy, sessions: const [], versions: const []);
  }

  @override
  Future<WorkoutVersionSummary> publishVersion(String id) async {
    return const WorkoutVersionSummary(
      id: 'ver-2',
      templateId: 'tpl-1',
      versionNumber: 2,
      title: 'Hipertrofia Base AB',
    );
  }

  @override
  Future<WorkoutAssignmentDetail> assignTemplate(
    String templateId, {
    required String studentId,
    String? workoutVersionId,
    String notes = '',
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<WorkoutAssignmentSummary>> listAssignments({String? studentId}) async {
    return _assignments;
  }

  @override
  Future<WorkoutAssignmentDetail> getAssignment(String id) async {
    return WorkoutAssignmentDetail(
      summary: _assignments.first,
      sessions: const [
        BuilderSessionItem(
          id: 'sess-a',
          title: 'Treino A - Peito e Tríceps',
          dayOfWeek: 1,
          exercises: [
            BuilderExerciseItem(
              id: 'ex-item-1',
              catalogExerciseId: 'ex-1',
              name: 'Supino Reto com Barra',
              sets: 2,
              reps: '10',
              restSeconds: 45,
              hasMedia: true,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<void> updateAssignmentStatus(String id, String status) async {}

  @override
  Future<ResolvedExerciseMedia> resolveExerciseMedia({
    String? legacyExerciseId,
    String? catalogExerciseId,
    String? mediaId,
    String? fallbackVideoUrl,
  }) async {
    lastLegacyExerciseId = legacyExerciseId;
    return const ResolvedExerciseMedia(
      signedUrl: 'https://storage.fitbrother.test/videos/signed-demo.mp4',
      mediaType: 'VIDEO',
      expiresIn: 300,
    );
  }
}

class _FakeCatalogService implements CatalogService {
  final List<CatalogExerciseSummary> _items = const [
    CatalogExerciseSummary(
      id: 'ex-1',
      externalSource: 'free-exercise-db',
      namePT: 'Supino Reto com Barra',
      nameEN: 'Barbell Bench Press - Medium Grip',
      primaryMuscle: 'chest',
      primaryMusclePT: 'Peitoral',
      equipment: 'barbell',
      equipmentPT: 'Barra',
      category: 'strength',
      categoryPT: 'Força / Hipertrofia',
      level: 'beginner',
      licenseInfo: 'The Unlicense (Public Domain)',
      isCustom: false,
    ),
    CatalogExerciseSummary(
      id: 'ex-2',
      organizationId: 'org-1',
      externalSource: 'custom',
      namePT: 'Crucifixo Customizado do Studio',
      primaryMuscle: 'chest',
      primaryMusclePT: 'Peitoral',
      equipment: 'cable',
      equipmentPT: 'Polia / Cabo',
      category: 'strength',
      categoryPT: 'Força / Hipertrofia',
      level: 'intermediate',
      licenseInfo: 'Organização / Conteúdo Próprio',
      isCustom: true,
    ),
  ];

  @override
  Future<CatalogFiltersData> fetchFilters() async {
    return const CatalogFiltersData(
      muscleGroups: [CatalogOption(code: 'chest', namePT: 'Peitoral')],
      equipments: [CatalogOption(code: 'barbell', namePT: 'Barra')],
      categories: [CatalogOption(code: 'strength', namePT: 'Força / Hipertrofia')],
    );
  }

  @override
  Future<CatalogSearchResult> searchExercises(CatalogSearchQuery q) async {
    final filtered = _items.where((item) {
      if (q.scope == 'custom' && !item.isCustom) return false;
      if (q.scope == 'global' && item.isCustom) return false;
      if (q.query.isNotEmpty &&
          !item.namePT.toLowerCase().contains(q.query.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
    return CatalogSearchResult(items: filtered, total: filtered.length);
  }

  @override
  Future<CatalogExerciseDetail> getExercise(String id) async {
    final found = _items.firstWhere((e) => e.id == id);
    return CatalogExerciseDetail(
      summary: found,
      instructionsPT: const ['Mantenha as escápulas estabilizadas.'],
      media: const [],
    );
  }

  @override
  Future<CatalogExerciseDetail> createCustomExercise({
    required String namePT,
    required String primaryMuscle,
    required List<String> secondaryMuscles,
    required String equipment,
    required String category,
    required String level,
    required List<String> instructionsPT,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCustomExercise(String id) async {}

  @override
  Future<CatalogMediaItem> uploadExerciseMedia({
    required String exerciseId,
    required String filename,
    required String mimeType,
    required String mediaType,
    required Uint8List bytes,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<SignedMediaResponse> getSignedMediaUrl(String exerciseId, String mediaId) {
    throw UnimplementedError();
  }
}

class _FakeExecutionService implements ExecutionService {
  bool simulateOffline = false;
  final List<String> sentIdempotencyKeys = [];

  @override
  Future<StudentTodayData> getToday() async {
    return const StudentTodayData(
      studentId: 'stu-1',
      todayWeekday: 1,
      weeklyCompletedCount: 3,
      suggestedWorkout: TodaySuggestion(
        assignmentId: 'asgn-1',
        assignmentTitle: 'Hipertrofia Base AB',
        goal: 'Hipertrofia',
        versionNumber: 1,
        sessionId: 'sess-a',
        sessionTitle: 'Treino A do Dia',
        dayOfWeek: 1,
        exactDayMatch: true,
        exercises: [
          TodayExerciseSummary(
            id: 'ex-item-1',
            name: 'Supino Reto com Barra',
            sets: 3,
            reps: '10',
            restSeconds: 60,
          ),
        ],
      ),
      activeAssignments: [
        TodayAssignmentSummary(
          id: 'asgn-1',
          templateTitle: 'Hipertrofia Base AB',
          goal: 'Hipertrofia',
          versionNumber: 1,
          sessionCount: 2,
          status: 'ACTIVE',
        ),
      ],
    );
  }

  @override
  Future<List<ExecutedSessionEntry>> listExecutions({
    String? studentId,
    int limit = 30,
  }) async {
    return const [
      ExecutedSessionEntry(
        id: 'exec-1',
        assignmentId: 'asgn-1',
        assignmentTitle: 'Hipertrofia Base AB',
        versionNumber: 1,
        clientIdempotencyKey: 'exec-key-hist-1',
        sessionTitle: 'Treino A do Dia',
        dayIndex: 1,
        startedAt: '2026-04-01T10:00:00Z',
        finishedAt: '2026-04-01T10:45:00Z',
        rpe: 8,
        totalVolumeKg: 1200,
        completedSetsCount: 3,
        feedback: WorkoutFeedbackEntry(
          id: 'fb-1',
          difficultyRating: 4,
          comment: 'Ótimo treino',
        ),
      ),
    ];
  }

  @override
  Future<RecordExecutionResult> recordExecution(
    RecordExecutionRequest req,
  ) async {
    sentIdempotencyKeys.add(req.clientIdempotencyKey);
    if (simulateOffline) {
      throw DioException.connectionError(
        requestOptions: RequestOptions(path: '/student/executions'),
        reason: 'offline',
      );
    }
    return RecordExecutionResult(
      idempotentReplay: sentIdempotencyKeys.length > 1,
      execution: ExecutedSessionEntry(
        id: 'exec-new',
        assignmentId: req.assignmentId,
        assignmentTitle: 'Hipertrofia Base AB',
        versionNumber: 1,
        clientIdempotencyKey: req.clientIdempotencyKey,
        sessionTitle: req.sessionTitle,
        dayIndex: req.dayIndex,
        startedAt: req.startedAt.toIso8601String(),
        finishedAt: req.finishedAt.toIso8601String(),
        rpe: req.rpe,
        totalVolumeKg: 600,
        completedSetsCount: 2,
      ),
    );
  }

  @override
  Future<WorkoutFeedbackEntry> submitFeedback(
    String executionId, {
    required int difficultyRating,
    required String comment,
  }) async {
    return WorkoutFeedbackEntry(
      id: 'fb-updated',
      difficultyRating: difficultyRating,
      comment: comment,
    );
  }
}

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: FitBrotherApp()));
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Esqueci minha senha'), findsOneWidget);
    expect(find.text('Ativar convite'), findsOneWidget);
  });

  testWidgets('Redirects unauthenticated access to /login', (WidgetTester tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FitBrotherApp(),
      ),
    );

    container.read(appRouterProvider).go('/dashboard');
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('Allows unauthenticated access to /forgot-password and /activate', (WidgetTester tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FitBrotherApp(),
      ),
    );

    container.read(appRouterProvider).go('/forgot-password');
    await tester.pumpAndSettle();
    expect(find.byType(PasswordResetScreen), findsOneWidget);

    container.read(appRouterProvider).go('/activate?token=abc-123');
    await tester.pumpAndSettle();
    expect(find.byType(InviteAcceptScreen), findsOneWidget);
    expect(find.text('abc-123'), findsOneWidget);
  });

  testWidgets('CreateStudentScreen does not require CPF (ADR-006)', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: CreateStudentScreen()),
      ),
    );

    expect(find.text('Enviar Convite'), findsOneWidget);
    expect(find.text('Cadastro Direto'), findsOneWidget);
    expect(find.textContaining('CPF (somente números)'), findsNothing);
  });

  testWidgets('ExerciseCatalogScreen displays PT-BR catalog, filters, and Trainer FAB', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'TRAINER')),
          ),
          catalogServiceProvider.overrideWithValue(_FakeCatalogService()),
        ],
        child: const MaterialApp(home: ExerciseCatalogScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Biblioteca de Exercícios'), findsOneWidget);
    expect(find.text('Supino Reto com Barra'), findsOneWidget);
    expect(find.text('Crucifixo Customizado do Studio'), findsOneWidget);
    expect(find.text('Novo Exercício'), findsOneWidget);

    await tester.tap(find.text('Meus Customizados'));
    await tester.pumpAndSettle();

    expect(find.text('Supino Reto com Barra'), findsNothing);
    expect(find.text('Crucifixo Customizado do Studio'), findsOneWidget);
  });

  testWidgets('ExerciseCatalogScreen hides creation FAB for Student role', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'STUDENT')),
          ),
          catalogServiceProvider.overrideWithValue(_FakeCatalogService()),
        ],
        child: const MaterialApp(home: ExerciseCatalogScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Supino Reto com Barra'), findsOneWidget);
    expect(find.text('Novo Exercício'), findsNothing);
  });

  testWidgets('WorkoutTemplatesScreen displays templates, clone action, and assignments tab', (WidgetTester tester) async {
    final fakeBuilder = _FakeWorkoutBuilderService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'TRAINER')),
          ),
          workoutBuilderServiceProvider.overrideWithValue(fakeBuilder),
        ],
        child: const MaterialApp(home: WorkoutTemplatesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Workout Builder'), findsOneWidget);
    expect(find.text('Hipertrofia Base AB'), findsOneWidget);
    expect(find.text('Versão v1'), findsOneWidget);

    await tester.tap(find.text('Clonar'));
    await tester.pumpAndSettle();
    expect(fakeBuilder.clonedCalled, isTrue);

    await tester.tap(find.text('Atribuições'));
    await tester.pumpAndSettle();
    expect(find.textContaining('João Silva'), findsOneWidget);
  });

  testWidgets('PlanDetailScreen triggers signed media dialog when hasVideo is true even with empty videoUrl', (WidgetTester tester) async {
    final fakeBuilder = _FakeWorkoutBuilderService();
    const fakeDetails = PlanDetails(
      plan: WorkoutPlanSummary(
        id: 'plan-1',
        title: 'Plano Hipertrofia',
        studentId: 'stu-1',
        description: 'Treino completo',
        isActive: true,
      ),
      sessions: [
        SessionDetails(
          id: 'sess-1',
          title: 'Treino A',
          dayOfWeek: 1,
          notes: '',
          exercises: [
            ExerciseSummary(
              id: 'ex-legacy-1',
              name: 'Supino Reto',
              sets: 4,
              reps: '8-10',
              restSeconds: 90,
              notes: '',
              videoUrl: '',
              hasVideo: true,
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'STUDENT')),
          ),
          workoutBuilderServiceProvider.overrideWithValue(fakeBuilder),
          planDetailsProvider('plan-1').overrideWith((ref) async => fakeDetails),
        ],
        child: const MaterialApp(home: PlanDetailScreen(planId: 'plan-1')),
      ),
    );
    await tester.pumpAndSettle();

    final playButton = find.byIcon(Icons.play_circle_fill);
    expect(playButton, findsOneWidget);

    await tester.tap(playButton);
    await tester.pumpAndSettle();

    expect(fakeBuilder.lastLegacyExerciseId, equals('ex-legacy-1'));
    expect(find.text('URL assinada de vídeo gerada com segurança'), findsOneWidget);
    expect(find.text('https://storage.fitbrother.test/videos/signed-demo.mp4'), findsOneWidget);
  });

  testWidgets('StudentShellScreen renders 5 mobile-first tabs and today workout CTA', (WidgetTester tester) async {
    final fakeExec = _FakeExecutionService();
    final fakeBuilder = _FakeWorkoutBuilderService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'STUDENT')),
          ),
          executionServiceProvider.overrideWithValue(fakeExec),
          pendingExecutionStoreProvider.overrideWithValue(InMemoryPendingExecutionStore()),
          workoutBuilderServiceProvider.overrideWithValue(fakeBuilder),
          workoutPlansProvider.overrideWith((ref) async => const []),
          catalogServiceProvider.overrideWithValue(_FakeCatalogService()),
        ],
        child: const MaterialApp(home: StudentShellScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hoje'), findsOneWidget);
    expect(find.text('Treinos'), findsOneWidget);
    expect(find.text('Histórico'), findsOneWidget);
    expect(find.text('Biblioteca'), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
    expect(find.text('Treino A do Dia'), findsOneWidget);
    expect(find.text('Iniciar Treino'), findsOneWidget);

    await tester.tap(find.text('Histórico'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1200 kg'), findsOneWidget);
  });

  testWidgets('WorkoutExecutionScreen starts rest timer on set check and preserves idempotency key on offline retry', (WidgetTester tester) async {
    final fakeExec = _FakeExecutionService()..simulateOffline = true;
    final fakeBuilder = _FakeWorkoutBuilderService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'STUDENT')),
          ),
          executionServiceProvider.overrideWithValue(fakeExec),
          pendingExecutionStoreProvider.overrideWithValue(InMemoryPendingExecutionStore()),
          workoutBuilderServiceProvider.overrideWithValue(fakeBuilder),
        ],
        child: const MaterialApp(
          home: WorkoutExecutionScreen(assignmentId: 'asgn-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cronômetro de Descanso'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);

    await tester.tap(find.text('Concluir').first);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:43'), findsOneWidget);

    final finishBtn = find.byKey(const Key('finish_workout_button'));
    await tester.scrollUntilVisible(
      finishBtn,
      300.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(finishBtn);
    await tester.pumpAndSettle();

    expect(fakeExec.sentIdempotencyKeys, hasLength(1));
    final firstKey = fakeExec.sentIdempotencyKeys.first;

    fakeExec.simulateOffline = false;
    final retryBtn = find.text('Reenviar Agora');
    await tester.scrollUntilVisible(
      retryBtn,
      -300.0,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Treino salvo na fila offline'), findsOneWidget);
    await tester.tap(retryBtn);
    await tester.pumpAndSettle();

    expect(fakeExec.sentIdempotencyKeys, hasLength(2));
    expect(fakeExec.sentIdempotencyKeys[1], equals(firstKey));
  });

  testWidgets('StudentEvolutionScreen displays non-diagnostic disclaimer, PRs, and creates flexible partial assessment', (WidgetTester tester) async {
    final fakeAssess = _FakeAssessmentService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'STUDENT')),
          ),
          assessmentServiceProvider.overrideWithValue(fakeAssess),
        ],
        child: const MaterialApp(
          home: StudentEvolutionScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('não constituem diagnóstico clínico'),
      findsOneWidget,
    );
    expect(find.text('Evolução de Peso'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Supino Reto'),
      300.0,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Supino Reto'), findsOneWidget);
    expect(find.textContaining('80.0 kg × 6 reps'), findsOneWidget);

    await tester.tap(find.byKey(const Key('new_assessment_fab')));
    await tester.pumpAndSettle();

    final waistField = find.byKey(const Key('assess_site_waist_input'));
    await tester.ensureVisible(waistField);
    await tester.enterText(waistField, '83.5');
    await tester.tap(find.byKey(const Key('save_assessment_button')));
    await tester.pumpAndSettle();

    expect(fakeAssess.createdCount, equals(1));
    expect(fakeAssess.lastCreatedMeasurements, hasLength(1));
    expect(fakeAssess.lastCreatedMeasurements.first.site, equals('waist'));
    expect(fakeAssess.lastCreatedWeight, isNull);
  });

  testWidgets('Trainer DashboardScreen displays operational KPIs and recent feedbacks', (WidgetTester tester) async {
    final fakeAssess = _FakeAssessmentService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(const AuthState(isLoggedIn: true, role: 'TRAINER')),
          ),
          assessmentServiceProvider.overrideWithValue(fakeAssess),
          studentsProvider.overrideWith((ref) async => const []),
        ],
        child: const MaterialApp(
          home: DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Painel do Personal Trainer'), findsOneWidget);
    expect(find.text('Alunos Ativos (14d)'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Sem Treino Ativo'), findsOneWidget);
    expect(find.textContaining('Treino pesado e ótimo!'), findsOneWidget);
    expect(find.text('João Silva'), findsOneWidget);
  });
}

class _FakeAssessmentService implements AssessmentService {
  int createdCount = 0;
  double? lastCreatedWeight;
  List<BodyMeasurementItem> lastCreatedMeasurements = const [];

  @override
  Future<TrainerDashboardKPIs> getTrainerDashboard() async {
    return const TrainerDashboardKPIs(
      totalStudents: 2,
      activeStudents14d: 1,
      inactiveStudents14d: 1,
      studentsWithoutWorkout: 1,
      adherencePct7d: 50,
      executionsLast7d: 3,
      pendingAssessmentsCount: 1,
      expiringWorkoutsCount: 0,
      students: [
        StudentOperationalStatus(
          studentId: 'stu-1',
          fullName: 'João Silva',
          email: 'joao@fit.test',
          hasActiveWorkout: true,
          activeWorkouts: 1,
          latestWeightKg: 79.4,
          isActive14d: true,
          assessmentPending: false,
        ),
        StudentOperationalStatus(
          studentId: 'stu-2',
          fullName: 'Maria Souza',
          email: 'maria@fit.test',
          hasActiveWorkout: false,
          activeWorkouts: 0,
          isActive14d: false,
          assessmentPending: true,
        ),
      ],
      recentFeedbacks: [
        RecentFeedbackItem(
          executionId: 'exec-1',
          studentId: 'stu-1',
          studentName: 'João Silva',
          sessionTitle: 'Treino A',
          difficultyRating: 4,
          comment: 'Treino pesado e ótimo!',
        ),
      ],
    );
  }

  @override
  Future<StudentEvolutionData> getStudentEvolution({String? studentId}) async {
    return const StudentEvolutionData(
      studentId: 'stu-1',
      disclaimer:
          'Indicadores exclusivamente informativos para acompanhamento físico; não constituem diagnóstico clínico.',
      summary: StudentEvolutionSummary(
        latestWeightKg: 79.4,
        weightDeltaKg: -1.1,
        latestBMI: 24.5,
        latestBodyFatPct: 15.8,
        totalAssessments: 1,
        sessionsLast8Weeks: 6,
        totalVolumeLast8Weeks: 9800,
      ),
      weightSeries: [
        WeightSeriesPoint(date: '2026-11-01', weightKg: 80.5),
        WeightSeriesPoint(date: '2026-11-28', weightKg: 79.4),
      ],
      measurementSeries: [
        MeasurementSiteSeries(
          site: 'waist',
          labelPT: 'Cintura',
          points: [
            MeasurementPoint(date: '2026-11-01', valueCm: 86.0),
            MeasurementPoint(date: '2026-11-28', valueCm: 84.5),
          ],
        ),
      ],
      weeklyActivity: [
        WeeklyEvolutionPoint(
          weekStart: '2026-11-23',
          sessionsCount: 3,
          totalVolumeKg: 4200,
          totalSets: 24,
        ),
      ],
      personalRecords: [
        ExercisePR(
          exerciseName: 'Supino Reto',
          maxLoadKg: 80,
          repsAtMaxLoad: 6,
          maxSetVolumeKg: 600,
        ),
      ],
      assessments: [
        AssessmentItem(
          id: 'ass-1',
          studentId: 'stu-1',
          assessedOn: '2026-11-28',
          method: 'TAPE_MEASURE',
          weightKg: 79.4,
          bmi: 24.5,
          measurements: [
            BodyMeasurementItem(
              id: 'm-1',
              site: 'waist',
              labelPT: 'Cintura',
              valueCm: 84.5,
            ),
          ],
        ),
      ],
    );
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
    createdCount++;
    lastCreatedWeight = weightKg;
    lastCreatedMeasurements = measurements;
    return AssessmentItem(
      id: 'ass-new',
      studentId: studentId ?? 'stu-1',
      assessedOn: '2026-11-29',
      method: method,
      weightKg: weightKg,
      heightCm: heightCm,
      bodyFatPct: bodyFatPct,
      leanMassKg: leanMassKg,
      notes: notes,
      measurements: measurements,
    );
  }

  @override
  Future<void> deleteAssessment(String assessmentId) async {}

  @override
  Future<void> recordWeight({String? studentId, required double weightKg}) async {}
}
