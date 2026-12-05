import 'package:flutter/material.dart';

import '../models.dart';
import '../screens/player_screen.dart';
import '../xtream_api.dart';
import 'epg_sheet.dart';
import 'tv_text_field.dart';

/// Lista de canais de uma categoria, com busca.
class ChannelList extends StatefulWidget {
  final XtreamApi api;
  final LiveCategory category;

  const ChannelList({super.key, required this.api, required this.category});

  @override
  State<ChannelList> createState() => _ChannelListState();
}

class _ChannelListState extends State<ChannelList> {
  late Future<List<Channel>> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = widget.api.getLiveStreams(categoryId: widget.category.id);
  }

  void _retry() => setState(() {
        _future = widget.api.getLiveStreams(categoryId: widget.category.id);
      });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Channel>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${snap.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: _retry, child: const Text('Tentar de novo')),
              ],
            ),
          );
        }
        final all = snap.data ?? const <Channel>[];
        final q = _query.toLowerCase();
        final channels = q.isEmpty
            ? all
            : all.where((c) => c.name.toLowerCase().contains(q)).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: TvTextField(
                child: TextField(
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Buscar em ${widget.category.name} (${all.length})',
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
                ),
              ),
            ),
            Expanded(
              child: channels.isEmpty
                  ? const Center(child: Text('Nenhum canal encontrado.'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: channels.length,
                      itemBuilder: (context, i) => _ChannelTile(
                        channel: channels[i],
                        onPlay: () => _open(channels, i),
                        onGuide: () =>
                            showEpgSheet(context, widget.api, channels[i]),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  void _open(List<Channel> channels, int index) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PlayerScreen(
        api: widget.api,
        channels: channels,
        initialIndex: index,
      ),
    ));
  }
}

class _ChannelTile extends StatelessWidget {
  final Channel channel;
  final VoidCallback onPlay;
  final VoidCallback onGuide;

  const _ChannelTile({
    required this.channel,
    required this.onPlay,
    required this.onGuide,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: ChannelLogo(url: channel.icon),
      title: Text(
        channel.number == null
            ? channel.name
            : '${channel.number}  ${channel.name}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: onPlay,
      onLongPress: onGuide,
      trailing: IconButton(
        tooltip: 'Guia de programação',
        icon: const Icon(Icons.event_note_outlined),
        onPressed: onGuide,
      ),
    );
  }
}

class ChannelLogo extends StatelessWidget {
  final String url;
  final double size;

  const ChannelLogo({super.key, required this.url, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(Icons.tv, size: size * 0.7);
    return SizedBox(
      width: size,
      height: size,
      child: url.isEmpty
          ? fallback
          : Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => fallback,
            ),
    );
  }
}
