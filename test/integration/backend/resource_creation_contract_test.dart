import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/alerters/data/repositories/alerter_repository.dart';
import 'package:komodo_go/shared/resources/data/resource_management_repository.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_metadata.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Resource creation, copy & metadata (real backend)',
    () {
      late KomodoApiClient client;
      late ResourceManagementRepository repo;
      late AlerterRepository alerterRepo;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        repo = ResourceManagementRepository(client);
        alerterRepo = AlerterRepository(client);
      });

      test(
        'creates, updates metadata, copies, and deletes Build/Repo/Sync/Alerter',
        () async {
          final token = _randomToken(Random());
          for (final kind in const [
            ResourceKind.builds,
            ResourceKind.repos,
            ResourceKind.syncs,
            ResourceKind.alerters,
          ]) {
            final name = 'contract-${kind.variant.toLowerCase()}-$token';
            final created = _expectRight(
              await repo.create(kind: kind, name: name, config: const {}),
            );
            String? copiedId;
            try {
              expect(created.id, isNotEmpty);
              expect(created.name, name);

              _expectRight(
                await repo.updateMetadata(
                  metadata: ResourceMetadata(
                    kind: kind,
                    id: created.id,
                    name: created.name,
                    description: '',
                    template: false,
                    tags: const [],
                  ),
                  draft: const ResourceMetadataDraft(
                    description: 'contract test description',
                    template: true,
                    tags: [],
                  ),
                ),
              );

              if (kind == ResourceKind.alerters) {
                final detail = _expectRight(
                  await alerterRepo.getAlerterDetail(
                    alerterIdOrName: created.id,
                  ),
                );
                expect(detail.description, 'contract test description');
                expect(detail.template, isTrue);
              }

              final copied = _expectRight(
                await repo.copyAndReturn(
                  kind: kind,
                  id: created.id,
                  name: '$name-copy',
                ),
              );
              copiedId = copied.id;
              expect(copied.id, isNot(created.id));
            } finally {
              if (copiedId != null) {
                await repo.delete(kind: kind, id: copiedId);
              }
              await repo.delete(kind: kind, id: created.id);
            }
          }
        },
      );

      test(
        'creates, updates metadata, copies, and deletes Builder (Server/Url/Aws)',
        () async {
          final token = _randomToken(Random());
          for (final builderType in const ['Server', 'Url', 'Aws']) {
            final name = 'contract-builder-${builderType.toLowerCase()}-$token';
            final created = _expectRight(
              await repo.create(
                kind: ResourceKind.builders,
                name: name,
                config: <String, dynamic>{
                  'type': builderType,
                  'params': <String, dynamic>{},
                },
              ),
            );
            String? copiedId;
            try {
              expect(created.id, isNotEmpty);
              _expectRight(
                await repo.updateMetadata(
                  metadata: ResourceMetadata(
                    kind: ResourceKind.builders,
                    id: created.id,
                    name: created.name,
                    description: '',
                    template: false,
                    tags: const [],
                  ),
                  draft: ResourceMetadataDraft(
                    description: '$builderType builder',
                    template: true,
                    tags: const [],
                  ),
                ),
              );
              final copied = _expectRight(
                await repo.copyAndReturn(
                  kind: ResourceKind.builders,
                  id: created.id,
                  name: '$name-copy',
                ),
              );
              copiedId = copied.id;
              expect(copied.id, isNot(created.id));
            } finally {
              if (copiedId != null) {
                await repo.delete(kind: ResourceKind.builders, id: copiedId);
              }
              await repo.delete(kind: ResourceKind.builders, id: created.id);
            }
          }
        },
      );
    },
    skip: missingConfigReason,
  );
}

T _expectRight<T>(Either<Failure, T> result) {
  return result.fold(
    (failure) => fail('Expected Right, got Left($failure)'),
    (value) => value,
  );
}

String _randomToken(Random random) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
}
