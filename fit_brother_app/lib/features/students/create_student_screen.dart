import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/fit_brother_shells.dart';
import '../auth/auth_provider.dart';
import 'students_provider.dart';

enum _StudentOnboardingMode { invite, direct }

class CreateStudentScreen extends ConsumerStatefulWidget {
  const CreateStudentScreen({super.key});

  @override
  ConsumerState<CreateStudentScreen> createState() =>
      _CreateStudentScreenState();
}

class _CreateStudentScreenState extends ConsumerState<CreateStudentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  _StudentOnboardingMode _mode = _StudentOnboardingMode.invite;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final colors = context.fitColors;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final dioClient = ref.read(dioClientProvider);
      if (_mode == _StudentOnboardingMode.invite) {
        await dioClient.dio.post<dynamic>(
          '/invitations',
          data: {
            'full_name': _nameController.text.trim(),
            'email': _emailController.text.trim(),
          },
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Convite enviado! O aluno receberá o link para definir a senha.',
              style: TextStyle(color: colors.onStatus),
            ),
            backgroundColor: colors.success,
          ),
        );
        context.pop();
        return;
      }

      await dioClient.dio.post<dynamic>(
        '/students',
        data: {
          'full_name': _nameController.text.trim(),
          'email': _emailController.text.trim(),
          'password': _passwordController.text,
        },
      );

      ref.invalidate(studentsProvider);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Aluno criado com sucesso!',
            style: TextStyle(color: colors.onStatus),
          ),
          backgroundColor: colors.success,
        ),
      );
      context.pop();
    } on DioException catch (e) {
      final errorMsg =
          (e.response?.data as Map?)?['error'] ?? 'Erro ao cadastrar aluno';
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
    final isInvite = _mode == _StudentOnboardingMode.invite;
    final colors = context.fitColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Adicionar Aluno'),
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
                      SegmentedButton<_StudentOnboardingMode>(
                        segments: const [
                          ButtonSegment<_StudentOnboardingMode>(
                            value: _StudentOnboardingMode.invite,
                            label: Text('Enviar Convite'),
                            icon: Icon(Icons.mail_outline),
                          ),
                          ButtonSegment<_StudentOnboardingMode>(
                            value: _StudentOnboardingMode.direct,
                            label: Text('Cadastro Direto'),
                            icon: Icon(Icons.person_add_alt_1),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (s) =>
                            setState(() => _mode = s.first),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        isInvite
                            ? 'Envie um convite por e-mail para o aluno definir a própria senha e aceitar os termos LGPD (sem coleta de CPF).'
                            : 'Cadastre o aluno diretamente sem CPF. Ele usará o e-mail e a senha abaixo para entrar.',
                        style: TextStyle(
                            color: colors.textSecondary, fontSize: 14),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _nameController,
                        decoration: const InputDecoration(
                          labelText: 'Nome Completo',
                        ),
                        validator: (v) => (v == null || v.trim().length < 3)
                            ? 'Informe ao menos 3 caracteres'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _emailController,
                        decoration: const InputDecoration(
                          labelText: 'E-mail',
                        ),
                        keyboardType: TextInputType.emailAddress,
                        validator: (v) => (v == null ||
                                v.trim().isEmpty ||
                                !v.contains('@'))
                            ? 'E-mail inválido'
                            : null,
                      ),
                      if (!isInvite) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          decoration: const InputDecoration(
                            labelText: 'Senha Inicial (mín. 8 caracteres)',
                          ),
                          obscureText: true,
                          validator: (v) => (v == null || v.length < 8)
                              ? 'A senha deve ter pelo menos 8 caracteres'
                              : null,
                        ),
                      ],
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
                            : Text(
                                isInvite
                                    ? 'ENVIAR CONVITE'
                                    : 'CADASTRAR ALUNO',
                                style: const TextStyle(fontSize: 16),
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
