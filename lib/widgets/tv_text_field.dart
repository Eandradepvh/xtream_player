import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Envolve um campo de texto para funcionar com o controle remoto da TV:
/// - OK (ou Enter) no campo focado abre o teclado virtual;
/// - setas ↑/↓ levam ao campo/botão de cima ou de baixo.
///
/// No celular nada muda: o toque já abre o teclado normalmente.
class TvTextField extends StatelessWidget {
  final Widget child;

  const TvTextField({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.gameButtonA) {
          SystemChannels.textInput.invokeMethod<void>('TextInput.show');
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowDown) {
          primaryFocus?.focusInDirection(TraversalDirection.down);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowUp) {
          primaryFocus?.focusInDirection(TraversalDirection.up);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
