import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player_avplay/video_player.dart';
import 'package:video_player_avplay/video_player_platform_interface.dart'
    show VideoFormat;

import '../xtream_api.dart';
import 'live_player.dart';

/// Implementação para TVs Samsung (Tizen) usando o player nativo AVPlay.
///
/// Este arquivo só é usado pelo `main_tizen.dart` e só compila no projeto
/// Tizen (que tem o pacote video_player_avplay).
class AvPlayLivePlayer implements LivePlayer {
  VideoPlayerController? _controller;
  final _buffering = ValueNotifier<bool>(true);
  final _error = ValueNotifier<String?>(null);
  final _version = ValueNotifier<int>(0); // redesenha a view ao trocar canal
  int _openId = 0;
  bool _disposed = false;

  @override
  ValueListenable<bool> get buffering => _buffering;

  @override
  ValueListenable<String?> get error => _error;

  @override
  Future<void> open(String url) async {
    final id = ++_openId;

    // A TV só tem um decodificador: libera o canal anterior primeiro.
    final old = _controller;
    _controller = null;
    _version.value++;
    await old?.dispose();
    if (_disposed || id != _openId) return;

    _error.value = null;
    _buffering.value = true;

    final c = VideoPlayerController.network(
      url,
      formatHint: url.endsWith('.m3u8') ? VideoFormat.hls : null,
      httpHeaders: const {'User-Agent': kUserAgent},
    );
    _controller = c;
    c.addListener(() => _onValue(c));

    try {
      await c.initialize();
      if (_disposed || id != _openId) return;
      await c.play();
      _version.value++;
    } catch (e) {
      if (!_disposed && id == _openId) {
        _error.value = '$e';
        _buffering.value = false;
      }
    }
  }

  void _onValue(VideoPlayerController c) {
    if (_disposed || c != _controller) return;
    final v = c.value;
    _buffering.value = !v.isInitialized || v.isBuffering;
    if (v.hasError) {
      _error.value = v.errorDescription;
      _buffering.value = false;
    }
  }

  @override
  Widget buildView(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _version,
      builder: (context, _, __) {
        final c = _controller;
        if (c == null || !c.value.isInitialized) {
          return const SizedBox.expand();
        }
        final ratio = c.value.aspectRatio;
        return Center(
          child: AspectRatio(
            aspectRatio: ratio > 0 ? ratio : 16 / 9,
            child: VideoPlayer(c),
          ),
        );
      },
    );
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _openId++;
    await _controller?.dispose();
    _controller = null;
    _buffering.dispose();
    _error.dispose();
    _version.dispose();
  }
}
