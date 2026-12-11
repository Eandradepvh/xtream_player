import 'package:flutter/material.dart';

import '../models.dart';
import '../storage.dart';
import '../widgets/channel_list.dart';
import '../xtream_api.dart';
import 'login_screen.dart';
import 'recordings_screen.dart';

/// Tela principal: categorias de TV ao vivo + lista de canais.
/// Em telas largas (TV, tablet, celular deitado) mostra os dois painéis lado a lado.
class HomeScreen extends StatefulWidget {
  final Account account;

  const HomeScreen({super.key, required this.account});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final XtreamApi _api = XtreamApi(widget.account);

  List<LiveCategory> _categories = [];
  LiveCategory? _selected;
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
      await _api.login();
      final cats = await _api.getLiveCategories();
      if (!mounted) return;
      setState(() {
        _categories = [
          const LiveCategory(id: '', name: 'Todos os canais'),
          ...cats,
        ];
        _selected ??= _categories.first;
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

  Future<void> _refresh() async {
    _api.clearCache();
    setState(() => _selected = null);
    await _load();
  }

  Future<void> _logout() async {
    await AccountStorage.clear();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  void _showAccountInfo() {
    final ui = _api.userInfo;
    final exp = _api.expiresAt;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Minha conta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Servidor: ${widget.account.server}'),
            Text('Usuário: ${widget.account.username}'),
            Text('Status: ${ui['status'] ?? '-'}'),
            Text('Vencimento: ${exp == null ? 'ilimitado' : '${ddmm(exp)}/${exp.year}'}'),
            Text('Conexões: ${ui['active_cons'] ?? '-'} de ${ui['max_connections'] ?? '-'}'),
            Text('Formato do stream: ${_api.outputFormat}'),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('TV ao vivo'),
        actions: [
          IconButton(
            tooltip: 'Gravações',
            icon: const Icon(Icons.video_library_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => RecordingsScreen(api: _api),
            )),
          ),
          IconButton(
            tooltip: 'Atualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
          IconButton(
            tooltip: 'Minha conta',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: _loading || _error != null ? null : _showAccountInfo,
          ),
          IconButton(
            tooltip: 'Sair',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton(
                    autofocus: true,
                    onPressed: _load,
                    child: const Text('Tentar de novo'),
                  ),
                  OutlinedButton(
                    onPressed: _logout,
                    child: const Text('Trocar conta'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 720;
      if (!wide) {
        return _categoryList(onSelect: (cat) {
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: Text(cat.name)),
              body: ChannelList(api: _api, category: cat),
            ),
          ));
        });
      }
      return Row(
        children: [
          SizedBox(
            width: constraints.maxWidth * 0.3,
            child: _categoryList(
              onSelect: (cat) => setState(() => _selected = cat),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: _selected == null
                ? const SizedBox.shrink()
                : ChannelList(
                    key: ValueKey(_selected!.id),
                    api: _api,
                    category: _selected!,
                  ),
          ),
        ],
      );
    });
  }

  Widget _categoryList({required ValueChanged<LiveCategory> onSelect}) {
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _categories.length,
      itemBuilder: (context, i) {
        final cat = _categories[i];
        return ListTile(
          autofocus: i == 0,
          selected: cat.id == _selected?.id,
          leading: Icon(i == 0 ? Icons.apps : Icons.folder_outlined),
          title: Text(cat.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => onSelect(cat),
        );
      },
    );
  }
}
