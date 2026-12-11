import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Altere se algum servidor bloquear o user-agent padrão.
const kUserAgent = 'XtreamPlayer/1.0 (Flutter; Android)';

class XtreamException implements Exception {
  final String message;
  XtreamException(this.message);
  @override
  String toString() => message;
}

/// Cliente da API Xtream Codes (player_api.php).
class XtreamApi {
  final Account account;
  final http.Client _client;

  /// Formato de saída do stream ao vivo: "ts" ou "m3u8".
  /// É ajustado no login conforme o que a conta permite.
  /// Formatos em ordem de preferência. HLS (m3u8) primeiro: avisa o player
  /// quando o canal recomeça (loop/troca de programa), sem travar a imagem.
  List<String> outputFormats = const ['m3u8', 'ts'];
  String get outputFormat => outputFormats.first;

  Map<String, dynamic> userInfo = const {};

  final Map<String, List<Channel>> _channelCache = {};

  XtreamApi(this.account, {http.Client? client})
      : _client = client ?? http.Client();

  Uri _uri(Map<String, String> params) =>
      Uri.parse('${account.server}/player_api.php').replace(queryParameters: {
        'username': account.username,
        'password': account.password,
        ...params,
      });

  Future<dynamic> _get(Map<String, String> params) async {
    final http.Response res;
    try {
      res = await _client
          .get(_uri(params), headers: {'User-Agent': kUserAgent})
          .timeout(const Duration(seconds: 25));
    } on TimeoutException {
      throw XtreamException('O servidor demorou demais para responder.');
    } catch (e) {
      throw XtreamException('Não foi possível conectar ao servidor.\n$e');
    }
    if (res.statusCode != 200) {
      throw XtreamException('O servidor respondeu com erro ${res.statusCode}.');
    }
    try {
      return jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
    } catch (_) {
      throw XtreamException('Resposta inválida do servidor.');
    }
  }

  /// Valida as credenciais e lê as informações da conta.
  Future<void> login() async {
    final data = await _get(const {});
    if (data is! Map || data['user_info'] is! Map) {
      throw XtreamException(
          'Este endereço não parece ser um servidor Xtream Codes.');
    }
    final ui = Map<String, dynamic>.from(data['user_info'] as Map);
    if ('${ui['auth']}' != '1') {
      throw XtreamException('Usuário ou senha inválidos.');
    }
    final status = '${ui['status'] ?? ''}';
    if (status.isNotEmpty && status.toLowerCase() != 'active') {
      throw XtreamException('Conta com status: $status.');
    }
    userInfo = ui;

    final formats = (ui['allowed_output_formats'] is List)
        ? (ui['allowed_output_formats'] as List).map((e) => '$e').toList()
        : <String>[];
    final ordered = <String>[
      if (formats.isEmpty || formats.contains('m3u8')) 'm3u8',
      if (formats.isEmpty || formats.contains('ts')) 'ts',
    ];
    outputFormats = ordered.isEmpty ? const ['m3u8', 'ts'] : ordered;
  }

  /// Data de vencimento da conta, se o servidor informar.
  DateTime? get expiresAt {
    final ts = int.tryParse('${userInfo['exp_date'] ?? ''}');
    if (ts == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(ts * 1000);
  }

  Future<List<LiveCategory>> getLiveCategories() async {
    final data = await _get({'action': 'get_live_categories'});
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((e) => LiveCategory.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// [categoryId] vazio = todos os canais.
  Future<List<Channel>> getLiveStreams({String categoryId = ''}) async {
    final cached = _channelCache[categoryId];
    if (cached != null) return cached;
    final data = await _get({
      'action': 'get_live_streams',
      if (categoryId.isNotEmpty) 'category_id': categoryId,
    });
    if (data is! List) return [];
    final list = data
        .whereType<Map>()
        .map((e) => Channel.tryParse(Map<String, dynamic>.from(e)))
        .whereType<Channel>()
        .toList();
    _channelCache[categoryId] = list;
    return list;
  }

  /// Guia (EPG) resumido de um canal.
  Future<List<EpgEntry>> getShortEpg(int streamId, {int limit = 10}) async {
    final data = await _get({
      'action': 'get_short_epg',
      'stream_id': '$streamId',
      'limit': '$limit',
    });
    if (data is! Map || data['epg_listings'] is! List) return [];
    final list = (data['epg_listings'] as List)
        .whereType<Map>()
        .map((e) => EpgEntry.tryParse(Map<String, dynamic>.from(e)))
        .whereType<EpgEntry>()
        .where((e) => e.end.isAfter(DateTime.now()))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return list;
  }

  void clearCache() => _channelCache.clear();

  String liveUrl(Channel c, {String? format}) {
    final u = Uri.encodeComponent(account.username);
    final p = Uri.encodeComponent(account.password);
    return '${account.server}/live/$u/$p/${c.streamId}.${format ?? outputFormat}';
  }

  /// Câmeras/canais que têm gravações (categoria "rec" nas séries).
  Future<List<RecCamera>> getRecCameras() async {
    final data = await _get({'action': 'get_series', 'category_id': 'rec'});
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .where((e) => '${e['category_id'] ?? ''}' == 'rec')
        .map((e) => RecCamera.tryParse(Map<String, dynamic>.from(e)))
        .whereType<RecCamera>()
        .toList();
  }

  /// Blocos gravados de uma câmera, do mais recente para o mais antigo.
  Future<List<Recording>> getRecordings(int seriesId) async {
    final data = await _get({'action': 'get_series_info', 'series_id': '$seriesId'});
    if (data is! Map || data['episodes'] is! Map) return [];
    final out = <Recording>[];
    (data['episodes'] as Map).forEach((_, arr) {
      if (arr is List) {
        for (final e in arr.whereType<Map>()) {
          final r = Recording.tryParse(Map<String, dynamic>.from(e));
          if (r != null) out.add(r);
        }
      }
    });
    out.sort((a, b) => b.episodeId.compareTo(a.episodeId)); // id cresce com o tempo
    return out;
  }

  String recordingUrl(Recording r) {
    final u = Uri.encodeComponent(account.username);
    final p = Uri.encodeComponent(account.password);
    return '${account.server}/series/$u/$p/${r.episodeId}.${r.ext}';
  }
}
