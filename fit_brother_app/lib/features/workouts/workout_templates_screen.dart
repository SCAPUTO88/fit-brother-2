import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../students/students_provider.dart';
import 'workouts_provider.dart';

class WorkoutTemplatesScreen extends ConsumerStatefulWidget {
  const WorkoutTemplatesScreen({super.key});

  @override
  ConsumerState<WorkoutTemplatesScreen> createState() =>
      _WorkoutTemplatesScreenState();
}

class _WorkoutTemplatesScreenState
    extends ConsumerState<WorkoutTemplatesScreen> {
  int _selectedTab = 0; // 0 = Templates, 1 = Atribuições

  Future<void> _cloneTemplate(WorkoutTemplateSummary tpl) async {
    final colors = context.fitColors;
    try {
      final cloned = await ref
          .read(workoutBuilderServiceProvider)
          .cloneTemplate(tpl.id, title: 'Cópia de ${tpl.title}');
      ref.invalidate(workoutTemplatesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Template "${cloned.summary.title}" clonado!',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Erro ao clonar template: $e',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.danger,
        ),
      );
    }
  }

  Future<void> _publishTemplate(WorkoutTemplateSummary tpl) async {
    final colors = context.fitColors;
    try {
      final ver = await ref
          .read(workoutBuilderServiceProvider)
          .publishVersion(tpl.id);
      ref.invalidate(workoutTemplatesProvider);
      ref.invalidate(workoutTemplateDetailProvider(tpl.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Versão v${ver.versionNumber} publicada (snapshot imutável).',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Erro ao publicar versão: $e',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.danger,
        ),
      );
    }
  }

  Future<void> _showAssignDialog(WorkoutTemplateSummary tpl) async {
    final colors = context.fitColors;
    String? selectedStudentId;
    final notesController = TextEditingController();

    final students = await ref
        .read(studentsProvider.future)
        .catchError((_) => <StudentSummary>[]);
    if (!mounted) {
      notesController.dispose();
      return;
    }

    if (students.isEmpty) {
      notesController.dispose();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cadastre ou ative ao menos um aluno antes de atribuir.',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.warning,
        ),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text('Atribuir "${tpl.title}"'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(
                    labelText: 'Aluno',
                  ),
                  initialValue: selectedStudentId,
                  items: students
                      .map((s) =>
                          DropdownMenuItem(value: s.id, child: Text(s.fullName)))
                      .toList(),
                  onChanged: (val) =>
                      setLocalState(() => selectedStudentId = val),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(
                    labelText: 'Observações para o aluno (opcional)',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: selectedStudentId == null
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Publicar & Atribuir'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || selectedStudentId == null) {
      notesController.dispose();
      return;
    }

    try {
      final assigned =
          await ref.read(workoutBuilderServiceProvider).assignTemplate(
                tpl.id,
                studentId: selectedStudentId!,
                notes: notesController.text.trim(),
              );
      ref.invalidate(workoutTemplatesProvider);
      ref.invalidate(workoutAssignmentsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Treino v${assigned.summary.versionNumber} atribuído para ${assigned.summary.studentName}!',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Erro ao atribuir treino: $e',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.danger,
        ),
      );
    } finally {
      notesController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(workoutTemplatesProvider);
    final assignmentsAsync = ref.watch(workoutAssignmentsProvider);
    final colors = context.fitColors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Workout Builder'),
        actions: const [ThemeModeToggleButton()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      icon: Icon(Icons.layers_outlined),
                      label: Text('Templates'),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: Icon(Icons.assignment_turned_in_outlined),
                      label: Text('Atribuições'),
                    ),
                  ],
                  selected: {_selectedTab},
                  onSelectionChanged: (sel) =>
                      setState(() => _selectedTab = sel.first),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: _selectedTab == 0
                      ? _buildTemplatesList(templatesAsync)
                      : _buildAssignmentsList(assignmentsAsync),
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/workout-builder/new'),
              icon: const Icon(Icons.add),
              label: const Text('Novo Template'),
            )
          : null,
    );
  }

  Widget _buildTemplatesList(
      AsyncValue<List<WorkoutTemplateSummary>> templatesAsync) {
    final colors = context.fitColors;

    return templatesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Erro ao carregar templates: $err',
              style: TextStyle(color: colors.danger),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => ref.invalidate(workoutTemplatesProvider),
              child: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Text(
              'Nenhum template criado ainda. Toque em "Novo Template" para começar.',
              style: TextStyle(color: colors.textSecondary),
            ),
          );
        }
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final tpl = items[index];
            final isPublished = tpl.latestVersionNumber > 0;
            final statusColor = isPublished ? colors.success : colors.warning;

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Text(
                          tpl.title,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            isPublished
                                ? 'Versão v${tpl.latestVersionNumber}'
                                : 'Rascunho',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (tpl.goal.isNotEmpty || tpl.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [tpl.goal, tpl.description]
                            .where((s) => s.isNotEmpty)
                            .join(' • '),
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      '${tpl.sessionCount} sessão(ões) • ${tpl.exerciseCount} exercício(s)',
                      style:
                          TextStyle(fontSize: 13, color: colors.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              context.push('/workout-builder/${tpl.id}'),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Editar'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _cloneTemplate(tpl),
                          icon: const Icon(Icons.copy_all_outlined, size: 18),
                          label: const Text('Clonar'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _publishTemplate(tpl),
                          icon: const Icon(Icons.publish_outlined, size: 18),
                          label: const Text('Publicar Versão'),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _showAssignDialog(tpl),
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: const Text('Atribuir'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAssignmentsList(
      AsyncValue<List<WorkoutAssignmentSummary>> assignmentsAsync) {
    final colors = context.fitColors;

    return assignmentsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text(
          'Erro ao carregar atribuições: $err',
          style: TextStyle(color: colors.danger),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Text(
              'Nenhuma atribuição publicada ainda.',
              style: TextStyle(color: colors.textSecondary),
            ),
          );
        }
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final a = items[index];
            final active = a.status == 'ACTIVE';
            final badgeColor = active ? colors.success : colors.textSecondary;

            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: badgeColor.withValues(alpha: 0.14),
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
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Aluno: ${a.studentName.isNotEmpty ? a.studentName : a.studentId} • ${a.sessionCount} sessões • ${a.status}',
                  style: TextStyle(color: colors.textSecondary),
                ),
                trailing:
                    Icon(Icons.chevron_right, color: colors.textSecondary),
                onTap: () => context.push('/workout-assignments/${a.id}'),
              ),
            );
          },
        );
      },
    );
  }
}
