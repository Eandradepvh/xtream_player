import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    this.hint = 'Aperte OK para digitar',
    this.keyboardType,
    this.dialogHint,
  });

  final String label;
  final IconData icon;
  final String value;
  final ValueChanged<String> onChanged;
  final bool obscure;
  final bool autofocus;
  final FocusNode? focusNode;
  final String hint;
  final TextInputType? keyboardType;
  final String? dialogHint;

  Future<void> _edit(BuildContext context) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _TextEntryDialog(
        label: label,
        initial: value,
        obscure: obscure,
        keyboardType: keyboardType,
        hint: dialogHint,
      ),
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = value.isEmpty
        ? hint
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
    this.keyboardType,
    this.hint,
  });

  final TextInputType? keyboardType;
  final String? hint;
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
        keyboardType: widget.keyboardType,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _confirm(),
        onTap: () => SystemChannels.textInput.invokeMethod('TextInput.show'),
        decoration: InputDecoration(
          hintText: widget.hint,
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
