import 'package:flutter/material.dart';

import 'app.dart';
import 'player/avplay_player.dart';
import 'player/live_player.dart';
import 'storage.dart';
import 'xtream_api.dart';

/// Entrada do app para TVs Samsung (Tizen).
/// O configurar_samsung.bat copia este arquivo como lib/main.dart do projeto Tizen.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PlatformConfig.createPlayer = AvPlayLivePlayer.new;
  PlatformConfig.controlsSystemUi = false;
  // O AVPlay da Samsung trabalha melhor com HLS.
  XtreamApi.preferredFormat = 'm3u8';
  final account = await AccountStorage.load();
  runApp(XtreamPlayerApp(initialAccount: account));
}
