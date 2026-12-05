import 'package:flutter/material.dart';

import '../models.dart';
import '../xtream_api.dart';

/// Mostra o guia de programação (EPG) de um canal.
Future<void> showEpgSheet(
    BuildContext context, XtreamApi api, Channel channel) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.of(ctx).size.height * 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Guia: ${channel.name}',
                style: Theme.of(ctx).textTheme.titleLarge),
          ),
          Expanded(
            child: FutureBuilder<List<EpgEntry>>(
              future: api.getShortEpg(channel.streamId, limit: 30),
              builder: (ctx, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data ?? const <EpgEntry>[];
                if (snap.hasError || list.isEmpty) {
                  return const Center(
                      child: Text('Sem guia de programação para este canal.'));
                }
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (ctx, i) => EpgTile(entry: list[i], autofocus: i == 0),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class EpgTile extends StatelessWidget {
  final EpgEntry entry;
  final bool autofocus;

  const EpgTile({super.key, required this.entry, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    final now = entry.isNow;
    return ListTile(
      autofocus: autofocus,
      selected: now,
      onTap: () {}, // deixa o item focável no controle remoto
      leading: SizedBox(
        width: 64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(hhmm(entry.start),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(ddmm(entry.start), style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
      title: Text(entry.title.isEmpty ? 'Sem título' : entry.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (now) ...[
            const SizedBox(height: 4),
            LinearProgressIndicator(value: entry.progress),
          ],
          if (entry.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(entry.description,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
      trailing: now ? const Chip(label: Text('AGORA')) : null,
    );
  }
}
