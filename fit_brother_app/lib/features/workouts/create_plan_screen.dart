import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import '../students/students_provider.dart';
import 'workouts_provider.dart';

class CreatePlanScreen extends ConsumerStatefulWidget {
  const CreatePlanScreen({super.key});

  @override
  ConsumerState<CreatePlanScreen> createState() => _CreatePlanScreenState();
}

class _CreatePlanScreenState extends ConsumerState<CreatePlanScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _selectedStudentId;
  bool _isLoading = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final colors = context.fitColors;
    if (!_formKey.currentState!.validate()) return;
    if (_selectedStudentId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Por favor, selecione um aluno.',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.warning,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final dioClient = ref.read(dioClientProvider);
      await dioClient.dio.post('/workouts', data: {
        'student_id': _selectedStudentId,
        'title': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
      });

      ref.invalidate(workoutPlansProvider);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Plano de treino criado com sucesso!',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.success,
        ),
      );
      context.pop();
    } on DioException catch (e) {
      final errorMsg =
          (e.response?.data as Map?)?['error'] ?? 'Erro ao criar plano';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errorMsg.toString(),
              style: TextStyle(color: colors.onStatus),
            ),
            backgroundColor: colors.danger,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Ocorreu um erro inesperado.',
              style: TextStyle(color: colors.onStatus),
            ),
            backgroundColor: colors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(studentsProvider);
    final colors = context.fitColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Novo Plano de Treino'),
        actions: const [ThemeModeToggleButton()],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      studentsAsync.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (err, _) => Text(
                          'Erro ao carregar alunos: $err',
                          style: TextStyle(color: colors.danger),
                        ),
                        data: (students) {
                          if (students.isEmpty) {
                            return Text(
                              'Você precisa cadastrar um aluno primeiro.',
                              style: TextStyle(color: colors.warning),
                            );
                          }
                          return DropdownButtonFormField<String>(
                            decoration: const InputDecoration(
                              labelText: 'Aluno',
                            ),
                            initialValue: _selectedStudentId,
                            items: students.map((s) {
                              return DropdownMenuItem(
                                value: s.id,
                                child: Text(s.fullName),
                              );
                            }).toList(),
                            onChanged: (val) =>
                                setState(() => _selectedStudentId = val),
                            validator: (v) =>
                                v == null ? 'Selecione um aluno' : null,
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'Título do Plano',
                        ),
                        validator: (v) => v!.isEmpty ? 'Campo obrigatório' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _descriptionController,
                        decoration: const InputDecoration(
                          labelText: 'Descrição (opcional)',
                        ),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 28),
                      ElevatedButton(
                        onPressed: _isLoading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: _isLoading
                            ? SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.onAccent,
                                ),
                              )
                            : const Text(
                                'CRIAR PLANO',
                                style: TextStyle(fontSize: 16),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
