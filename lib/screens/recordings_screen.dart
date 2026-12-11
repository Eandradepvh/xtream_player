import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models.dart';
import '../xtream_api.dart';

/// Lista as câmeras/canais que têm gravações (função NVR).
class RecordingsScreen extends StatefulWidget {
  final XtreamApi api;
  const RecordingsScreen({super.key, required this.api});

  @override
  State<RecordingsScreen> createState() => _RecordingsScreenState();
}

class _RecordingsScreenState extends State<RecordingsScreen> {
  List<RecCamera> _cams = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cams = await widget.api.getRecCameras();
      if (!mounted) return;
      setState(() {
        _cams = cams;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gravações'),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(autofocus: true, onPressed: _load, child: const Text('Tentar de novo')),
          ]),
        ),
      );
    }
    if (_cams.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Nenhuma gravação disponível ainda.\nGrave um canal e espere o primeiro bloco fechar.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _cams.length,
      itemBuilder: (context, i) {
        final c = _cams[i];
        return ListTile(
          autofocus: i == 0,
          leading: ChannelLogoOr(url: c.icon, fallback: Icons.videocam_outlined),
          title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => _RecordingListScreen(api: widget.api, camera: c),
          )),
        );
      },
    );
  }
}

/// Logo com ícone de reserva quando não há imagem.
class ChannelLogoOr extends StatelessWidget {
  final String url;
  final IconData fallback;
  const ChannelLogoOr({super.key, required this.url, required this.fallback});

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) return Icon(fallback);
    return SizedBox(
      width: 40,
      height: 40,
      child: Image.network(url, fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Icon(fallback)),
    );
  }
}

/// Lista os blocos gravados de uma câmera.
class _RecordingListScreen extends StatefulWidget {
  final XtreamApi api;
  final RecCamera camera;
  const _RecordingListScreen({required this.api, required this.camera});

  @override
  State<_RecordingListScreen> createState() => _RecordingListScreenState();
}

class _RecordingListScreenState extends State<_RecordingListScreen> {
  List<Recording> _recs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final recs = await widget.api.getRecordings(widget.camera.seriesId);
      if (!mounted) return;
      setState(() {
        _recs = recs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.camera.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Text(_error!, textAlign: TextAlign.center));
    }
    if (_recs.isEmpty) {
      return const Center(child: Text('Sem blocos gravados.'));
    }
    String? lastDay;
    final rows = <Widget>[];
    for (var i = 0; i < _recs.length; i++) {
      final r = _recs[i];
      if (r.day != lastDay) {
        lastDay = r.day;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(r.day,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
        ));
      }
      final dur = r.durationSecs > 0 ? ' · ${(r.durationSecs / 60).round()} min' : '';
      rows.add(ListTile(
        autofocus: i == 0,
        leading: const Icon(Icons.play_circle_outline),
        title: Text('${r.title}$dur'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => RecordingPlayerScreen(
            api: widget.api,
            url: widget.api.recordingUrl(r),
            title: '${widget.camera.name} · ${r.title}',
          ),
        )),
      ));
    }
    return ListView(children: rows);
  }
}

/// Player de uma gravação (arquivo). Marca d'água sempre ligada.
class RecordingPlayerScreen extends StatefulWidget {
  final XtreamApi api;
  final String url;
  final String title;
  const RecordingPlayerScreen({
    super.key,
    required this.api,
    required this.url,
    required this.title,
  });

  @override
  State<RecordingPlayerScreen> createState() => _RecordingPlayerScreenState();
}

class _RecordingPlayerScreenState extends State<RecordingPlayerScreen> {
  VideoPlayerController? _vc;
  String? _error;
  bool _overlay = true;
  Timer? _hideTimer;

  // Marca d'água (usuário + hora), muda de posição.
  Timer? _wmTimer;
  String _wmText = '';
  Alignment _wmAlign = const Alignment(-0.9, -0.9);
  int _wmTick = 0;
  final _rnd = Random();

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _open();
    _updateWatermark();
    _wmTimer = Timer.periodic(const Duration(seconds: 1), (_) => _updateWatermark());
    _scheduleHide();
  }

  Future<void> _open() async {
    try {
      final vc = VideoPlayerController.networkUrl(
        Uri.parse(widget.url),
        httpHeaders: const {'User-Agent': kUserAgent},
      );
      await vc.initialize();
      if (!mounted) {
        await vc.dispose();
        return;
      }
      setState(() => _vc = vc);
      await vc.play();
    } catch (e) {
      if (mounted) setState(() => _error = 'Não foi possível abrir a gravação.');
    }
  }

  void _updateWatermark() {
    final n = DateTime.now();
    String two(int x) => x.toString().padLeft(2, '0');
    final t = '${two(n.hour)}:${two(n.minute)}:${two(n.second)}';
    _wmTick++;
    if (_wmTick % 20 == 1) {
      _wmAlign = Alignment(_rnd.nextDouble() * 1.7 - 0.85, _rnd.nextDouble() * 1.7 - 0.85);
    }
    if (mounted) setState(() => _wmText = '${widget.api.account.username} · $t');
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _overlay = false);
    });
  }

  void _toggleOverlay() {
    setState(() => _overlay = !_overlay);
    if (_overlay) _scheduleHide();
  }

  void _togglePlay() {
    final vc = _vc;
    if (vc == null) return;
    setState(() => vc.value.isPlaying ? vc.pause() : vc.play());
    _scheduleHide();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _wmTimer?.cancel();
    _hideTimer?.cancel();
    _vc?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vc = _vc;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleOverlay,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (vc != null && vc.value.isInitialized)
              Center(
                child: AspectRatio(
                  aspectRatio: vc.value.aspectRatio == 0 ? 16 / 9 : vc.value.aspectRatio,
                  child: VideoPlayer(vc),
                ),
              ),
            if (_error == null && (vc == null || !vc.value.isInitialized))
              const Center(child: CircularProgressIndicator()),
            if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white)),
                ),
              ),
            // marca d'água sempre visível nas gravações
            Positioned.fill(child: _watermark()),
            AnimatedOpacity(
              opacity: _overlay ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: IgnorePointer(ignoring: !_overlay, child: _controls()),
            ),
          ],
        ),
      ),
    );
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

  Widget _controls() {
    final vc = _vc;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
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
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ],
          ),
        ),
        const Spacer(),
        if (vc != null && vc.value.isInitialized)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: vc,
              builder: (_, value, __) {
                final pos = value.position;
                final dur = value.duration;
                return Row(
                  children: [
                    IconButton(
                      iconSize: 42,
                      icon: Icon(value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                          color: Colors.white),
                      onPressed: _togglePlay,
                    ),
                    Text(_fmt(pos), style: const TextStyle(color: Colors.white)),
                    Expanded(
                      child: Slider(
                        value: pos.inSeconds.toDouble().clamp(0, dur.inSeconds.toDouble()),
                        max: dur.inSeconds.toDouble() <= 0 ? 1 : dur.inSeconds.toDouble(),
                        onChanged: (v) {
                          vc.seekTo(Duration(seconds: v.round()));
                          _scheduleHide();
                        },
                      ),
                    ),
                    Text(_fmt(dur), style: const TextStyle(color: Colors.white)),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  String _fmt(Duration d) {
    String two(int x) => x.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}
