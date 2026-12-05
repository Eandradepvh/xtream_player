import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../xtream_api.dart';
import 'live_player.dart';

/// Implementação para Android / Android TV usando media_kit (libmpv).
class MediaKitLivePlayer implements LivePlayer {
  final Player _player = Player();
  late final VideoController _controller = VideoController(_player);
  final _buffering = ValueNotifier<bool>(true);
  final _error = ValueNotifier<String?>(null);
  final List<StreamSubscription<dynamic>> _subs = [];

  MediaKitLivePlayer() {
    _subs.add(_player.stream.buffering.listen((b) => _buffering.value = b));
    _subs.add(_player.stream.error.listen((e) => _error.value = e));
    _subs.add(_player.stream.playing.listen((playing) {
      if (playing) _error.value = null;
    }));
  }

  @override
  ValueListenable<bool> get buffering => _buffering;

  @override
  ValueListenable<String?> get error => _error;

  @override
  Future<void> open(String url) async {
    _error.value = null;
    _buffering.value = true;
    await _player.open(Media(url, httpHeaders: const {'User-Agent': kUserAgent}));
  }

  @override
  Widget buildView(BuildContext context) => Video(
        controller: _controller,
        controls: NoVideoControls,
        fit: BoxFit.contain,
      );

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _player.dispose();
    _buffering.dispose();
    _error.dispose();
  }
}
