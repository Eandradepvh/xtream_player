import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models.dart';
import '../storage.dart';
import '../xtream_api.dart';
import 'home_screen.dart';

/// Servidor fixo: o usuário só precisa digitar usuário e senha.
const String kServidorFixo = 'http://ttv.tv.br';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _user = '';
  String _pass = '';
  final _passFocus = FocusNode();
  final _buttonFocus = FocusNode();

  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _passFocus.dispose();
    _buttonFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_user.trim().isEmpty || _pass.isEmpty) {
      setState(() => _error = 'Preencha usuário e senha.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });

    final account = Account(
      server: Account.normalizeServer(kServidorFixo),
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
                  Text('Xtream Player',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text('Entre com seu usuário e senha',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 28),
                  TvInputTile(
                    label: 'Usuário',
                    icon: Icons.person_outline,
                    value: _user,
                    autofocus: true,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Campo pensado para o controle remoto da TV.
///
/// Na tela ele é um botão (as setas e o OK funcionam normalmente).
/// Ao apertar OK (ou tocar, no celular), abre uma janelinha com o
/// teclado para digitar. Ao confirmar, o valor volta para o campo.
class TvInputTile extends StatelessWidget {
  const TvInputTile({
    super.key,
    required this.label,
    required this.icon,
    required this.value,
    required this.onChanged,
    this.obscure = false,
    this.autofocus = false,
    this.focusNode,
  });

  final String label;
  final IconData icon;
  final String value;
  final ValueChanged<String> onChanged;
  final bool obscure;
  final bool autofocus;
  final FocusNode? focusNode;

  Future<void> _edit(BuildContext context) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _TextEntryDialog(
        label: label,
        initial: value,
        obscure: obscure,
      ),
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = value.isEmpty
        ? 'Aperte OK para digitar'
        : (obscure ? '•' * value.length : value);

    return OutlinedButton(
      focusNode: focusNode,
      autofocus: autofocus,
      onPressed: () => _edit(context),
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
        alignment: Alignment.centerLeft,
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
        side: WidgetStateProperty.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.focused)
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
              width: states.contains(WidgetState.focused) ? 3 : 1,
            )),
      ),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelSmall),
                const SizedBox(height: 2),
                Text(
                  shown,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: value.isEmpty
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.keyboard, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _TextEntryDialog extends StatefulWidget {
  const _TextEntryDialog({
    required this.label,
    required this.initial,
    required this.obscure,
  });

  final String label;
  final String initial;
  final bool obscure;

  @override
  State<_TextEntryDialog> createState() => _TextEntryDialogState();
}

class _TextEntryDialogState extends State<_TextEntryDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  late bool _hide = widget.obscure;

  @override
  void initState() {
    super.initState();
    // Garante que o teclado da TV apareça assim que a janela abrir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _confirm() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label),
      content: TextField(
        controller: _controller,
        focusNode: _focus,
        obscureText: _hide,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _confirm(),
        onTap: () => SystemChannels.textInput.invokeMethod('TextInput.show'),
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          suffixIcon: widget.obscure
              ? IconButton(
                  tooltip: _hide ? 'Mostrar' : 'Ocultar',
                  icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hide = !_hide),
                )
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _confirm, child: const Text('OK')),
      ],
    );
  }
}
