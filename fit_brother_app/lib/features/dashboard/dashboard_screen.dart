import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../assessments/assessments_provider.dart';
import '../auth/auth_provider.dart';
import '../executions/student_shell_screen.dart';
import '../students/students_provider.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final isStudent = authState.role == 'STUDENT';
    if (isStudent) {
      return const StudentShellScreen();
    }

    return TrainerScaffold(
      title: 'Fit Brother',
      activeRoute: '/dashboard',
      body: _buildTrainerHome(context, ref),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/students/create'),
        icon: const Icon(Icons.person_add),
        label: const Text('Novo Aluno'),
      ),
    );
  }

  Widget _buildTrainerHome(BuildContext context, WidgetRef ref) {
    final studentsAsync = ref.watch(studentsProvider);
    final opDashAsync = ref.watch(trainerDashboardProvider);
    final colors = context.fitColors;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(trainerDashboardProvider);
        ref.invalidate(studentsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Painel do Personal Trainer',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: colors.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Visão operacional de adesão, treinos e avaliações físicas',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => context.push('/workout-builder'),
                    icon: const Icon(Icons.layers),
                    label: const Text('Workout Builder'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/catalog'),
                    icon: const Icon(Icons.menu_book),
                    label: const Text('Biblioteca de Exercícios'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          opDashAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (kpi) => _buildOperationalOverview(context, kpi),
          ),
          const SizedBox(height: 24),
          Text(
            'Meus Alunos',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          opDashAsync.when(
            loading: () => studentsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => _buildStudentsError(context, ref, err),
              data: (students) => _buildBasicStudentsList(context, students),
            ),
            error: (_, _) => studentsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => _buildStudentsError(context, ref, err),
              data: (students) => _buildBasicStudentsList(context, students),
            ),
            data: (kpi) {
              if (kpi.students.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 36,
                      horizontal: 20,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.people_outline,
                          size: 56,
                          color: colors.textSecondary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Nenhum aluno cadastrado ainda.',
                          style: TextStyle(color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Column(
                children: kpi.students.map((st) {
                  final encodedName = Uri.encodeComponent(st.fullName);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: colors.accent,
                                foregroundColor: colors.onAccent,
                                child: Text(
                                  st.fullName.isNotEmpty
                                      ? st.fullName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      st.fullName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      st.email,
                                      style: TextStyle(
                                        color: colors.textSecondary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Avaliações e Evolução',
                                icon: Icon(
                                  Icons.show_chart,
                                  color: colors.accentText,
                                ),
                                onPressed: () => context.push(
                                  '/students/${st.studentId}/evolution?name=$encodedName',
                                ),
                              ),
                              IconButton(
                                tooltip: 'Planos de Treino',
                                icon: Icon(
                                  Icons.chevron_right,
                                  color: colors.textSecondary,
                                ),
                                onPressed: () => context.push('/workouts'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _StatusChip(
                                label: st.isActive14d
                                    ? 'Ativo (14d)'
                                    : 'Inativo (14d)',
                                color: st.isActive14d
                                    ? colors.success
                                    : colors.warning,
                              ),
                              if (!st.hasActiveWorkout)
                                _StatusChip(
                                  label: 'Sem treino ativo',
                                  color: colors.danger,
                                )
                              else
                                _StatusChip(
                                  label: '${st.activeWorkouts} treino(s)',
                                  color: colors.accentText,
                                ),
                              if (st.assessmentPending)
                                _StatusChip(
                                  label: 'Avaliação pendente',
                                  color: colors.warning,
                                ),
                              if (st.latestWeightKg != null)
                                _StatusChip(
                                  label:
                                      '${st.latestWeightKg!.toStringAsFixed(1)} kg',
                                  color: colors.info,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOperationalOverview(
    BuildContext context,
    TrainerDashboardKPIs kpi,
  ) {
    final colors = context.fitColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _KPICard(
              label: 'Alunos Ativos (14d)',
              value: '${kpi.activeStudents14d}/${kpi.totalStudents}',
              color: colors.success,
              icon: Icons.directions_run,
            ),
            _KPICard(
              label: 'Adesão (7d)',
              value: '${kpi.adherencePct7d.toStringAsFixed(0)}%',
              subtitle: '${kpi.executionsLast7d} sessões',
              color: colors.accentText,
              icon: Icons.trending_up,
            ),
            _KPICard(
              label: 'Sem Treino Ativo',
              value: '${kpi.studentsWithoutWorkout}',
              color: kpi.studentsWithoutWorkout > 0
                  ? colors.danger
                  : colors.success,
              icon: Icons.warning_amber_outlined,
            ),
            _KPICard(
              label: 'Avaliações Pendentes',
              value: '${kpi.pendingAssessmentsCount}',
              subtitle: '${kpi.expiringWorkoutsCount} vencendo em 7d',
              color: colors.info,
              icon: Icons.assignment_late_outlined,
            ),
          ],
        ),
        if (kpi.expiringAssignments.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            color: colors.warning.withValues(alpha: 0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: colors.warning.withValues(alpha: 0.45)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 18,
                        color: colors.warning,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Treinos Próximos do Vencimento',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...kpi.expiringAssignments.map(
                    (ex) => Text(
                      '• ${ex.studentName}: ${ex.templateTitle} (vence em ${ex.validUntil})',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (kpi.recentFeedbacks.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Feedbacks Recentes dos Alunos',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...kpi.recentFeedbacks.take(5).map(
                        (fb) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '• ${fb.studentName} (${fb.sessionTitle}): ${fb.difficultyRating}/5 ★'
                            '${fb.comment.isNotEmpty ? ' — "${fb.comment}"' : ''}',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStudentsError(
    BuildContext context,
    WidgetRef ref,
    Object err,
  ) {
    final colors = context.fitColors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(Icons.error_outline, color: colors.danger, size: 48),
          const SizedBox(height: 12),
          Text(
            'Erro ao carregar alunos:\n$err',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.danger),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar novamente'),
            onPressed: () => ref.invalidate(studentsProvider),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicStudentsList(
    BuildContext context,
    List<dynamic> students,
  ) {
    final colors = context.fitColors;

    if (students.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Text(
            'Nenhum aluno cadastrado ainda.',
            style: TextStyle(color: colors.textSecondary),
          ),
        ),
      );
    }
    return Column(
      children: students.map((s) {
        final encodedName = Uri.encodeComponent(s.fullName as String);
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: colors.accent,
              foregroundColor: colors.onAccent,
              child: Text(
                (s.fullName as String).isNotEmpty
                    ? (s.fullName as String)[0].toUpperCase()
                    : '?',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            title: Text(
              s.fullName as String,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            subtitle: Text(
              s.email as String,
              style: TextStyle(color: colors.textSecondary),
            ),
            onTap: () => context.push(
              '/students/${s.id}/evolution?name=$encodedName',
            ),
            trailing: Icon(Icons.show_chart, color: colors.accentText),
          ),
        );
      }).toList(),
    );
  }
}

class _KPICard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color color;
  final IconData icon;

  const _KPICard({
    required this.label,
    required this.value,
    this.subtitle,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.fitColors;

    return SizedBox(
      width: 185,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
