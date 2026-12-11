import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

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

  // Vigia: se a imagem parar (fim do loop do canal, queda de conexão),
  // reconecta sozinho em vez de ficar na tela preta.
  Timer? _watchdog;
  int _playingSecs = 0;
  int _stalledSecs = 0;
  int _retries = 0;
  bool _reconnectPending = false;
  int _fmtIndex = 0; // índice em api.outputFormats (m3u8, depois ts)
  static const _checkEvery = Duration(seconds: 2);
  static const _stallLimitSecs = 8;
  static const _startLimitSecs = 20;
  bool _started = false;
  static const _maxRetries = 5;

  // Marca d'água anti-pirataria: usuário + hora sobre o vídeo, mudando de posição.
  Timer? _wmTimer;
  String _wmText = '';
  Alignment _wmAlign = const Alignment(-0.9, -0.9);
  int _wmTick = 0;
  final _rnd = Random();

  Channel get _channel => widget.channels[_index];

  @override
  void initState() {
    super.initState();
    // Sem isso, celular e TV entram em espera no meio do vídeo.
    WakelockPlus.enable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _play();
    _watchdog = Timer.periodic(_checkEvery, (_) => _checkStall());
    _updateWatermark();
    _wmTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateWatermark());
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _watchdog?.cancel();
    _wmTimer?.cancel();
    _hideTimer?.cancel();
    _vc?.removeListener(_onVideoChanged);
    _vc?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  Future<void> _play({bool reconnect = false}) async {
    final gen = ++_generation;
    _reconnectPending = false;
    _stalledSecs = 0;
    _started = false;
    _playingSecs = 0;
    if (!reconnect) {
      _retries = 0;
      _fmtIndex = 0;
    }
    setState(() => _error = null);
    if (!reconnect) {
      setState(() => _epg = const []);
      _showOverlay();
      _loadEpg();
    }

    final old = _vc;
    _vc = null;
    old?.removeListener(_onVideoChanged);
    await old?.dispose();
    if (gen != _generation || !mounted) return;

    final formats = widget.api.outputFormats;
    final url = widget.api.liveUrl(_channel,
        format: formats[_fmtIndex.clamp(0, formats.length - 1)]);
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
      if (!_tryReconnect()) setState(() => _error = '$e');
    }
    if (mounted) setState(() {});
  }

  /// Reconecta o canal atual; devolve false quando já tentou demais.
  bool _tryReconnect() {
    if (_reconnectPending) return true; // já agendado
    // Se o formato atual não abriu nenhuma vez, tenta o próximo (m3u8 -> ts).
    final neverPlayed = !_started;
    if (neverPlayed && _fmtIndex < widget.api.outputFormats.length - 1) {
      _fmtIndex++;
      _reconnectPending = true;
      final gen = _generation;
      Future.microtask(() {
        _reconnectPending = false;
        if (mounted && gen == _generation) _play(reconnect: true);
      });
      return true;
    }
    if (_retries >= _maxRetries) return false;
    _retries++;
    _reconnectPending = true;
    final gen = _generation;
    // Pequena espera para o servidor reabrir o canal.
    Future.delayed(Duration(seconds: _retries == 1 ? 1 : 3), () {
      _reconnectPending = false;
      if (mounted && gen == _generation) _play(reconnect: true);
    });
    return true;
  }

  void _checkStall() {
    final v = _vc?.value;
    if (v == null || _error != null) return;
    // Em HLS ao vivo a posição do player é relativa ao trecho atual e quase
    // não muda; por isso olhamos o estado: tocando de fato ou preso carregando.
    final healthy =
        v.isInitialized && v.isPlaying && !v.isBuffering && !v.hasError;
    if (healthy) {
      _started = true;
      _stalledSecs = 0;
      _playingSecs += _checkEvery.inSeconds;
      if (_playingSecs >= 20) _retries = 0; // estável de novo
      return;
    }
    _playingSecs = 0;
    _stalledSecs += _checkEvery.inSeconds;
    // Parou sem estar carregando (stream "terminou", ex.: recomeço do loop):
    // o app nunca pausa sozinho, então reconecta já.
    if (_started && v.isInitialized && !v.isPlaying && !v.isBuffering) {
      _stalledSecs = _stallLimitSecs;
    }
    // Antes de a imagem começar, dá mais tempo (servidor lento para abrir).
    final limit = _started ? _stallLimitSecs : _startLimitSecs;
    if (_stalledSecs >= limit) {
      _stalledSecs = 0;
      if (!_tryReconnect()) {
        setState(() => _error = 'O canal parou de responder.');
      }
    }
  }



  void _onVideoChanged() {
    final v = _vc?.value;
    if (v == null || !mounted) return;
    if (v.hasError && _error != v.errorDescription) {
      if (_tryReconnect()) return;
      setState(() => _error = v.errorDescription ?? 'Erro de reprodução');
    } else if (_error != null && !v.hasError && v.isPlaying && !v.isBuffering) {
      // O vídeo voltou a tocar: some com a mensagem de erro.
      setState(() => _error = null);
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
              // marca d'água só em canais com gravação (NVR) ligada
              if (_channel.record) Positioned.fill(child: _watermark()),
            ],
          ),
        ),
      ),
    );
  }

  void _updateWatermark() {
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final t = '${two(n.hour)}:${two(n.minute)}:${two(n.second)}';
    _wmTick++;
    if (_wmTick % 20 == 1) {
      // reposiciona a cada ~20s para dificultar o corte
      _wmAlign = Alignment(_rnd.nextDouble() * 1.7 - 0.85, _rnd.nextDouble() * 1.7 - 0.85);
    }
    if (mounted) setState(() => _wmText = '${widget.api.account.username} · $t');
  }

  Widget _watermark() {
    return IgnorePointer(
      child: Align(
        alignment: _wmAlign,
        child: Text(
          _wmText,
          style: TextStyle(
            color: Colors.white.withOpacity(0.38),
            fontSize: 14,
            fontWeight: FontWeight.w600,
            shadows: const [Shadow(color: Colors.black87, blurRadius: 3, offset: Offset(0, 1))],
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
