import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import '../catalog/exercise_catalog_screen.dart';
import '../workouts/workout_plans_screen.dart';
import 'executions_provider.dart';
import 'student_history_screen.dart';

class StudentShellScreen extends ConsumerStatefulWidget {
  const StudentShellScreen({super.key});

  @override
  ConsumerState<StudentShellScreen> createState() => _StudentShellScreenState();
}

class _StudentShellScreenState extends ConsumerState<StudentShellScreen> {
  int _currentIndex = 0;

  static const _titles = [
    'Treino de Hoje',
    'Meus Treinos',
    'Histórico',
    'Biblioteca',
    'Meu Perfil',
  ];

  @override
  Widget build(BuildContext context) {
    final pendingCount = ref.watch(pendingExecutionsProvider).length;
    final colors = context.fitColors;

    final tabContent = IndexedStack(
      index: _currentIndex,
      children: const [
        _StudentTodayTab(),
        WorkoutPlansScreen(embedded: true),
        StudentHistoryScreen(embedded: true),
        ExerciseCatalogScreen(embedded: true),
        _StudentProfileTab(),
      ],
    );

    final syncAction = pendingCount > 0
        ? IconButton(
            tooltip: 'Sincronizar $pendingCount treino(s) pendente(s)',
            onPressed: () async {
              final synced = await ref
                  .read(pendingExecutionsProvider.notifier)
                  .syncPending();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      synced > 0
                          ? '$synced treino(s) sincronizado(s)!'
                          : 'Não foi possível sincronizar agora.',
                    ),
                  ),
                );
              }
            },
            icon: Badge(
              label: Text('$pendingCount'),
              child: const Icon(Icons.cloud_upload_outlined),
            ),
          )
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= kDesktopBreakpoint;

        if (!isDesktop) {
          return Scaffold(
            backgroundColor: colors.background,
            appBar: AppBar(
              title: Text(_titles[_currentIndex]),
              actions: [
                if (syncAction != null) syncAction,
                const ThemeModeToggleButton(),
              ],
            ),
            body: tabContent,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (idx) =>
                  setState(() => _currentIndex = idx),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.today_outlined),
                  selectedIcon: Icon(Icons.today),
                  label: 'Hoje',
                ),
                NavigationDestination(
                  icon: Icon(Icons.fitness_center_outlined),
                  selectedIcon: Icon(Icons.fitness_center),
                  label: 'Treinos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  selectedIcon: Icon(Icons.history),
                  label: 'Histórico',
                ),
                NavigationDestination(
                  icon: Icon(Icons.menu_book_outlined),
                  selectedIcon: Icon(Icons.menu_book),
                  label: 'Biblioteca',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Perfil',
                ),
              ],
            ),
          );
        }

        return Scaffold(
          key: const Key('student_desktop_scaffold'),
          backgroundColor: colors.background,
          body: Row(
            children: [
              NavigationRail(
                extended: constraints.maxWidth >= 1120,
                selectedIndex: _currentIndex,
                onDestinationSelected: (idx) =>
                    setState(() => _currentIndex = idx),
                leading: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                  child: FitBrotherBrandLogo(
                    compact: constraints.maxWidth < 1120,
                    lightOnDark: true,
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.today_outlined),
                    selectedIcon: Icon(Icons.today),
                    label: Text('Hoje'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.fitness_center_outlined),
                    selectedIcon: Icon(Icons.fitness_center),
                    label: Text('Treinos'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.history),
                    selectedIcon: Icon(Icons.history),
                    label: Text('Histórico'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    selectedIcon: Icon(Icons.menu_book),
                    label: Text('Biblioteca'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: Text('Perfil'),
                  ),
                ],
              ),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      height: 64,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        border: Border(
                          bottom: BorderSide(color: colors.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            _titles[_currentIndex],
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          if (syncAction != null) syncAction,
                          const ThemeModeToggleButton(),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: tabContent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StudentTodayTab extends ConsumerWidget {
  const _StudentTodayTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayAsync = ref.watch(studentTodayProvider);
    final pending = ref.watch(pendingExecutionsProvider);
    final colors = context.fitColors;

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(studentTodayProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (pending.isNotEmpty) ...[
            Card(
              color: colors.warning.withValues(alpha: 0.12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: colors.warning.withValues(alpha: 0.45)),
              ),
              child: ListTile(
                leading: Icon(Icons.cloud_off, color: colors.warning),
                title: Text(
                  '${pending.length} execução(ões) offline aguardando envio',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: TextButton(
                  onPressed: () => ref
                      .read(pendingExecutionsProvider.notifier)
                      .syncPending(),
                  child: const Text('Sincronizar'),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          todayAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Erro ao carregar treino de hoje: $err',
                      style: TextStyle(color: colors.danger),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(studentTodayProvider),
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            ),
            data: (today) {
              final suggestion = today.suggestedWorkout;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Resumo da Semana',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${today.weeklyCompletedCount} treino(s) concluído(s)',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: colors.border),
                            ),
                            child: Text(
                              '${today.activeAssignments.length} ficha(s) ativa(s)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: colors.accentText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (suggestion == null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.fitness_center,
                              size: 48,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Nenhum treino ativo atribuído no momento.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Peça ao seu personal trainer para publicar uma ficha para você.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: colors.accentText.withValues(alpha: 0.45),
                          width: 1.4,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.accent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    suggestion.exactDayMatch
                                        ? 'Recomendado para hoje'
                                        : 'Próxima sessão sugerida',
                                    style: TextStyle(
                                      color: colors.onAccent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Text(
                                    'v${suggestion.versionNumber}',
                                    style: TextStyle(
                                      color: colors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              suggestion.sessionTitle,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${suggestion.assignmentTitle}'
                              '${suggestion.goal.isNotEmpty ? ' • ${suggestion.goal}' : ''}',
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            const SizedBox(height: 14),
                            ...suggestion.exercises.take(4).map(
                                  (ex) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.bolt,
                                          size: 16,
                                          color: colors.accentText,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            '${ex.name} (${ex.sets} × ${ex.reps})',
                                            style: TextStyle(
                                              color: colors.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            if (suggestion.exercises.length > 4)
                              Text(
                                '+ ${suggestion.exercises.length - 4} exercício(s)',
                                style: TextStyle(color: colors.textSecondary),
                              ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton.icon(
                                key: const Key('start_today_workout_button'),
                                onPressed: () => context.push(
                                  '/workout-assignments/${suggestion.assignmentId}/execute?sessionId=${suggestion.sessionId}',
                                ),
                                icon: const Icon(Icons.play_arrow),
                                label: const Text(
                                  'Iniciar Treino',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: Icon(Icons.show_chart, color: colors.accentText),
                      title: Text(
                        'Minha Evolução & Avaliações',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'Peso, medidas, volume semanal e recordes pessoais',
                        style: TextStyle(color: colors.textSecondary),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: colors.textSecondary,
                      ),
                      onTap: () => context.push('/evolution'),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StudentProfileTab extends ConsumerWidget {
  const _StudentProfileTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingCount = ref.watch(pendingExecutionsProvider).length;
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final colors = context.fitColors;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: colors.accent,
              foregroundColor: colors.onAccent,
              child: const Icon(Icons.person),
            ),
            title: Text(
              'Conta do Aluno',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            subtitle: Text(
              'Perfil ativo no Fit Brother',
              style: TextStyle(color: colors.textSecondary),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: Icon(
                  isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  color: colors.accentText,
                ),
                title: const Text('Aparência Escura (Dark Mode)'),
                subtitle: Text(
                  isDark
                      ? 'Grafite + Verde-Lima ativo'
                      : 'Modo Claro de alto contraste ativo',
                  style: TextStyle(color: colors.textSecondary),
                ),
                value: isDark,
                onChanged: (_) =>
                    ref.read(themeModeProvider.notifier).toggle(),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.show_chart, color: colors.accentText),
                title: const Text('Avaliações e Evolução'),
                subtitle: Text(
                  'Peso, medidas, gráficos e PRs',
                  style: TextStyle(color: colors.textSecondary),
                ),
                trailing: Icon(
                  Icons.chevron_right,
                  color: colors.textSecondary,
                ),
                onTap: () => context.push('/evolution'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.privacy_tip_outlined,
                  color: colors.textSecondary,
                ),
                title: const Text('Privacidade & LGPD'),
                subtitle: Text(
                  'Consentimentos, exportação e exclusão',
                  style: TextStyle(color: colors.textSecondary),
                ),
                trailing: Icon(
                  Icons.chevron_right,
                  color: colors.textSecondary,
                ),
                onTap: () => context.push('/privacy'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.sync, color: colors.info),
                title: const Text('Sincronizar treinos pendentes'),
                subtitle: Text(
                  pendingCount == 0
                      ? 'Nenhuma execução pendente offline'
                      : '$pendingCount execução(ões) aguardando envio',
                  style: TextStyle(color: colors.textSecondary),
                ),
                onTap: () async {
                  final synced = await ref
                      .read(pendingExecutionsProvider.notifier)
                      .syncPending();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          synced > 0
                              ? '$synced execução(ões) sincronizada(s).'
                              : 'Fila sincronizada.',
                        ),
                      ),
                    );
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.logout, color: colors.danger),
                title: Text(
                  'Sair da conta',
                  style: TextStyle(
                    color: colors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () async {
                  await ref.read(authProvider.notifier).logout();
                  if (context.mounted) {
                    context.go('/login');
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
