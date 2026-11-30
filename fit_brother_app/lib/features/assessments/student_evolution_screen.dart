import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import 'assessments_provider.dart';
import 'evolution_charts.dart';

const _measurementSiteLabels = <String, String>{
  'chest': 'Tórax',
  'waist': 'Cintura',
  'abdomen': 'Abdômen',
  'hip': 'Quadril',
  'arm_r': 'Braço Direito',
  'arm_l': 'Braço Esquerdo',
  'thigh_r': 'Coxa Direita',
  'thigh_l': 'Coxa Esquerda',
  'calf_r': 'Panturrilha Direita',
  'calf_l': 'Panturrilha Esquerda',
};

const _methodLabels = <String, String>{
  'GENERAL': 'Geral / Flexível',
  'BIOIMPEDANCE': 'Bioimpedância',
  'SKINFOLD': 'Dobras Cutâneas',
  'TAPE_MEASURE': 'Perimetria (Fita)',
  'SELF_REPORT': 'Autorrelato',
};

class StudentEvolutionScreen extends ConsumerStatefulWidget {
  final String? studentId;
  final String? studentName;

  const StudentEvolutionScreen({
    super.key,
    this.studentId,
    this.studentName,
  });

  @override
  ConsumerState<StudentEvolutionScreen> createState() =>
      _StudentEvolutionScreenState();
}

