import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import 'workouts_provider.dart';

class WorkoutPlansScreen extends ConsumerWidget {
  final bool embedded;

  const WorkoutPlansScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final isStudent = authState.role == 'STUDENT';
    final plansAsync = ref.watch(workoutPlansProvider);
    final assignmentsAsync = ref.watch(workoutAssignmentsProvider);
    final colors = context.fitColors;

    final body = RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(workoutAssignmentsProvider);
        ref.invalidate(workoutPlansProvider);
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Treinos Publicados (Versões)',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              assignmentsAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(
                          'Erro ao carregar atribuições: $err',
                          style: TextStyle(color: colors.danger),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(workoutAssignmentsProvider),
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (assignments) {
                  if (assignments.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Nenhum treino versionado atribuído ainda.',
                          style: TextStyle(color: colors.textSecondary),
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: assignments.map((a) {
                      final active = a.status == 'ACTIVE';
                      final badgeColor =
                          active ? colors.accentText : colors.textSecondary;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            leading: CircleAvatar(
                              backgroundColor:
                                  badgeColor.withValues(alpha: 0.14),
                              child: Text(
                                'v${a.versionNumber}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                            title: Text(
                              a.templateTitle,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              [
                                if (a.goal.isNotEmpty) a.goal,
                                '${a.sessionCount} sessões',
                                a.status,
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            trailing: isStudent && active
                                ? IconButton(
                                    tooltip: 'Executar treino',
                                    icon: Icon(
                                      Icons.play_circle_fill,
                                      color: colors.accentText,
                                    ),
                                    onPressed: () => context.push(
                                        '/workout-assignments/${a.id}/execute'),
                                  )
                                : Icon(Icons.chevron_right,
                                    color: colors.textSecondary),
                            onTap: () =>
                                context.push('/workout-assignments/${a.id}'),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 24),
              Text(
                'Planos Legados',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              plansAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error_outline, color: colors.danger, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        'Erro ao carregar planos:\n$err',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.danger),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const Text('Tentar novamente'),
                        onPressed: () => ref.invalidate(workoutPlansProvider),
                      ),
                    ],
                  ),
                ),
                data: (plans) => plans.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.assignment_outlined,
                                  size: 56, color: colors.textSecondary),
                              const SizedBox(height: 12),
                              Text(
                                'Nenhum plano legado cadastrado.',
                                style: TextStyle(color: colors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Column(
                        children: plans.map((p) {
                          final badgeColor = p.isActive
                              ? colors.success
                              : colors.textSecondary;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 8),
                                leading: CircleAvatar(
                                  backgroundColor:
                                      badgeColor.withValues(alpha: 0.14),
                                  child: Icon(Icons.assignment,
                                      color: badgeColor),
                                ),
                                title: Text(p.title,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                subtitle: p.description.isNotEmpty
                                    ? Text(
                                        p.description,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: colors.textSecondary),
                                      )
                                    : null,
                                trailing: Icon(Icons.chevron_right,
                                    color: colors.textSecondary),
                                onTap: () {
                                  context.push('/workouts/${p.id}');
                                },
                              ),
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );

    if (embedded) return body;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Planos de Treino'),
        actions: [
          if (!isStudent)
            TextButton.icon(
              onPressed: () => context.push('/workout-builder'),
              icon: const Icon(Icons.layers_outlined),
              label: const Text('Workout Builder'),
            ),
          const ThemeModeToggleButton(),
        ],
      ),
      body: body,
      floatingActionButton: isStudent
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/workouts/create'),
              icon: const Icon(Icons.add),
              label: const Text('Novo Plano'),
            ),
    );
  }
}
