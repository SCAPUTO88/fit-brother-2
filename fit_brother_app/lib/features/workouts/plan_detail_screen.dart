import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import 'workout_media_dialog.dart';
import 'workouts_provider.dart';

class PlanDetailScreen extends ConsumerWidget {
  final String planId;

  const PlanDetailScreen({super.key, required this.planId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(planDetailsProvider(planId));
    final colors = context.fitColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes do Plano'),
        actions: const [ThemeModeToggleButton()],
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: colors.danger,
              ),
              const SizedBox(height: 16),
              Text(
                'Erro ao carregar detalhes: $err',
                style: TextStyle(color: colors.danger),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.invalidate(planDetailsProvider(planId)),
                child: const Text('Tentar Novamente'),
              ),
            ],
          ),
        ),
        data: (details) {
          final plan = details.plan;
          final sessions = details.sessions;
          final statusColor = plan.isActive ? colors.success : colors.danger;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(planDetailsProvider(planId)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: ListView(
                  padding: const EdgeInsets.all(16.0),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan.title,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              plan.description,
                              style: TextStyle(
                                fontSize: 16,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: statusColor.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Text(
                                    plan.isActive ? 'Ativo' : 'Inativo',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Sessões de Treino',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            context.push('/workouts/$planId/sessions/create');
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Nova Sessão'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (sessions.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Text(
                            'Nenhuma sessão cadastrada neste plano.',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ),
                      )
                    else
                      ...sessions.map((s) => _buildSessionCard(context, ref, s)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSessionCard(
    BuildContext context,
    WidgetRef ref,
    SessionDetails session,
  ) {
    final colors = context.fitColors;
    const days = [
      'Domingo',
      'Segunda-feira',
      'Terça-feira',
      'Quarta-feira',
      'Quinta-feira',
      'Sexta-feira',
      'Sábado',
    ];
    final dayStr = (session.dayOfWeek >= 0 && session.dayOfWeek < 7)
        ? days[session.dayOfWeek]
        : 'Dia Livre';

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: true,
            title: Text(
              '${session.title} - $dayStr',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: session.notes.isNotEmpty
                ? Text(
                    session.notes,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: colors.textSecondary),
                  )
                : null,
            children: [
              const Divider(),
              if (session.exercises.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    'Nenhum exercício cadastrado.',
                    style: TextStyle(color: colors.textSecondary),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: session.exercises.length,
                  separatorBuilder: (_, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final ex = session.exercises[index];
                    final canPlayMedia = ex.hasVideo ||
                        (ex.catalogExerciseId != null &&
                            ex.catalogExerciseId!.isNotEmpty) ||
                        ex.videoUrl.isNotEmpty;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: colors.accent,
                        foregroundColor: colors.onAccent,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      title: Text(
                        ex.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${ex.sets} séries x ${ex.reps} rep. • ${ex.restSeconds}s recup.',
                        style: TextStyle(color: colors.textSecondary),
                      ),
                      trailing: canPlayMedia
                          ? IconButton(
                              icon: Icon(
                                Icons.play_circle_fill,
                                color: colors.accentText,
                              ),
                              tooltip: 'Ver demonstração',
                              onPressed: () => showExerciseMediaDialog(
                                context: context,
                                ref: ref,
                                exerciseName: ex.name,
                                legacyExerciseId: ex.id,
                                catalogExerciseId: ex.catalogExerciseId,
                                fallbackVideoUrl: ex.videoUrl,
                              ),
                            )
                          : null,
                    );
                  },
                ),
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: TextButton.icon(
                  onPressed: () {
                    context.push(
                      '/workouts/$planId/sessions/${session.id}/exercises/create',
                    );
                  },
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Adicionar Exercício'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
