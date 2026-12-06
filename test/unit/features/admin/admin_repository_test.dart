import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/admin/data/repositories/admin_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

T _right<T>(Either<Failure, T> result) =>
    result.fold((f) => fail('Expected Right, got $f'), (v) => v);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRpcRequest());
  });

  group('AdminRepository', () {
    late _MockApiClient client;
    late AdminRepository repository;

    setUp(() {
      client = _MockApiClient();
      repository = AdminRepository(client);
    });

    RpcRequest<dynamic> capRead() =>
        verify(() => client.read(captureAny())).captured.single
            as RpcRequest<dynamic>;
    RpcRequest<dynamic> capWrite() =>
        verify(() => client.write(captureAny())).captured.single
            as RpcRequest<dynamic>;
    RpcRequest<dynamic> capExec() =>
        verify(() => client.execute(captureAny())).captured.single
            as RpcRequest<dynamic>;

    test(
      'updateUserBasePermissions sends create_servers / create_builds',
      () async {
        when(() => client.write(any())).thenAnswer((_) async => null);

        _right(
          await repository.updateUserBasePermissions(
            userId: 'u-1',
            createServerPermissions: true,
            createBuildPermissions: false,
          ),
        );

        final req = capWrite();
        expect(req.type, 'UpdateUserBasePermissions');
        expect(req.params, {
          'user_id': 'u-1',
          'create_servers': true,
          'create_builds': false,
        });
      },
    );

    test(r'parses users (with $oid) and user groups', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {
            '_id': {r'$oid': 'u-1'},
            'username': 'ci-bot',
            'enabled': true,
            'admin': false,
            'config': {
              'type': 'Service',
              'data': {'description': 'CI runner'},
            },
          },
        ],
      );

      final users = _right(await repository.listUsers());
      expect(users.single.id, 'u-1');
      expect(users.single.isServiceUser, isTrue);
      expect(users.single.serviceDescription, 'CI runner');
      expect(capRead().type, 'ListUsers');

      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {
            '_id': {r'$oid': 'g-1'},
            'name': 'Ops',
            'everyone': false,
            'users': ['u-1'],
          },
        ],
      );
      final groups = _right(await repository.listUserGroups());
      expect(groups.single.id, 'g-1');
      expect(groups.single.users, ['u-1']);
      expect(capRead().type, 'ListUserGroups');
    });

    test(
      'onboarding keys CRUD and server key rotation send expected RPCs',
      () async {
        when(() => client.write(any())).thenAnswer(
          (_) async => {
            'private_key': 'O_secret_O',
            'created': {
              'public_key': 'MCowPubKey',
              'name': 'eu-nodes',
              'enabled': true,
            },
          },
        );
        final created = _right(
          await repository.createOnboardingKey(
            name: 'eu-nodes',
            createBuilder: true,
          ),
        );
        expect(created.privateKey, 'O_secret_O');
        expect(created.created.publicKey, 'MCowPubKey');
        final createReq = capWrite();
        expect(createReq.type, 'CreateOnboardingKey');
        expect(
          (createReq.params as Map<String, dynamic>)['create_builder'],
          isTrue,
        );

        when(() => client.write(any()))
            .thenAnswer((_) async => <String, dynamic>{});
        _right(await repository.rotateServerKeys('srv-1'));
        expect(capWrite().type, 'RotateServerKeys');

        when(() => client.execute(any()))
            .thenAnswer((_) async => <String, dynamic>{});
        _right(await repository.rotateAllServerKeys());
        expect(capExec().type, 'RotateAllServerKeys');
      },
    );

    test('core info, backup, clear cache, and TOML export', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => {
          'title': 'Komodo Core',
          'monitoring_interval': '15-sec',
          'public_key': 'MCowCorePub',
          'default_pagination_limit': 50,
        },
      );
      final info = _right(await repository.getCoreInfo());
      expect(info.title, 'Komodo Core');
      expect(info.publicKey, 'MCowCorePub');
      expect(capRead().type, 'GetCoreInfo');

      when(() => client.read(any())).thenAnswer(
        (_) async => {'toml': '[[server]]\nname = "a"'},
      );
      final toml = _right(await repository.exportAllResourcesToToml());
      expect(toml, contains('[[server]]'));
      expect(capRead().type, 'ExportAllResourcesToToml');

      when(() => client.execute(any()))
          .thenAnswer((_) async => <String, dynamic>{});
      _right(await repository.backupCoreDatabase());
      expect(capExec().type, 'BackupCoreDatabase');

      _right(await repository.clearRepoCache());
      expect(capExec().type, 'ClearRepoCache');
    });
  });
}
