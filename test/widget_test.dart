import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xtream_player/models.dart';

void main() {
  test('normaliza o endereço do servidor', () {
    expect(Account.normalizeServer('host.com:8080/'), 'http://host.com:8080');
    expect(Account.normalizeServer(' https://a.b '), 'https://a.b');
  });

  test('lê EPG com título em base64', () {
    final e = EpgEntry.tryParse({
      'title': base64.encode(utf8.encode('Jornal')),
      'description': '',
      'start_timestamp': '1700000000',
      'stop_timestamp': '1700003600',
    });
    expect(e, isNotNull);
    expect(e!.title, 'Jornal');
    expect(e.end.difference(e.start).inMinutes, 60);
  });

  test('ignora canal sem stream_id', () {
    expect(Channel.tryParse({'name': 'X'}), isNull);
    expect(Channel.tryParse({'stream_id': '12', 'name': 'A'})!.streamId, 12);
  });
}
