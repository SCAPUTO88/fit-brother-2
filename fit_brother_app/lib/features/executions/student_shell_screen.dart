import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text(
          _titles[_currentIndex],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        actions: [
          if (pendingCount > 0)
            IconButton(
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
            ),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: const [
          _StudentTodayTab(),
          WorkoutPlansScreen(embedded: true),
          StudentHistoryScreen(embedded: true),
          ExerciseCatalogScreen(embedded: true),
          _StudentProfileTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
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
}

class _StudentTodayTab extends ConsumerWidget {
  const _StudentTodayTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayAsync = ref.watch(studentTodayProvider);
    final pending = ref.watch(pendingExecutionsProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(studentTodayProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (pending.isNotEmpty) ...[
            Card(
              elevation: 0,
              color: Colors.orange.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.orange.shade300),
              ),
              child: ListTile(
                leading: const Icon(Icons.cloud_off, color: Colors.orange),
                title: Text(
                  '${pending.length} execução(ões) offline aguardando envio',
                ),
                trailing: TextButton(
                  onPressed: () =>
                      ref.read(pendingExecutionsProvider.notifier).syncPending(),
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
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Erro ao carregar treino de hoje: $err',
                      style: const TextStyle(color: Colors.red),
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
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFFE4E9EF)),
                    ),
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
                              const Text(
                                'Resumo da Semana',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.black54,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${today.weeklyCompletedCount} treino(s) concluído(s)',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          Chip(
                            label: Text(
                              '${today.activeAssignments.length} ficha(s) ativa(s)',
                            ),
                            backgroundColor: Colors.blue.withValues(alpha: 0.1),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (suggestion == null)
                    const Card(
                      elevation: 0,
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(Icons.fitness_center, size: 48, color: Colors.grey),
                            SizedBox(height: 10),
                            Text(
                              'Nenhum treino ativo atribuído no momento.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Peça ao seu personal trainer para publicar uma ficha para você.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFFD5E3F7)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Chip(
                                  label: Text(
                                    suggestion.exactDayMatch
                                        ? 'Recomendado para hoje'
                                        : 'Próxima sessão sugerida',
                                  ),
                                  backgroundColor:
                                      Colors.green.withValues(alpha: 0.12),
                                ),
                                Chip(
                                  label: Text('v${suggestion.versionNumber}'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              suggestion.sessionTitle,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${suggestion.assignmentTitle}'
                              '${suggestion.goal.isNotEmpty ? ' • ${suggestion.goal}' : ''}',
                              style: const TextStyle(color: Colors.black54),
                            ),
                            const SizedBox(height: 12),
                            ...suggestion.exercises.take(4).map(
                                  (ex) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      '• ${ex.name} (${ex.sets} × ${ex.reps})',
                                    ),
                                  ),
                                ),
                            if (suggestion.exercises.length > 4)
                              Text(
                                '+ ${suggestion.exercises.length - 4} exercício(s)',
                                style: const TextStyle(color: Colors.black54),
                              ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton.icon(
                                key: const Key('start_today_workout_button'),
                                onPressed: () => context.push(
                                  '/workout-assignments/${suggestion.assignmentId}/execute?sessionId=${suggestion.sessionId}',
                                ),
                                icon: const Icon(Icons.play_arrow),
                                label: const Text(
                                  'Iniciar Treino',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFFE4E9EF)),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.show_chart, color: Colors.teal),
                      title: const Text(
                        'Minha Evolução & Avaliações',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Peso, medidas, volume semanal e recordes pessoais',
                      ),
                      trailing: const Icon(Icons.chevron_right),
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          elevation: 0,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.blue,
              child: Icon(Icons.person, color: Colors.white),
            ),
            title: Text(
              'Conta do Aluno',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('Perfil ativo no Fit Brother'),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.show_chart, color: Colors.teal),
                title: const Text('Avaliações e Evolução'),
                subtitle: const Text('Peso, medidas, gráficos e PRs'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/evolution'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacidade & LGPD'),
                subtitle: const Text('Consentimentos, exportação e exclusão'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/privacy'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.sync),
                title: const Text('Sincronizar treinos pendentes'),
                subtitle: Text(
                  pendingCount == 0
                      ? 'Nenhuma execução pendente offline'
                      : '$pendingCount execução(ões) aguardando envio',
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
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text(
                  'Sair da conta',
                  style: TextStyle(color: Colors.red),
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
