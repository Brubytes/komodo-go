import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/platform/user_certificates.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test.komodo_go/user_certificates');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> trusted;

  void answer(Future<Object?> Function() reply) =>
      messenger.setMockMethodCallHandler(channel, (call) {
        expect(call.method, 'list');
        return reply();
      });

  UserCertificates create({bool supported = true}) => UserCertificates(
    channel: channel,
    supported: supported,
    trust: (pem) {
      final text = String.fromCharCodes(pem);
      if (text == 'broken') throw const TlsException('bad certificate');
      trusted.add(text);
    },
  );

  setUp(() => trusted = []);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('trusts each installed CA once and picks up new ones', () async {
    var installed = ['one'];
    answer(() async => installed);
    final certificates = create();

    await certificates.load();
    installed = ['one', 'two'];
    await certificates.load();

    expect(trusted, ['one', 'two']);
  });

  test('skips an unusable certificate', () async {
    answer(() async => ['broken', 'good']);
    await create().load();
    expect(trusted, ['good']);
  });

  test('a failing platform changes nothing', () async {
    answer(() async => throw PlatformException(code: 'unavailable'));
    await create().load();
    messenger.setMockMethodCallHandler(channel, null);
    await create().load();
    expect(trusted, isEmpty);
  });

  test('does not ask platforms that need no help', () async {
    answer(() async => ['one']);
    await create(supported: false).load();
    expect(trusted, isEmpty);
  });
}
