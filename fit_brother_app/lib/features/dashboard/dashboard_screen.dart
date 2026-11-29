import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Fit Brother', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Sair',
            onPressed: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
          ),
        ],
      ),
      drawer: _buildDrawer(context, isStudent: isStudent),
      body: isStudent ? _buildStudentHome(context) : _buildTrainerHome(context, ref),
      floatingActionButton: isStudent
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/students/create'),
              icon: const Icon(Icons.person_add),
              label: const Text('Novo Aluno'),
            ),
    );
  }

  Widget _buildStudentHome(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Bem-vindo ao Fit Brother',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Acesse seus planos de treino personalizados ou gerencie seus consentimentos LGPD.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => context.push('/workouts'),
                icon: const Icon(Icons.assignment),
                label: const Text('MEUS PLANOS DE TREINO'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push('/catalog'),
                icon: const Icon(Icons.menu_book),
                label: const Text('BIBLIOTECA DE EXERCÍCIOS'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push('/privacy'),
                icon: const Icon(Icons.privacy_tip_outlined),
                label: const Text('PRIVACIDADE & LGPD'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrainerHome(BuildContext context, WidgetRef ref) {
    final studentsAsync = ref.watch(studentsProvider);
    final opDashAsync = ref.watch(trainerDashboardProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(trainerDashboardProvider);
        ref.invalidate(studentsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Text(
                'Painel do Personal Trainer',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              Wrap(
                spacing: 8,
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
          const SizedBox(height: 16),
          opDashAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (kpi) => _buildOperationalOverview(context, kpi),
          ),
          const SizedBox(height: 20),
          const Text(
            'Meus Alunos',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 10),
          opDashAsync.when(
            loading: () => studentsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => _buildStudentsError(ref, err),
              data: (students) => _buildBasicStudentsList(context, students),
            ),
            error: (_, _) => studentsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => _buildStudentsError(ref, err),
              data: (students) => _buildBasicStudentsList(context, students),
            ),
            data: (kpi) {
              if (kpi.students.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Icon(Icons.people_outline, size: 64, color: Colors.grey),
                      SizedBox(height: 12),
                      Text(
                        'Nenhum aluno cadastrado ainda.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: kpi.students.map((st) {
                  final encodedName = Uri.encodeComponent(st.fullName);
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFFE8ECF0)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.blue.shade100,
                                child: Text(
                                  st.fullName.isNotEmpty
                                      ? st.fullName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.blue,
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
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      st.email,
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Avaliações e Evolução',
                                icon: const Icon(
                                  Icons.show_chart,
                                  color: Colors.teal,
                                ),
                                onPressed: () => context.push(
                                  '/students/${st.studentId}/evolution?name=$encodedName',
                                ),
                              ),
                              IconButton(
                                tooltip: 'Planos de Treino',
                                icon: const Icon(Icons.chevron_right),
                                onPressed: () => context.push('/workouts'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _StatusChip(
                                label: st.isActive14d
                                    ? 'Ativo (14d)'
                                    : 'Inativo (14d)',
                                color: st.isActive14d
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                              if (!st.hasActiveWorkout)
                                const _StatusChip(
                                  label: 'Sem treino ativo',
                                  color: Colors.red,
                                )
                              else
                                _StatusChip(
                                  label: '${st.activeWorkouts} treino(s)',
                                  color: Colors.blue,
                                ),
                              if (st.assessmentPending)
                                const _StatusChip(
                                  label: 'Avaliação pendente',
                                  color: Colors.deepPurple,
                                ),
                              if (st.latestWeightKg != null)
                                _StatusChip(
                                  label:
                                      '${st.latestWeightKg!.toStringAsFixed(1)} kg',
                                  color: Colors.teal,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _KPICard(
              label: 'Alunos Ativos (14d)',
              value: '${kpi.activeStudents14d}/${kpi.totalStudents}',
              color: Colors.green,
              icon: Icons.directions_run,
            ),
            _KPICard(
              label: 'Adesão (7d)',
              value: '${kpi.adherencePct7d.toStringAsFixed(0)}%',
              subtitle: '${kpi.executionsLast7d} sessões',
              color: Colors.blue,
              icon: Icons.trending_up,
            ),
            _KPICard(
              label: 'Sem Treino Ativo',
              value: '${kpi.studentsWithoutWorkout}',
              color: kpi.studentsWithoutWorkout > 0 ? Colors.red : Colors.teal,
              icon: Icons.warning_amber_outlined,
            ),
            _KPICard(
              label: 'Avaliações Pendentes',
              value: '${kpi.pendingAssessmentsCount}',
              subtitle: '${kpi.expiringWorkoutsCount} vencendo em 7d',
              color: Colors.deepPurple,
              icon: Icons.assignment_late_outlined,
            ),
          ],
        ),
        if (kpi.expiringAssignments.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            color: Colors.amber.shade50,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.amber.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Treinos Próximos do Vencimento',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  ...kpi.expiringAssignments.map(
                    (ex) => Text(
                      '• ${ex.studentName}: ${ex.templateTitle} (vence em ${ex.validUntil})',
                      style: const TextStyle(fontSize: 13),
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
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFFE4E9EF)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Feedbacks Recentes dos Alunos',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...kpi.recentFeedbacks.take(5).map(
                        (fb) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '• ${fb.studentName} (${fb.sessionTitle}): ${fb.difficultyRating}/5 ★'
                            '${fb.comment.isNotEmpty ? ' — "${fb.comment}"' : ''}',
                            style: const TextStyle(fontSize: 13),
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

  Widget _buildStudentsError(WidgetRef ref, Object err) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),
          const SizedBox(height: 12),
          Text(
            'Erro ao carregar alunos:\n$err',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red),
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

  Widget _buildBasicStudentsList(BuildContext context, List<dynamic> students) {
    if (students.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Text(
            'Nenhum aluno cadastrado ainda.',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }
    return Column(
      children: students.map((s) {
        final encodedName = Uri.encodeComponent(s.fullName as String);
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFE8ECF0)),
          ),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              backgroundColor: Colors.blue.shade100,
              child: Text(
                (s.fullName as String).isNotEmpty
                    ? (s.fullName as String)[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                ),
              ),
            ),
            title: Text(
              s.fullName as String,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              s.email as String,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            onTap: () => context.push(
              '/students/${s.id}/evolution?name=$encodedName',
            ),
            trailing: const Icon(Icons.show_chart),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDrawer(BuildContext context, {required bool isStudent}) {
    return Drawer(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
            color: Colors.blue,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.fitness_center, color: Colors.blue, size: 28),
                ),
                const SizedBox(height: 12),
                Text(
                  isStudent ? 'Área do Aluno' : 'Personal Trainer',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          if (!isStudent)
            ListTile(
              leading: const Icon(Icons.people),
              title: const Text('Alunos'),
              selected: true,
              onTap: () => Navigator.pop(context),
            ),
          ListTile(
            leading: const Icon(Icons.assignment),
            title: const Text('Planos de Treino'),
            onTap: () {
              Navigator.pop(context);
              context.push('/workouts');
            },
          ),
          if (!isStudent)
            ListTile(
              leading: const Icon(Icons.layers),
              title: const Text('Workout Builder (Templates)'),
              onTap: () {
                Navigator.pop(context);
                context.push('/workout-builder');
              },
            ),
          ListTile(
            leading: const Icon(Icons.menu_book),
            title: const Text('Biblioteca de Exercícios'),
            onTap: () {
              Navigator.pop(context);
              context.push('/catalog');
            },
          ),
          if (!isStudent)
            ListTile(
              leading: const Icon(Icons.security),
              title: const Text('Segurança MFA'),
              onTap: () {
                Navigator.pop(context);
                context.push('/settings/security');
              },
            ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacidade & LGPD'),
            onTap: () {
              Navigator.pop(context);
              context.push('/privacy');
            },
          ),
        ],
      ),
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
    return SizedBox(
      width: 175,
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFFE4E9EF)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.black54),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