class _StudentEvolutionScreenState
    extends ConsumerState<StudentEvolutionScreen> {
  String? _selectedSite;

  String? get _effectiveStudentId =>
      (widget.studentId == null || widget.studentId!.isEmpty)
          ? null
          : widget.studentId;

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(authProvider).role ?? 'STUDENT';
    final isStudent = role == 'STUDENT';
    final evoAsync = ref.watch(studentEvolutionProvider(_effectiveStudentId));
    final colors = context.fitColors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          widget.studentName != null && widget.studentName!.isNotEmpty
              ? 'Evolução — ${widget.studentName}'
              : 'Avaliações e Evolução',
        ),
        actions: [
          IconButton(
            tooltip: 'Registrar Peso',
            icon: const Icon(Icons.monitor_weight_outlined),
            onPressed: () => _openQuickWeightDialog(context),
          ),
          const ThemeModeToggleButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('new_assessment_fab'),
        onPressed: () => _openCreateAssessmentDialog(context, isStudent),
        icon: const Icon(Icons.add_chart),
        label: const Text('Nova Avaliação'),
      ),
      body: evoAsync.when(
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
                  'Erro ao carregar evolução: $err',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.danger),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => ref.invalidate(
                      studentEvolutionProvider(_effectiveStudentId)),
                  child: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
        data: (evo) {
          final siteSeries = evo.measurementSeries;
          final activeSiteSeries = siteSeries.isEmpty
              ? null
              : siteSeries.firstWhere(
                  (s) => s.site == _selectedSite,
                  orElse: () => siteSeries.first,
                );

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(
                studentEvolutionProvider(_effectiveStudentId)),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Card(
                      color: colors.info.withValues(alpha: 0.10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: colors.info.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                size: 20, color: colors.info),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                evo.disclaimer,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildSummaryCards(context, evo.summary),
                    const SizedBox(height: 12),
                    MetricLineChartCard(
                      title: 'Evolução de Peso',
                      unit: 'kg',
                      accentColor: colors.accentText,
                      points: evo.weightSeries
                          .map((w) =>
                              ChartPoint(label: w.date, value: w.weightKg))
                          .toList(),
                      emptyMessage:
                          'Registre uma pesagem ou avaliação com peso para acompanhar a curva.',
                    ),
                    const SizedBox(height: 12),
                    if (siteSeries.isNotEmpty && activeSiteSeries != null) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: siteSeries.map((s) {
                          final selected = s.site == activeSiteSeries.site;
                          return ChoiceChip(
                            label: Text(
                                s.labelPT.isNotEmpty ? s.labelPT : s.site),
                            selected: selected,
                            onSelected: (_) =>
                                setState(() => _selectedSite = s.site),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      MetricLineChartCard(
                        title:
                            'Circunferência — ${activeSiteSeries.labelPT.isNotEmpty ? activeSiteSeries.labelPT : activeSiteSeries.site}',
                        unit: 'cm',
                        accentColor: colors.info,
                        points: activeSiteSeries.points
                            .map((p) =>
                                ChartPoint(label: p.date, value: p.valueCm))
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                    ],
                    WeeklyBarChartCard(
                      title: 'Frequência Semanal (Últimas 8 Semanas)',
                      unit: 'x',
                      barColor: colors.accentText,
                      bars: evo.weeklyActivity
                          .map((w) => ChartPoint(
                                label: w.weekStart,
                                value: w.sessionsCount.toDouble(),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    WeeklyBarChartCard(
                      title: 'Volume de Treino Semanal (kg)',
                      unit: '',
                      barColor: colors.info,
                      bars: evo.weeklyActivity
                          .map((w) => ChartPoint(
                                label: w.weekStart,
                                value: w.totalVolumeKg,
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    _buildPRSection(context, evo.personalRecords),
                    const SizedBox(height: 16),
                    _buildAssessmentsHistory(
                        context, evo.assessments, isStudent),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryCards(
    BuildContext context,
    StudentEvolutionSummary summary,
  ) {
    final colors = context.fitColors;
    final weightText = summary.latestWeightKg != null
        ? '${summary.latestWeightKg!.toStringAsFixed(1)} kg'
        : '--';
    final deltaText = summary.weightDeltaKg != null
        ? '${summary.weightDeltaKg! >= 0 ? '+' : ''}${summary.weightDeltaKg!.toStringAsFixed(1)} kg'
        : 'Sem variação';
    final bmiText =
        summary.latestBMI != null ? summary.latestBMI!.toStringAsFixed(1) : '--';
    final fatText = summary.latestBodyFatPct != null
        ? '${summary.latestBodyFatPct!.toStringAsFixed(1)}%'
        : '--';

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _StatTile(
          label: 'Peso Atual',
          value: weightText,
          subtitle: deltaText,
          icon: Icons.monitor_weight_outlined,
          color: colors.accentText,
        ),
        _StatTile(
          label: 'IMC (Informativo)',
          value: bmiText,
          subtitle: 'Gordura: $fatText',
          icon: Icons.calculate_outlined,
          color: colors.info,
        ),
        _StatTile(
          label: 'Treinos (8 sem.)',
          value: '${summary.sessionsLast8Weeks}',
          subtitle:
              '${summary.totalVolumeLast8Weeks.toStringAsFixed(0)} kg totais',
          icon: Icons.fitness_center,
          color: colors.success,
        ),
      ],
    );
  }

  Widget _buildPRSection(BuildContext context, List<ExercisePR> prs) {
    final colors = context.fitColors;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recordes Pessoais (PRs) e Progressão de Cargas',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            if (prs.isEmpty)
              Text(
                'Conclua sessões de treino com cargas registradas para calcular seus PRs.',
                style: TextStyle(color: colors.textSecondary),
              )
            else
              ...prs.map(
                (pr) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(Icons.emoji_events_outlined, color: colors.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pr.exerciseName,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                            Text(
                              'Máximo: ${pr.maxLoadKg.toStringAsFixed(1)} kg × ${pr.repsAtMaxLoad} reps • Maior série: ${pr.maxSetVolumeKg.toStringAsFixed(0)} kg',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssessmentsHistory(
    BuildContext context,
    List<AssessmentItem> assessments,
    bool isStudent,
  ) {
    final colors = context.fitColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Histórico de Avaliações Físicas',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        if (assessments.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Nenhuma avaliação registrada ainda. Utilize o botão "Nova Avaliação" para registrar apenas as medidas desejadas.',
                style: TextStyle(color: colors.textSecondary),
              ),
            ),
          )
        else
          ...assessments.map(
            (a) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ExpansionTile(
                  title: Text(
                    '${a.assessedOn} — ${_methodLabels[a.method] ?? a.method}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    [
                      if (a.weightKg != null)
                        'Peso: ${a.weightKg!.toStringAsFixed(1)} kg',
                      if (a.bmi != null) 'IMC: ${a.bmi!.toStringAsFixed(1)}',
                      if (a.bodyFatPct != null)
                        'Gordura: ${a.bodyFatPct!.toStringAsFixed(1)}%',
                      if (a.measurements.isNotEmpty)
                        '${a.measurements.length} medida(s)',
                    ].join(' • '),
                    style: TextStyle(color: colors.textSecondary),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (a.heightCm != null)
                            Text(
                                'Altura: ${a.heightCm!.toStringAsFixed(1)} cm'),
                          if (a.leanMassKg != null)
                            Text(
                                'Massa magra: ${a.leanMassKg!.toStringAsFixed(1)} kg'),
                          if (a.measurements.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: a.measurements
                                  .map((m) => Chip(
                                        label: Text(
                                          '${m.labelPT.isNotEmpty ? m.labelPT : m.site}: ${m.valueCm.toStringAsFixed(1)} cm',
                                        ),
                                      ))
                                  .toList(),
                            ),
                          ],
                          if (a.notes.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Observações: ${a.notes}',
                              style: TextStyle(color: colors.textPrimary),
                            ),
                          ],
                          if (!isStudent) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () async {
                                  await ref
                                      .read(assessmentServiceProvider)
                                      .deleteAssessment(a.id);
                                  ref.invalidate(studentEvolutionProvider(
                                      _effectiveStudentId));
                                  ref.invalidate(trainerDashboardProvider);
                                },
                                icon: Icon(Icons.delete_outline,
                                    color: colors.danger),
                                label: Text(
                                  'Excluir avaliação',
                                  style: TextStyle(color: colors.danger),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openQuickWeightDialog(BuildContext context) async {
    final weight = await showDialog<double>(
      context: context,
      builder: (_) => const _QuickWeightDialog(),
    );
    if (weight != null && weight > 0) {
      await ref.read(assessmentServiceProvider).recordWeight(
            studentId: _effectiveStudentId,
            weightKg: weight,
          );
      if (!mounted) return;
      ref.invalidate(studentEvolutionProvider(_effectiveStudentId));
      ref.invalidate(trainerDashboardProvider);
    }
  }

  Future<void> _openCreateAssessmentDialog(
    BuildContext context,
    bool isStudent,
  ) async {
    final result = await showDialog<_AssessmentFormResult>(
      context: context,
      builder: (_) => _AssessmentFormDialog(isStudent: isStudent),
    );
    if (result != null) {
      await ref.read(assessmentServiceProvider).createAssessment(
            studentId: _effectiveStudentId,
            method: result.method,
            weightKg: result.weightKg,
            heightCm: result.heightCm,
            bodyFatPct: result.bodyFatPct,
            leanMassKg: result.leanMassKg,
            notes: result.notes,
            measurements: result.measurements,
          );
      if (!mounted) return;
      ref.invalidate(studentEvolutionProvider(_effectiveStudentId));
      ref.invalidate(trainerDashboardProvider);
    }
  }
}

class _QuickWeightDialog extends StatefulWidget {
  const _QuickWeightDialog();

  @override
  State<_QuickWeightDialog> createState() => _QuickWeightDialogState();
}

class _QuickWeightDialogState extends State<_QuickWeightDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registrar Peso'),
      content: TextField(
        key: const Key('quick_weight_input'),
        controller: _ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Peso (kg)',
          hintText: 'Ex.: 78.4',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            final parsed = _parseOptionalDouble(_ctrl.text);
            Navigator.pop(context, parsed);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

class _AssessmentFormResult {
  final String method;
  final double? weightKg;
  final double? heightCm;
  final double? bodyFatPct;
  final double? leanMassKg;
  final String notes;
  final List<BodyMeasurementItem> measurements;

  const _AssessmentFormResult({
    required this.method,
    this.weightKg,
    this.heightCm,
    this.bodyFatPct,
    this.leanMassKg,
    required this.notes,
    required this.measurements,
  });
}

class _AssessmentFormDialog extends StatefulWidget {
  final bool isStudent;

  const _AssessmentFormDialog({required this.isStudent});

  @override
  State<_AssessmentFormDialog> createState() => _AssessmentFormDialogState();
}

class _AssessmentFormDialogState extends State<_AssessmentFormDialog> {
  late String _method;
  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _fatCtrl = TextEditingController();
  final _leanCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _siteControllers = <String, TextEditingController>{
    'waist': TextEditingController(),
    'chest': TextEditingController(),
    'hip': TextEditingController(),
    'arm_r': TextEditingController(),
    'thigh_r': TextEditingController(),
  };
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _method = widget.isStudent ? 'SELF_REPORT' : 'GENERAL';
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    _fatCtrl.dispose();
    _leanCtrl.dispose();
    _notesCtrl.dispose();
    for (final c in _siteControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.fitColors;

    return AlertDialog(
      title: const Text('Nova Avaliação Física (Campos Opcionais)'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Preencha apenas as métricas disponíveis nesta avaliação.',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(
                  labelText: 'Método',
                ),
                items: _methodLabels.entries
                    .map((e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _method = v);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('assess_weight_input'),
                      controller: _weightCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Peso (kg)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('assess_height_input'),
                      controller: _heightCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Altura (cm)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('assess_fat_input'),
                      controller: _fatCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '% Gordura',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('assess_lean_input'),
                      controller: _leanCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Massa Magra (kg)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Circunferências (cm — opcionais)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              ..._siteControllers.entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    key: Key('assess_site_${entry.key}_input'),
                    controller: entry.value,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          _measurementSiteLabels[entry.key] ?? entry.key,
                      isDense: true,
                    ),
                  ),
                ),
              ),
              TextField(
                key: const Key('assess_notes_input'),
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Observações (criptografadas)',
                ),
                maxLines: 2,
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: TextStyle(color: colors.danger, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          key: const Key('save_assessment_button'),
          onPressed: () {
            final w = _parseOptionalDouble(_weightCtrl.text);
            final h = _parseOptionalDouble(_heightCtrl.text);
            final bf = _parseOptionalDouble(_fatCtrl.text);
            final lm = _parseOptionalDouble(_leanCtrl.text);
            final meas = <BodyMeasurementItem>[];
            for (final entry in _siteControllers.entries) {
              final v = _parseOptionalDouble(entry.value.text);
              if (v != null && v > 0) {
                meas.add(BodyMeasurementItem(site: entry.key, valueCm: v));
              }
            }
            if (w == null &&
                h == null &&
                bf == null &&
                lm == null &&
                meas.isEmpty) {
              setState(() {
                _errorMsg = 'Informe ao menos uma métrica ou medida corporal.';
              });
              return;
            }
            Navigator.pop(
              context,
              _AssessmentFormResult(
                method: _method,
                weightKg: w,
                heightCm: h,
                bodyFatPct: bf,
                leanMassKg: lm,
                notes: _notesCtrl.text.trim(),
                measurements: meas,
              ),
            );
          },
          child: const Text('Salvar Avaliação'),
        ),
      ],
    );
  }
}

double? _parseOptionalDouble(String raw) {
  final t = raw.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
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
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
