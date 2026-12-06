import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/transport_base_url.dart';

void main() {
  group('normalizeTransportBaseUrl', () {
    test('adds https when no scheme is given', () {
      expect(
        normalizeTransportBaseUrl('komodo.example.com'),
        'https://komodo.example.com',
      );
      expect(
        normalizeTransportBaseUrl(' komodo.example.com:9120/base '),
        'https://komodo.example.com:9120/base',
      );
    });

    test('keeps http and https URLs unchanged', () {
      expect(
        normalizeTransportBaseUrl('http://10.0.0.2:9120'),
        'http://10.0.0.2:9120',
      );
      expect(
        normalizeTransportBaseUrl('https://komodo.example.com/k/'),
        'https://komodo.example.com/k/',
      );
    });

    test('returns empty input as empty', () {
      expect(normalizeTransportBaseUrl('   '), '');
    });
  });
}
