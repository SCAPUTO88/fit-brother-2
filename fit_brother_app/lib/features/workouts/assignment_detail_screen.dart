import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import 'workout_media_dialog.dart';
import 'workouts_provider.dart';

class AssignmentDetailScreen extends ConsumerWidget {
  final String assignmentId;

  const AssignmentDetailScreen({super.key, required this.assignmentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isStudent =
        ref.watch(authProvider.select((s) => s.role)) == 'STUDENT';
    final detailAsync =
        ref.watch(workoutAssignmentDetailProvider(assignmentId));
    final colors = context.fitColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Treino Publicado'),
        actions: const [ThemeModeToggleButton()],
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, color: colors.danger, size: 48),
              const SizedBox(height: 12),
              Text(
                'Erro ao carregar treino: $err',
                style: TextStyle(color: colors.danger),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () =>
                    ref.invalidate(workoutAssignmentDetailProvider(assignmentId)),
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
        data: (detail) {
          final a = detail.summary;
          const days = [
            'Domingo',
            'Segunda-feira',
            'Terça-feira',
            'Quarta-feira',
            'Quinta-feira',
            'Sexta-feira',
            'Sábado',
          ];

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                a.templateTitle,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: colors.textPrimary,
                                ),
                              ),
                              Chip(
                                label: Text(
                                    'Versão v${a.versionNumber} (Imutável)'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (a.goal.isNotEmpty) Text('Objetivo: ${a.goal}'),
                          if (a.studentName.isNotEmpty)
                            Text('Aluno: ${a.studentName}'),
                          if (a.notes.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              a.notes,
                              style: TextStyle(color: colors.textSecondary),
                            ),
                          ],
                          if (isStudent && a.status == 'ACTIVE') ...[
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              height: 46,
                              child: ElevatedButton.icon(
                                onPressed: () => context
                                    .push('/workout-assignments/${a.id}/execute'),
                                icon: const Icon(Icons.play_arrow),
                                label: const Text(
                                  'Iniciar Treino',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...detail.sessions.map((sess) {
                    final dayLabel = (sess.dayOfWeek >= 0 && sess.dayOfWeek < 7)
                        ? days[sess.dayOfWeek]
                        : 'Dia Livre';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Card(
                        child: ExpansionTile(
                          initiallyExpanded: true,
                          title: Text(
                            '${sess.title} — $dayLabel',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          children: [
                            if (sess.exercises.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('Nenhum exercício nesta sessão.'),
                              )
                            else
                              ...sess.exercises.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final ex = entry.value;
                                final canShowDemo = ex.hasMedia ||
                                    (ex.catalogExerciseId != null &&
                                        ex.catalogExerciseId!.isNotEmpty) ||
                                    (ex.legacyExerciseId != null &&
                                        ex.legacyExerciseId!.isNotEmpty);
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: colors.accent,
                                    foregroundColor: colors.onAccent,
                                    child: Text(
                                      '${idx + 1}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  title: Text(ex.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    '${ex.sets} séries x ${ex.reps} rep. • ${ex.restSeconds}s recup.${ex.notes.isNotEmpty ? '\n${ex.notes}' : ''}',
                                    style:
                                        TextStyle(color: colors.textSecondary),
                                  ),
                                  trailing: canShowDemo
                                      ? IconButton(
                                          icon: Icon(
                                            Icons.play_circle_fill,
                                            color: colors.accentText,
                                          ),
                                          tooltip: 'Ver demonstração',
                                          onPressed: () =>
                                              showExerciseMediaDialog(
                                            context: context,
                                            ref: ref,
                                            exerciseName: ex.name,
                                            legacyExerciseId:
                                                ex.legacyExerciseId,
                                            catalogExerciseId:
                                                ex.catalogExerciseId,
                                            mediaId: ex.mediaId,
                                          ),
                                        )
                                      : null,
                                );
                              }),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
