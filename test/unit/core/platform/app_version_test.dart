import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/platform/app_version.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppVersion', () {
    test('formats display and shortDisplay cleanly', () {
      const v1 = AppVersion(version: '0.8.1', buildNumber: '13');
      expect(v1.display, 'v0.8.1 (13)');
      expect(v1.shortDisplay, 'v0.8.1');

      const v2 = AppVersion(version: 'v1.0.0', buildNumber: '');
      expect(v2.display, 'v1.0.0');
      expect(v2.shortDisplay, 'v1.0.0');
    });

    test('loadAppVersion parses platform channel response', () async {
      const channel = MethodChannel('test.komodo_go/app_version');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'getVersion');
            return <String, String>{'version': '0.8.2', 'buildNumber': '14'};
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final version = await loadAppVersion(channel: channel);
      expect(version, const AppVersion(version: '0.8.2', buildNumber: '14'));
    });

    test('loadAppVersion returns null when plugin is unavailable', () async {
      const channel = MethodChannel('test.komodo_go/app_version_missing');
      final version = await loadAppVersion(channel: channel);
      expect(version, isNull);
    });
  });
}
