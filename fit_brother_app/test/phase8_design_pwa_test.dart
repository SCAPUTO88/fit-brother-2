import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fit_brother_app/core/api/web_cookie_stub.dart';
import 'package:fit_brother_app/core/theme/app_theme.dart';
import 'package:fit_brother_app/core/widgets/fit_brother_shells.dart';
import 'package:fit_brother_app/features/auth/auth_provider.dart';
import 'package:fit_brother_app/features/catalog/catalog_provider.dart';
import 'package:fit_brother_app/features/executions/executions_provider.dart';
import 'package:fit_brother_app/features/executions/student_shell_screen.dart';
import 'package:fit_brother_app/features/workouts/workouts_provider.dart';
import 'package:fit_brother_app/main.dart';

class _TestAuthNotifier extends AuthNotifier {
  final AuthState _initial;

  _TestAuthNotifier(this._initial);

  @override
  AuthState build() => _initial;
}

class _FakePhase8ExecutionService implements ExecutionService {
  @override
  Future<StudentTodayData> getToday() async {
    return const StudentTodayData(
      studentId: 'stu-1',
      todayWeekday: 1,
      weeklyCompletedCount: 2,
      suggestedWorkout: TodaySuggestion(
        assignmentId: 'asgn-1',
        assignmentTitle: 'Hipertrofia Fit Brother',
        goal: 'Hipertrofia',
        versionNumber: 1,
        sessionId: 'sess-a',
        sessionTitle: 'Treino A - Push',
        dayOfWeek: 1,
        exactDayMatch: true,
        exercises: [
          TodayExerciseSummary(
            id: 'ex-1',
            name: 'Supino Inclinado',
            sets: 4,
            reps: '10',
            restSeconds: 60,
          ),
        ],
      ),
      activeAssignments: [
        TodayAssignmentSummary(
          id: 'asgn-1',
          templateTitle: 'Hipertrofia Fit Brother',
          goal: 'Hipertrofia',
          versionNumber: 1,
          sessionCount: 3,
          status: 'ACTIVE',
        ),
      ],
    );
  }

  @override
  Future<List<ExecutedSessionEntry>> listExecutions({
    String? studentId,
    int limit = 30,
  }) async =>
      const [];

  @override
  Future<RecordExecutionResult> recordExecution(RecordExecutionRequest req) {
    throw UnimplementedError();
  }

  @override
  Future<WorkoutFeedbackEntry> submitFeedback(
    String executionId, {
    required int difficultyRating,
    required String comment,
  }) {
    throw UnimplementedError();
  }
}

class _FakePhase8WorkoutBuilderService implements WorkoutBuilderService {
  @override
  Future<List<WorkoutTemplateSummary>> listTemplates({
    bool includeArchived = false,
  }) async =>
      const [];

  @override
  Future<WorkoutTemplateDetail> getTemplate(String id) =>
      throw UnimplementedError();

  @override
  Future<WorkoutTemplateDetail> createTemplate({
    required String title,
    required String description,
    required String goal,
    required List<BuilderSessionItem> sessions,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkoutTemplateDetail> updateTemplate(
    String id, {
    required String title,
    required String description,
    required String goal,
    bool? isArchived,
    required List<BuilderSessionItem> sessions,
  }) =>
      throw UnimplementedError();

  @override
  Future<WorkoutTemplateDetail> cloneTemplate(String id, {String title = ''}) =>
      throw UnimplementedError();

  @override
  Future<WorkoutVersionSummary> publishVersion(String id) =>
      throw UnimplementedError();

  @override
  Future<WorkoutAssignmentDetail> assignTemplate(
    String templateId, {
    required String studentId,
    String? workoutVersionId,
    String notes = '',
  }) =>
      throw UnimplementedError();

  @override
  Future<List<WorkoutAssignmentSummary>> listAssignments({
    String? studentId,
  }) async =>
      const [];

  @override
  Future<WorkoutAssignmentDetail> getAssignment(String id) =>
      throw UnimplementedError();

  @override
  Future<void> updateAssignmentStatus(String id, String status) async {}

  @override
  Future<ResolvedExerciseMedia> resolveExerciseMedia({
    String? legacyExerciseId,
    String? catalogExerciseId,
    String? mediaId,
    String? fallbackVideoUrl,
  }) =>
      throw UnimplementedError();
}

class _FakePhase8CatalogService implements CatalogService {
  @override
  Future<CatalogFiltersData> fetchFilters() async => const CatalogFiltersData(
        muscleGroups: [],
        equipments: [],
        categories: [],
      );

  @override
  Future<CatalogSearchResult> searchExercises(CatalogSearchQuery q) async =>
      const CatalogSearchResult(items: [], total: 0);

  @override
  Future<CatalogExerciseDetail> getExercise(String id) =>
      throw UnimplementedError();

  @override
  Future<CatalogExerciseDetail> createCustomExercise({
    required String namePT,
    required String primaryMuscle,
    required List<String> secondaryMuscles,
    required String equipment,
    required String category,
    required String level,
    required List<String> instructionsPT,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteCustomExercise(String id) async {}

  @override
  Future<CatalogMediaItem> uploadExerciseMedia({
    required String exerciseId,
    required String filename,
    required String mimeType,
    required String mediaType,
    required Uint8List bytes,
  }) =>
      throw UnimplementedError();

  @override
  Future<SignedMediaResponse> getSignedMediaUrl(
    String exerciseId,
    String mediaId,
  ) =>
      throw UnimplementedError();
}

void _verifyTokensContrast(FitBrotherColors tokens, String modeLabel) {
  expect(
    wcagContrastRatio(tokens.textPrimary, tokens.background),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel textPrimary on background must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.textPrimary, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel textPrimary on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.textPrimary, tokens.surfaceElevated),
    greaterThanOrEqualTo(4.5),
    reason:
        '$modeLabel textPrimary on surfaceElevated must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.textSecondary, tokens.background),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel textSecondary on background must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.textSecondary, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel textSecondary on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.accentText, tokens.background),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel accentText on background must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.accentText, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel accentText on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.onAccent, tokens.accent),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel onAccent on accent must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.sidebarForeground, tokens.sidebarBackground),
    greaterThanOrEqualTo(4.5),
    reason:
        '$modeLabel sidebarForeground on sidebarBackground must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.accent, tokens.sidebarBackground),
    greaterThanOrEqualTo(3.0),
    reason: '$modeLabel accent on sidebarBackground must satisfy UI >= 3.0',
  );
  expect(
    wcagContrastRatio(tokens.success, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel success on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.warning, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel warning on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.danger, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel danger on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.info, tokens.surface),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel info on surface must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.onStatus, tokens.success),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel onStatus on success must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.onStatus, tokens.warning),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel onStatus on warning must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.onStatus, tokens.danger),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel onStatus on danger must satisfy WCAG AA >= 4.5',
  );
  expect(
    wcagContrastRatio(tokens.onStatus, tokens.info),
    greaterThanOrEqualTo(4.5),
    reason: '$modeLabel onStatus on info must satisfy WCAG AA >= 4.5',
  );
}

