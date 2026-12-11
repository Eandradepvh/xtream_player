import 'dart:convert';

/// Credenciais de uma conta Xtream Codes.
class Account {
  final String server; // ex.: http://meuservidor.com:8080
  final String username;
  final String password;

  const Account({
    required this.server,
    required this.username,
    required this.password,
  });

  Map<String, dynamic> toJson() =>
      {'server': server, 'username': username, 'password': password};

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        server: j['server'] as String,
        username: j['username'] as String,
        password: j['password'] as String,
      );

  /// Aceita "host:porta", "http://host:porta/" etc. e devolve "http://host:porta".
  static String normalizeServer(String input) {
    var s = input.trim();
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'http://$s';
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }
}

class LiveCategory {
  final String id; // vazio = todos os canais
  final String name;

  const LiveCategory({required this.id, required this.name});

  factory LiveCategory.fromJson(Map<String, dynamic> j) => LiveCategory(
        id: '${j['category_id'] ?? ''}',
        name: '${j['category_name'] ?? 'Sem nome'}',
      );
}

class Channel {
  final int streamId;
  final int? number;
  final String name;
  final String icon;
  final String categoryId;
  final String epgChannelId;

  /// true = canal com gravação (NVR) ligada. Usado para mostrar a marca
  /// d'água só nesses canais.
  final bool record;

  const Channel({
    required this.streamId,
    required this.number,
    required this.name,
    required this.icon,
    required this.categoryId,
    required this.epgChannelId,
    this.record = false,
  });

  static Channel? tryParse(Map<String, dynamic> j) {
    final id = int.tryParse('${j['stream_id']}');
    if (id == null) return null;
    return Channel(
      streamId: id,
      number: int.tryParse('${j['num']}'),
      name: '${j['name'] ?? 'Canal $id'}'.trim(),
      icon: '${j['stream_icon'] ?? ''}'.trim(),
      categoryId: '${j['category_id'] ?? ''}',
      epgChannelId: '${j['epg_channel_id'] ?? ''}',
      record: '${j['record'] ?? 0}' == '1',
    );
  }
}

/// Uma câmera/canal que possui gravações (entregue pela API como "série" rec).
class RecCamera {
  final int seriesId;
  final String name;
  final String icon;

  const RecCamera({required this.seriesId, required this.name, required this.icon});

  static RecCamera? tryParse(Map<String, dynamic> j) {
    final id = int.tryParse('${j['series_id']}');
    if (id == null) return null;
    return RecCamera(
      seriesId: id,
      name: '${j['name'] ?? 'Câmera $id'}'.trim(),
      icon: '${j['cover'] ?? ''}'.trim(),
    );
  }
}

/// Um bloco gravado (entregue pela API como "episódio" de uma série rec).
class Recording {
  final int episodeId;
  final String title; // ex.: "14:00–14:30"
  final String day; // ex.: "11/12/2026"
  final int durationSecs;
  final String ext; // normalmente "mp4"

  const Recording({
    required this.episodeId,
    required this.title,
    required this.day,
    required this.durationSecs,
    required this.ext,
  });

  static Recording? tryParse(Map<String, dynamic> j) {
    final id = int.tryParse('${j['id']}');
    if (id == null) return null;
    final info = (j['info'] is Map) ? Map<String, dynamic>.from(j['info'] as Map) : const {};
    final plot = '${info['plot'] ?? ''}'.trim(); // "DD/MM/AAAA HH:MM"
    final day = plot.contains(' ') ? plot.split(' ').first : plot;
    return Recording(
      episodeId: id,
      title: '${j['title'] ?? ''}'.trim(),
      day: day,
      durationSecs: int.tryParse('${info['duration_secs'] ?? 0}') ?? 0,
      ext: '${j['container_extension'] ?? 'mp4'}'.trim(),
    );
  }
}

class EpgEntry {
  final String title;
  final String description;
  final DateTime start;
  final DateTime end;

  const EpgEntry({
    required this.title,
    required this.description,
    required this.start,
    required this.end,
  });

  bool get isNow {
    final now = DateTime.now();
    return !now.isBefore(start) && now.isBefore(end);
  }

  /// Progresso de 0 a 1 do programa atual.
  double get progress {
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    final done = DateTime.now().difference(start).inSeconds;
    return (done / total).clamp(0.0, 1.0);
  }

  static EpgEntry? tryParse(Map<String, dynamic> j) {
    final start = _time(j['start_timestamp'], j['start']);
    final end = _time(j['stop_timestamp'], j['end'] ?? j['stop']);
    if (start == null || end == null) return null;
    return EpgEntry(
      title: _b64(j['title']),
      description: _b64(j['description']),
      start: start,
      end: end,
    );
  }

  // A API Xtream envia título e descrição em base64.
  static String _b64(dynamic v) {
    final s = '${v ?? ''}';
    if (s.isEmpty) return '';
    try {
      return utf8.decode(base64.decode(s)).trim();
    } catch (_) {
      return s;
    }
  }

  static DateTime? _time(dynamic timestamp, dynamic text) {
    final ts = int.tryParse('${timestamp ?? ''}');
    if (ts != null) {
      return DateTime.fromMillisecondsSinceEpoch(ts * 1000, isUtc: true)
          .toLocal();
    }
    if (text == null) return null;
    return DateTime.tryParse('$text');
  }
}

String hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String ddmm(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
