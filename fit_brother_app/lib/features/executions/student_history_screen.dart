import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import 'executions_provider.dart';

class StudentHistoryScreen extends ConsumerWidget {
  final bool embedded;

  const StudentHistoryScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingExecutionsProvider);
    final historyAsync = ref.watch(studentExecutionsProvider);
    final colors = context.fitColors;

    final body = RefreshIndicator(
      onRefresh: () async => ref.invalidate(studentExecutionsProvider),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  leading: Icon(Icons.show_chart, color: colors.accentText),
                  title: const Text(
                    'Ver Gráficos de Evolução e PRs',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing:
                      Icon(Icons.chevron_right, color: colors.textSecondary),
                  onTap: () => context.push('/evolution'),
                ),
              ),
              const SizedBox(height: 12),
              if (pending.isNotEmpty) ...[
                Card(
                  color: colors.warning.withValues(alpha: 0.12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: colors.warning.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(Icons.cloud_upload_outlined, color: colors.warning),
                        Text(
                          '${pending.length} execução(ões) aguardando sincronização.',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        ElevatedButton.icon(
                          onPressed: () async {
                            final count = await ref
                                .read(pendingExecutionsProvider.notifier)
                                .syncPending();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    count > 0
                                        ? '$count treino(s) sincronizado(s)!'
                                        : 'Ainda sem conexão com o servidor.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.sync),
                          label: const Text('Sincronizar Agora'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              historyAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => Center(
                  child: Column(
                    children: [
                      Icon(Icons.error_outline, color: colors.danger, size: 42),
                      const SizedBox(height: 8),
                      Text(
                        'Erro ao carregar histórico: $err',
                        style: TextStyle(color: colors.danger),
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton(
                        onPressed: () =>
                            ref.invalidate(studentExecutionsProvider),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Icon(Icons.history,
                              size: 56, color: colors.textSecondary),
                          const SizedBox(height: 12),
                          Text(
                            'Nenhum treino concluído registrado ainda.',
                            style: TextStyle(color: colors.textSecondary),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: items.map((item) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ExpansionTile(
                            title: Text(
                              item.sessionTitle.isNotEmpty
                                  ? item.sessionTitle
                                  : item.assignmentTitle,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(
                              '${item.assignmentTitle} v${item.versionNumber} • '
                              '${item.completedSetsCount} séries • '
                              '${item.totalVolumeKg.toStringAsFixed(0)} kg'
                              '${item.rpe != null ? ' • RPE ${item.rpe}' : ''}',
                              style: TextStyle(color: colors.textSecondary),
                            ),
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (item.setLogs.isNotEmpty) ...[
                                      const Text(
                                        'Séries Registradas',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 6),
                                      ...item.setLogs.map(
                                        (sl) => Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 4),
                                          child: Text(
                                            '• ${sl.exerciseName} (Série ${sl.setNumber}): '
                                            '${sl.loadKg} kg × ${sl.repsDone} reps'
                                            '${sl.completed ? ' ✓' : ' (pendente)'}',
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    if (item.feedback != null)
                                      Text(
                                        'Feedback: ${item.feedback!.difficultyRating}/5 ★'
                                        '${item.feedback!.comment.isNotEmpty ? ' — "${item.feedback!.comment}"' : ''}',
                                        style: TextStyle(
                                            color: colors.textPrimary),
                                      ),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _openFeedbackDialog(context, ref, item),
                                      icon: const Icon(
                                          Icons.rate_review_outlined,
                                          size: 18),
                                      label: Text(
                                        item.feedback == null
                                            ? 'Enviar Feedback'
                                            : 'Atualizar Feedback',
                                      ),
                                    ),
                                  ],
                                ),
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
        ),
      ),
    );

    if (embedded) return body;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Histórico de Treinos'),
        actions: const [ThemeModeToggleButton()],
      ),
      body: body,
    );
  }

  Future<void> _openFeedbackDialog(
    BuildContext context,
    WidgetRef ref,
    ExecutedSessionEntry item,
  ) async {
    var rating = item.feedback?.difficultyRating ?? 3;
    final commentCtrl =
        TextEditingController(text: item.feedback?.comment ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Feedback do Treino'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Dificuldade (1 a 5):'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: List.generate(5, (i) {
                  final val = i + 1;
                  return ChoiceChip(
                    label: Text('$val ★'),
                    selected: rating == val,
                    onSelected: (_) => setModalState(() => rating = val),
                  );
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentCtrl,
                decoration: const InputDecoration(
                  labelText: 'Comentário',
                ),
                maxLines: 3,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      await ref.read(executionServiceProvider).submitFeedback(
            item.id,
            difficultyRating: rating,
            comment: commentCtrl.text.trim(),
          );
      ref.invalidate(studentExecutionsProvider);
      ref.invalidate(studentTodayProvider);
    }
    commentCtrl.dispose();
  }
}
