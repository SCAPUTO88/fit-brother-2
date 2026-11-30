import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../workouts/workout_media_dialog.dart';
import '../workouts/workouts_provider.dart';
import 'executions_provider.dart';

class _EditableSetRow {
  final TextEditingController loadCtrl;
  final TextEditingController repsCtrl;
  bool completed = false;

  _EditableSetRow({
    required String initialLoad,
    required String initialReps,
  })  : loadCtrl = TextEditingController(text: initialLoad),
        repsCtrl = TextEditingController(text: initialReps);

  void dispose() {
    loadCtrl.dispose();
    repsCtrl.dispose();
  }
}

class WorkoutExecutionScreen extends ConsumerStatefulWidget {
  final String assignmentId;
  final String? initialSessionId;

  const WorkoutExecutionScreen({
    super.key,
    required this.assignmentId,
    this.initialSessionId,
  });

  @override
  ConsumerState<WorkoutExecutionScreen> createState() =>
      _WorkoutExecutionScreenState();
}

class _WorkoutExecutionScreenState
    extends ConsumerState<WorkoutExecutionScreen> {
  final _notesCtrl = TextEditingController();
  final _feedbackCtrl = TextEditingController();

  late final DateTime _startedAt = DateTime.now().toUtc();
  late String _idempotencyKey = generateClientIdempotencyKey();

  String? _selectedSessionId;
  final Map<String, List<_EditableSetRow>> _setRowsByExercise = {};

  int _rpe = 7;
  int _difficultyRating = 3;
  bool _submitting = false;
  bool _queuedOffline = false;

  Timer? _restTimer;
  int _restPresetSeconds = 60;
  int _restRemainingSeconds = 60;
  bool _timerRunning = false;

  @override
  void dispose() {
    _restTimer?.cancel();
    _notesCtrl.dispose();
    _feedbackCtrl.dispose();
    for (final list in _setRowsByExercise.values) {
      for (final row in list) {
        row.dispose();
      }
    }
    super.dispose();
  }

  void _initSessionRows(BuilderSessionItem session) {
    final currentKeys = session.exercises.map((e) => e.id).toSet();
    final staleKeys = _setRowsByExercise.keys
        .where((k) => !currentKeys.contains(k))
        .toList();
    for (final key in staleKeys) {
      for (final r
          in _setRowsByExercise.remove(key) ?? const <_EditableSetRow>[]) {
        r.dispose();
      }
    }

    for (final ex in session.exercises) {
      if (_setRowsByExercise.containsKey(ex.id)) continue;
      final count = ex.sets > 0 ? ex.sets : 1;
      final defaultReps = _extractDefaultReps(ex.reps);
      _setRowsByExercise[ex.id] = List.generate(
        count,
        (_) => _EditableSetRow(initialLoad: '0', initialReps: defaultReps),
      );
    }
  }

  String _extractDefaultReps(String repsRaw) {
    final match = RegExp(r'\d+').firstMatch(repsRaw);
    return match?.group(0) ?? '10';
  }

  void _startRestTimer([int? seconds]) {
    _restTimer?.cancel();
    setState(() {
      if (seconds != null && seconds > 0) {
        _restPresetSeconds = seconds;
        _restRemainingSeconds = seconds;
      } else if (_restRemainingSeconds <= 0) {
        _restRemainingSeconds = _restPresetSeconds;
      }
      _timerRunning = true;
    });

    _restTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_restRemainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _restRemainingSeconds = 0;
          _timerRunning = false;
        });
      } else {
        setState(() {
          _restRemainingSeconds--;
        });
      }
    });
  }

  void _pauseRestTimer() {
    _restTimer?.cancel();
    setState(() {
      _timerRunning = false;
    });
  }

  void _resetRestTimer([int? preset]) {
    _restTimer?.cancel();
    setState(() {
      if (preset != null) {
        _restPresetSeconds = preset;
      }
      _restRemainingSeconds = _restPresetSeconds;
      _timerRunning = false;
    });
  }

  String _formatClock(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _submitExecution(
    WorkoutAssignmentDetail detail,
    BuilderSessionItem session,
  ) async {
    final colors = context.fitColors;
    final setLogs = <SetLogEntry>[];
    for (final ex in session.exercises) {
      final rows = _setRowsByExercise[ex.id] ?? const <_EditableSetRow>[];
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        final reps = int.tryParse(r.repsCtrl.text.trim()) ?? 0;
        final load =
            double.tryParse(r.loadCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
        setLogs.add(
          SetLogEntry(
            exerciseId: ex.id.isNotEmpty ? ex.id : null,
            catalogExerciseId: ex.catalogExerciseId,
            exerciseName: ex.name,
            setNumber: i + 1,
            repsDone: reps < 0 ? 0 : reps,
            loadKg: load < 0 ? 0.0 : load,
            completed: r.completed,
          ),
        );
      }
    }

    final req = RecordExecutionRequest(
      assignmentId: detail.summary.id,
      clientIdempotencyKey: _idempotencyKey,
      sessionId: session.id.isNotEmpty ? session.id : null,
      sessionTitle: session.title,
      dayIndex: session.dayOfWeek.clamp(0, 6),
      startedAt: _startedAt,
      finishedAt: DateTime.now().toUtc(),
      rpe: _rpe,
      notes: _notesCtrl.text.trim(),
      setLogs: setLogs,
      difficultyRating: _difficultyRating,
      feedbackComment: _feedbackCtrl.text.trim(),
    );

    setState(() {
      _submitting = true;
    });

    try {
      final result = await ref
          .read(pendingExecutionsProvider.notifier)
          .submitOrQueue(req);

      if (!mounted) return;
      if (result == null) {
        setState(() {
          _submitting = false;
          _queuedOffline = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sem conexão: treino salvo na fila offline para sincronização segura.',
              style: TextStyle(color: colors.onStatus),
            ),
            backgroundColor: colors.warning,
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.idempotentReplay
                ? 'Execução já sincronizada anteriormente.'
                : 'Treino registrado com sucesso!',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.success,
        ),
      );
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          router.go('/dashboard');
        }
      } else if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _submitting = false;
          _queuedOffline = false;
        });
      }
    } on DioException catch (e) {
      if (!mounted) return;
      final body = e.response?.data is Map
          ? Map<String, dynamic>.from(e.response!.data as Map)
          : const <String, dynamic>{};
      final msg = body['error'] as String? ?? 'Falha ao enviar treino.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg, style: TextStyle(color: colors.onStatus)),
          backgroundColor: colors.danger,
        ),
      );
      setState(() => _submitting = false);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Erro: $e', style: TextStyle(color: colors.onStatus)),
          backgroundColor: colors.danger,
        ),
      );
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync =
        ref.watch(workoutAssignmentDetailProvider(widget.assignmentId));
    final colors = context.fitColors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Executar Treino'),
        actions: const [ThemeModeToggleButton()],
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, color: colors.danger, size: 48),
                const SizedBox(height: 12),
                Text(
                  'Erro ao carregar ficha:\n$err',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.danger),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => ref.invalidate(
                    workoutAssignmentDetailProvider(widget.assignmentId),
                  ),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
        data: (detail) {
          if (detail.sessions.isEmpty) {
            return const Center(
              child: Text('Este treino não possui sessões cadastradas.'),
            );
          }

          final selectedSession = _resolveSession(detail.sessions);
          _initSessionRows(selectedSession);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_queuedOffline) ...[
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
                            Icon(Icons.cloud_off, color: colors.warning),
                            Text(
                              'Treino salvo na fila offline (chave $_idempotencyKey).',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            ElevatedButton.icon(
                              onPressed: _submitting
                                  ? null
                                  : () =>
                                      _submitExecution(detail, selectedSession),
                              icon: const Icon(Icons.sync),
                              label: const Text('Reenviar Agora'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildHeaderCard(context, detail, selectedSession),
                  const SizedBox(height: 12),
                  _buildRestTimerCard(context),
                  const SizedBox(height: 12),
                  ...selectedSession.exercises.map(
                    (ex) => _buildExerciseCard(context, ex),
                  ),
                  const SizedBox(height: 12),
                  _buildFeedbackCard(context),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const Key('finish_workout_button'),
                      onPressed: _submitting
                          ? null
                          : () => _submitExecution(detail, selectedSession),
                      icon: _submitting
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.onAccent,
                              ),
                            )
                          : const Icon(Icons.check_circle),
                      label: Text(
                        _submitting
                            ? 'Salvando treino...'
                            : 'Concluir Treino',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  BuilderSessionItem _resolveSession(List<BuilderSessionItem> sessions) {
    if (_selectedSessionId != null) {
      for (final s in sessions) {
        if (s.id == _selectedSessionId) return s;
      }
    }
    if (widget.initialSessionId != null &&
        widget.initialSessionId!.isNotEmpty) {
      for (final s in sessions) {
        if (s.id == widget.initialSessionId) {
          _selectedSessionId = s.id;
          return s;
        }
      }
    }
    final todayIdx = DateTime.now().weekday % 7;
    for (final s in sessions) {
      if (s.dayOfWeek == todayIdx) {
        _selectedSessionId = s.id;
        return s;
      }
    }
    _selectedSessionId = sessions.first.id;
    return sessions.first;
  }

  Widget _buildHeaderCard(
    BuildContext context,
    WorkoutAssignmentDetail detail,
    BuilderSessionItem activeSession,
  ) {
    final colors = context.fitColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  detail.summary.templateTitle,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
                Chip(label: Text('v${detail.summary.versionNumber}')),
              ],
            ),
            if (detail.sessions.length > 1) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: detail.sessions.map((s) {
                  final selected = s.id == activeSession.id;
                  return ChoiceChip(
                    label: Text(s.title),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _selectedSessionId = s.id;
                        _idempotencyKey = generateClientIdempotencyKey();
                      });
                    },
                  );
                }).toList(),
              ),
            ] else ...[
              const SizedBox(height: 4),
              Text(
                activeSession.title,
                style: TextStyle(
                  fontSize: 15,
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRestTimerCard(BuildContext context) {
    final colors = context.fitColors;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: _timerRunning ? colors.accentText : colors.border,
          width: _timerRunning ? 1.6 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, color: colors.accentText),
                    const SizedBox(width: 8),
                    Text(
                      'Cronômetro de Descanso',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: colors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Text(
                  _formatClock(_restRemainingSeconds),
                  key: const Key('rest_timer_display'),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: _restRemainingSeconds == 0
                        ? colors.success
                        : colors.accentText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [30, 60, 90, 120].map((sec) {
                return ChoiceChip(
                  label: Text('${sec}s'),
                  selected: _restPresetSeconds == sec,
                  onSelected: (_) => _resetRestTimer(sec),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  key: const Key('rest_timer_toggle'),
                  onPressed:
                      _timerRunning ? _pauseRestTimer : () => _startRestTimer(),
                  icon: Icon(_timerRunning ? Icons.pause : Icons.play_arrow),
                  label: Text(_timerRunning ? 'Pausar' : 'Iniciar'),
                ),
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _restRemainingSeconds += 15;
                    });
                  },
                  child: const Text('+15s'),
                ),
                TextButton(
                  onPressed: () => _resetRestTimer(),
                  child: const Text('Zerar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExerciseCard(BuildContext context, BuilderExerciseItem ex) {
    final colors = context.fitColors;
    final rows = _setRowsByExercise[ex.id] ?? <_EditableSetRow>[];
    final canShowDemo = ex.hasMedia ||
        (ex.catalogExerciseId != null && ex.catalogExerciseId!.isNotEmpty) ||
        (ex.legacyExerciseId != null && ex.legacyExerciseId!.isNotEmpty);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    ex.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (canShowDemo)
                    TextButton.icon(
                      onPressed: () => showExerciseMediaDialog(
                        context: context,
                        ref: ref,
                        exerciseName: ex.name,
                        legacyExerciseId: ex.legacyExerciseId,
                        catalogExerciseId: ex.catalogExerciseId,
                        mediaId: ex.mediaId,
                      ),
                      icon: const Icon(Icons.play_circle_fill, size: 18),
                      label: const Text('Demonstração'),
                    ),
                ],
              ),
              Text(
                'Alvo: ${ex.sets} séries x ${ex.reps} rep. • Descanso ${ex.restSeconds}s',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
              if (ex.notes.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  ex.notes,
                  style: TextStyle(color: colors.textSecondary, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              ...rows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 64,
                        child: Text(
                          'Série ${idx + 1}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      SizedBox(
                        width: 96,
                        child: TextFormField(
                          controller: row.loadCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Carga (kg)',
                            isDense: true,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 84,
                        child: TextFormField(
                          controller: row.repsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Reps',
                            isDense: true,
                          ),
                        ),
                      ),
                      FilterChip(
                        label: Text(row.completed ? 'Feita' : 'Concluir'),
                        selected: row.completed,
                        onSelected: (val) {
                          setState(() {
                            row.completed = val;
                          });
                          if (val) {
                            _startRestTimer(
                              ex.restSeconds > 0
                                  ? ex.restSeconds
                                  : _restPresetSeconds,
                            );
                          }
                        },
                      ),
                      if (rows.length > 1)
                        IconButton(
                          tooltip: 'Remover série',
                          icon: Icon(
                            Icons.delete_outline,
                            size: 20,
                            color: colors.danger,
                          ),
                          onPressed: () {
                            setState(() {
                              final removed = rows.removeAt(idx);
                              removed.dispose();
                            });
                          },
                        ),
                    ],
                  ),
                );
              }),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    final last = rows.isNotEmpty ? rows.last : null;
                    rows.add(
                      _EditableSetRow(
                        initialLoad: last?.loadCtrl.text ?? '0',
                        initialReps:
                            last?.repsCtrl.text ?? _extractDefaultReps(ex.reps),
                      ),
                    );
                  });
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Adicionar série'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeedbackCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Percepção e Feedback Pós-Treino',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text('RPE (Esforço Percebido 1–10):'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(10, (i) {
                final val = i + 1;
                return ChoiceChip(
                  label: Text('$val'),
                  selected: _rpe == val,
                  onSelected: (_) => setState(() => _rpe = val),
                );
              }),
            ),
            const SizedBox(height: 12),
            const Text('Dificuldade Geral (1 = Muito fácil, 5 = Máxima):'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: List.generate(5, (i) {
                final val = i + 1;
                return ChoiceChip(
                  label: Text('$val ★'),
                  selected: _difficultyRating == val,
                  onSelected: (_) => setState(() => _difficultyRating = val),
                );
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Observações da sessão (opcional)',
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _feedbackCtrl,
              decoration: const InputDecoration(
                labelText: 'Feedback para o personal trainer (opcional)',
              ),
              maxLines: 2,
            ),
          ],
        ),
      ),
    );
  }
}
