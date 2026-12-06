import 'package:flutter/material.dart';

import '../models.dart';
import '../storage.dart';
import '../widgets/tv_input.dart';
import '../xtream_api.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _server = '';
  String _user = '';
  String _pass = '';
  final _userFocus = FocusNode();
  final _passFocus = FocusNode();
  final _buttonFocus = FocusNode();

  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _userFocus.dispose();
    _passFocus.dispose();
    _buttonFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_server.trim().isEmpty || _user.trim().isEmpty || _pass.isEmpty) {
      setState(() => _error = 'Preencha servidor, usuário e senha.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    final account = Account(
      server: Account.normalizeServer(_server),
      username: _user.trim(),
      password: _pass,
    );

    try {
      await XtreamApi(account).login();
      await AccountStorage.save(account);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => HomeScreen(account: account)),
      );
    } on XtreamException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Erro inesperado: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.live_tv_rounded,
                      size: 64, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('Xtream Player Free',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text('Entre com os dados da sua lista Xtream Codes',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 28),
                  TvInputTile(
                    label: 'Servidor (URL)',
                    icon: Icons.dns_outlined,
                    value: _server,
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    dialogHint: 'http://servidor.com:8080',
                    onChanged: (v) {
                      setState(() => _server = v.trim());
                      _userFocus.requestFocus();
                    },
                  ),
                  const SizedBox(height: 14),
                  TvInputTile(
                    label: 'Usuário',
                    icon: Icons.person_outline,
                    value: _user,
                    focusNode: _userFocus,
                    onChanged: (v) {
                      setState(() => _user = v);
                      _passFocus.requestFocus();
                    },
                  ),
                  const SizedBox(height: 14),
                  TvInputTile(
                    label: 'Senha',
                    icon: Icons.lock_outline,
                    value: _pass,
                    obscure: true,
                    focusNode: _passFocus,
                    onChanged: (v) {
                      setState(() => _pass = v);
                      _buttonFocus.requestFocus();
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(_error!,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      focusNode: _buttonFocus,
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.5))
                          : const Text('Entrar'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Este app é apenas um reprodutor e não fornece nenhum '
                    'canal ou conteúdo. Use somente listas que você tem '
                    'direito de acessar.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