void main() {
  test('Fit Brother Dark & Light tokens satisfy WCAG 2.2 AA contrast ratios', () {
    _verifyTokensContrast(FitBrotherColors.dark, 'Dark');
    _verifyTokensContrast(FitBrotherColors.light, 'Light');
  });

  testWidgets('ThemeModeToggleButton switches Dark Mode <-> Light Mode live', (
    WidgetTester tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.dark);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const FitBrotherApp(),
      ),
    );
    await tester.pumpAndSettle();

    final materialAppDark =
        tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialAppDark.themeMode, ThemeMode.dark);

    await tester.tap(find.byKey(const Key('theme_toggle_button')));
    await tester.pumpAndSettle();

    expect(container.read(themeModeProvider), ThemeMode.light);
    final materialAppLight =
        tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialAppLight.themeMode, ThemeMode.light);
  });

  testWidgets(
      'TrainerScaffold adapts between desktop persistent sidebar and mobile drawer',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(
              const AuthState(isLoggedIn: true, role: 'TRAINER'),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: const TrainerScaffold(
            title: 'Painel Teste',
            activeRoute: '/dashboard',
            body: Center(child: Text('Conteúdo Trainer')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('trainer_desktop_sidebar')), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsNothing);

    // Resize to mobile viewport (< 900px)
    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('trainer_desktop_sidebar')), findsNothing);
    expect(find.byIcon(Icons.menu), findsOneWidget);
  });

  testWidgets(
      'StudentShellScreen switches between desktop NavigationRail and mobile NavigationBar',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            () => _TestAuthNotifier(
              const AuthState(isLoggedIn: true, role: 'STUDENT'),
            ),
          ),
          executionServiceProvider.overrideWithValue(
            _FakePhase8ExecutionService(),
          ),
          pendingExecutionStoreProvider.overrideWithValue(
            InMemoryPendingExecutionStore(),
          ),
          workoutBuilderServiceProvider.overrideWithValue(
            _FakePhase8WorkoutBuilderService(),
          ),
          workoutPlansProvider.overrideWith((ref) async => const []),
          catalogServiceProvider.overrideWithValue(_FakePhase8CatalogService()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: const StudentShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const Key('theme_toggle_button')), findsOneWidget);

    // Resize to mobile viewport (< 900px)
    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  test('PWA manifest, index.html, bootstrap, and sw.js enforce security & branding', () {
    final manifestRaw = File('web/manifest.json').readAsStringSync();
    final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
    expect(manifest['name'], equals('Fit Brother'));
    expect(manifest['short_name'], equals('Fit Brother'));
    expect(manifest['background_color'], equals('#0B0D10'));
    expect(manifest['theme_color'], equals('#A3E635'));
    expect(manifest['lang'], equals('pt-BR'));

    final indexHtml = File('web/index.html').readAsStringSync();
    expect(indexHtml, contains('lang="pt-BR"'));
    expect(indexHtml, contains('<title>Fit Brother</title>'));
    expect(indexHtml, contains('#0B0D10'));
    expect(indexHtml, contains('#A3E635'));
    expect(indexHtml, contains('flutter_bootstrap.js'));

    final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();
    expect(bootstrap, contains('{{flutter_js}}'));
    expect(bootstrap, contains('{{flutter_build_config}}'));
    expect(bootstrap, contains("register('./sw.js'"));
    expect(bootstrap, contains('_flutter.loader.load()'));
    expect(bootstrap, isNot(contains('serviceWorkerSettings')));

    final sw = File('web/sw.js').readAsStringSync();
    expect(sw, contains("request.method !== 'GET'"));
    expect(sw, contains('url.origin !== self.location.origin'));
    expect(sw, contains("request.headers.has('authorization')"));
    expect(sw, contains("request.headers.has('x-csrf-token')"));
    expect(sw, contains("request.headers.has('cookie')"));
    expect(sw, contains('v1|api|auth|storage'));
    expect(sw, contains('x-amz-signature'));
    expect(sw, contains('CLEAR_AUTH_CACHE'));
    expect(sw, contains("!response.headers.has('set-cookie')"));

    // Stub non-web deve executar limpeza sem lancar excecao.
    expect(() => clearServiceWorkerCaches(), returnsNormally);
  });
}
