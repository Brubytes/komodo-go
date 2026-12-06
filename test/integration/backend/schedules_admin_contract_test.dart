import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/admin/data/repositories/admin_repository.dart';
import 'package:komodo_go/features/schedules/data/repositories/schedule_repository.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Schedules & Admin (real backend)',
    () {
      late KomodoApiClient client;
      late ScheduleRepository scheduleRepository;
      late AdminRepository adminRepository;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        scheduleRepository = ScheduleRepository(client);
        adminRepository = AdminRepository(client);
      });

      test('listSchedules returns built-in schedules', () async {
        final schedules = _expectRight(
          await scheduleRepository.listSchedules(),
        );
        expect(schedules, isNotEmpty);
        expect(schedules.first.name, isNotEmpty);
      });

      test('core info, TOML export, clear repo cache, and DB backup', () async {
        final info = _expectRight(await adminRepository.getCoreInfo());
        expect(info.publicKey, isNotEmpty);

        final toml = _expectRight(
          await adminRepository.exportAllResourcesToToml(),
        );
        expect(toml, isNotEmpty);

        _expectRight(await adminRepository.clearRepoCache());
        _expectRight(await adminRepository.backupCoreDatabase());
      });

      test('onboarding key create/toggle/delete roundtrip', () async {
        final token = _randomToken(Random());
        final created = _expectRight(
          await adminRepository.createOnboardingKey(
            name: 'contract-ob-$token',
          ),
        );
        final pub = created.created.publicKey;
        expect(created.privateKey, isNotEmpty);
        expect(pub, isNotEmpty);

        try {
          final listed = _expectRight(
            await adminRepository.listOnboardingKeys(),
          );
          expect(listed.any((k) => k.publicKey == pub), isTrue);

          final updated = _expectRight(
            await adminRepository.updateOnboardingKey(
              publicKey: pub,
              enabled: false,
            ),
          );
          expect(updated.enabled, isFalse);
        } finally {
          _expectRight(await adminRepository.deleteOnboardingKey(pub));
        }
      });

      test('service user, API key, and user group CRUD roundtrip', () async {
        final token = _randomToken(Random());
        final group = _expectRight(
          await adminRepository.createUserGroup('contract-grp-$token'),
        );
        try {
          final groups = _expectRight(await adminRepository.listUserGroups());
          expect(groups.any((g) => g.id == group.id), isTrue);
        } finally {
          _expectRight(await adminRepository.deleteUserGroup(group.id));
        }

        final user = _expectRight(
          await adminRepository.createServiceUser(
            username: 'contract-bot-$token',
            description: 'Contract test bot',
          ),
        );
        try {
          _expectRight(
            await adminRepository.updateUserBasePermissions(
              userId: user.id,
              createServerPermissions: true,
              createBuildPermissions: true,
            ),
          );
          final updated = _expectRight(
            await adminRepository.listUsers(),
          ).firstWhere((u) => u.id == user.id);
          expect(updated.createServerPermissions, isTrue);
          expect(updated.createBuildPermissions, isTrue);

          final secret = _expectRight(
            await adminRepository.createApiKeyForServiceUser(
              userId: user.id,
              name: 'contract-token',
            ),
          );
          expect(secret.key, isNotEmpty);
          expect(secret.secret, isNotEmpty);

          final keys = _expectRight(
            await adminRepository.listApiKeysForServiceUser(user.id),
          );
          expect(keys.any((k) => k.key == secret.key), isTrue);

          _expectRight(
            await adminRepository.deleteApiKeyForServiceUser(secret.key),
          );
        } finally {
          _expectRight(await adminRepository.deleteUser(user.id));
        }
      });
    },
    skip: missingConfigReason ?? config?.skipReason(),
  );
}

T _expectRight<T>(Either<Failure, T> result) =>
    result.fold((f) => fail('Expected success, got $f'), (v) => v);

String _randomToken(Random random) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
}
