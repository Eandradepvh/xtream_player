import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Player de streams ao vivo, independente de plataforma.
///
/// Cada plataforma tem sua implementação:
/// - Android / Android TV: `media_kit_player.dart` (libmpv)
/// - Samsung Tizen:        `avplay_player.dart` (AVPlay nativo da Samsung)
///
/// O `main` de cada plataforma escolhe qual usar em [PlatformConfig].
abstract class LivePlayer {
  /// `true` enquanto o vídeo carrega ou bufferiza.
  ValueListenable<bool> get buffering;

  /// Mensagem de erro da reprodução atual, ou `null`.
  ValueListenable<String?> get error;

  /// Abre (ou troca para) a URL indicada e começa a tocar.
  Future<void> open(String url);

  /// Widget que mostra o vídeo.
  Widget buildView(BuildContext context);

  Future<void> dispose();
}

typedef LivePlayerFactory = LivePlayer Function();

/// Configurações definidas pelo `main` de cada plataforma.
class PlatformConfig {
  /// Cria o player da plataforma.
  static late LivePlayerFactory createPlayer;

  /// Se o app pode mexer na barra do sistema / orientação (celular).
  static bool controlsSystemUi = true;
}
