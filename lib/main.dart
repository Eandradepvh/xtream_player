import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'player/live_player.dart';
import 'player/media_kit_player.dart';
import 'storage.dart';

/// Entrada do app para Android e Android TV.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  PlatformConfig.createPlayer = MediaKitLivePlayer.new;
  final account = await AccountStorage.load();
  runApp(XtreamPlayerApp(initialAccount: account));
}
