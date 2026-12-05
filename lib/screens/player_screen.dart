import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../models.dart';
import '../widgets/channel_list.dart';
import '../xtream_api.dart';

/// Player em tela cheia.
///
/// Controle remoto: ↑/↓ ou CH+/CH- trocam de canal, OK mostra/oculta as
/// informações, Voltar sai. No celular: toque mostra as informações e
/// deslizar para cima/baixo troca de canal.
class PlayerScreen extends StatefulWidget {
  final XtreamApi api;
  final List<Channel> channels;
  final int initialIndex;

  const PlayerScreen({
    super.key,
    required this.api,
    required this.channels,
    required this.initialIndex,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  // Player nativo do Android (ExoPlayer): usa o decodificador de hardware
  // da TV direto, com cores corretas e bem leve em TV Box.
  VideoPlayerController? _vc;
  int _generation = 0; // evita que um canal antigo sobrescreva o atual

  late int _index = widget.initialIndex;
  List<EpgEntry> _epg = const [];
  String? _error;
  bool _overlay = true;
  Timer? _hideTimer;

  Channel get _channel => widget.channels[_index];

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _play();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _vc?.removeListener(_onVideoChanged);
    _vc?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  Future<void> _play() async {
    final gen = ++_generation;
    setState(() {
      _error = null;
      _epg = const [];
    });
    _showOverlay();
    _loadEpg();

    final old = _vc;
    _vc = null;
    old?.removeListener(_onVideoChanged);
    await old?.dispose();
    if (gen != _generation || !mounted) return;

    final url = widget.api.liveUrl(_channel);
    final vc = VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: const {'User-Agent': kUserAgent},
      formatHint: url.endsWith('.m3u8') ? VideoFormat.hls : VideoFormat.other,
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: false),
      // SurfaceView do Android: o vídeo vai direto para a tela, sem
      // conversão de cor pelo Flutter (corrige pele azulada e lag).
      viewType: VideoViewType.platformView,
    );
    _vc = vc;
    vc.addListener(_onVideoChanged);
    try {
      await vc.initialize();
      if (gen != _generation) return;
      await vc.play();
    } catch (e) {
      if (gen != _generation || !mounted) return;
      setState(() => _error = '$e');
    }
    if (mounted) setState(() {});
  }

  void _onVideoChanged() {
    final v = _vc?.value;
    if (v == null || !mounted) return;
    if (v.hasError && _error != v.errorDescription) {
      setState(() => _error = v.errorDescription ?? 'Erro de reprodução');
    } else {
      setState(() {}); // atualiza indicador de carregamento
    }
  }

  Future<void> _loadEpg() async {
    final requested = _index;
    try {
      final list = await widget.api.getShortEpg(_channel.streamId, limit: 4);
      if (mounted && requested == _index) setState(() => _epg = list);
    } catch (_) {
      // Sem EPG: só não mostra o guia.
    }
  }

  void _zap(int delta) {
    final n = widget.channels.length;
    if (n < 2) return;
    _index = (_index + delta) % n;
    if (_index < 0) _index += n;
    _play();
  }

  void _showOverlay() {
    _hideTimer?.cancel();
    setState(() => _overlay = true);
    _hideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _overlay = false);
    });
  }

  void _toggleOverlay() {
    if (_overlay) {
      _hideTimer?.cancel();
      setState(() => _overlay = false);
    } else {
      _showOverlay();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.channelUp) {
      _zap(-1);
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.channelDown) {
      _zap(1);
    } else if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.info) {
      _toggleOverlay();
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _showOverlay();
    } else {
      return KeyEventResult.ignored; // Voltar etc. seguem o padrão
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _toggleOverlay,
          onVerticalDragEnd: (d) {
            final v = d.primaryVelocity ?? 0;
            if (v.abs() < 300) return;
            _zap(v < 0 ? 1 : -1);
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(child: _videoView()),
              if (_isBuffering && _error == null)
                const Center(child: CircularProgressIndicator()),
              if (_error != null) _errorView(),
              AnimatedOpacity(
                opacity: _overlay ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: IgnorePointer(ignoring: !_overlay, child: _infoOverlay()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _isBuffering {
    final v = _vc?.value;
    return v == null || !v.isInitialized || v.isBuffering;
  }

  Widget _videoView() {
    final vc = _vc;
    if (vc == null || !vc.value.isInitialized) return const SizedBox.shrink();
    final size = vc.value.size;
    if (size.width == 0 || size.height == 0) return VideoPlayer(vc);
    return AspectRatio(
      aspectRatio: size.width / size.height,
      child: VideoPlayer(vc),
    );
  }

  Widget _errorView() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(20),
        margin: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 40),
            const SizedBox(height: 8),
            const Text('Não foi possível reproduzir este canal.',
                style: TextStyle(color: Colors.white, fontSize: 16)),
            const SizedBox(height: 4),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _infoOverlay() {
    EpgEntry? now;
    EpgEntry? next;
    for (final e in _epg) {
      if (now == null && e.isNow) {
        now = e;
      } else if (e.start.isAfter(DateTime.now())) {
        next ??= e;
      }
    }
    const white = TextStyle(color: Colors.white);
    final c = _channel;

    // Botões de toque ficam fora do foco do controle remoto
    // para que ↑/↓ continuem trocando de canal na TV.
    return ExcludeFocus(
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    color: Colors.white,
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  IconButton(
                    color: Colors.white,
                    tooltip: 'Canal anterior',
                    icon: const Icon(Icons.keyboard_arrow_up),
                    onPressed: () => _zap(-1),
                  ),
                  IconButton(
                    color: Colors.white,
                    tooltip: 'Próximo canal',
                    icon: const Icon(Icons.keyboard_arrow_down),
                    onPressed: () => _zap(1),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black, Colors.transparent],
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ChannelLogo(url: c.icon, size: 64),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.number == null ? c.name : '${c.number}  ${c.name}',
                          style: white.copyWith(
                              fontSize: 22, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        if (now != null) ...[
                          Text(
                            '${hhmm(now.start)} – ${hhmm(now.end)}   ${now.title}',
                            style: white.copyWith(fontSize: 16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: 320,
                            child: LinearProgressIndicator(
                              value: now.progress,
                              backgroundColor: Colors.white24,
                            ),
                          ),
                        ] else
                          Text('Sem informação de programação',
                              style: white.copyWith(color: Colors.white60)),
                        if (next != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            'A seguir: ${hhmm(next.start)}  ${next.title}',
                            style: white.copyWith(color: Colors.white70),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
