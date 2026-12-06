import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/procedures/data/models/procedure_execution_catalog.dart';
import 'package:komodo_go/features/procedures/data/repositories/procedure_repository.dart';
import 'package:komodo_go/features/servers/data/repositories/server_repository.dart';
import 'package:komodo_go/shared/resources/data/resource_management_repository.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';

import '../../support/backend_test_config.dart';
import '../../support/backend_test_helpers.dart';

void main() {
  final config = BackendTestConfig.fromEnvironment();
  final missingConfigReason = config == null
      ? 'Set KOMODO_TEST_BASE_URL, KOMODO_TEST_API_KEY, and '
            'KOMODO_TEST_API_SECRET to run backend tests.'
      : null;

  group(
    'Procedure stage editing (real backend)',
    () {
      late KomodoApiClient client;
      late ResourceManagementRepository mgmtRepo;
      late ProcedureRepository procedureRepo;
      late ServerRepository serverRepo;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        mgmtRepo = ResourceManagementRepository(client);
        procedureRepo = ProcedureRepository(client);
        serverRepo = ServerRepository(client);
      });

      test(
        'adds, updates, reorders, and disables stages via UpdateProcedure',
        () async {
          final servers = _expectRight(await serverRepo.listServers());
          expect(servers, isNotEmpty);
          final serverId = servers.first.id;

          final token = _randomToken(Random());
          final created = _expectRight(
            await mgmtRepo.create(
              kind: ResourceKind.procedures,
              name: 'contract-stages-$token',
              config: const {},
            ),
          );

          try {
            final stages = [
              ProcedureStage(
                name: 'Backup & Prune',
                executions: [
                  const EnabledExecution(
                    execution: {
                      'type': 'BackupCoreDatabase',
                      'params': <String, dynamic>{},
                    },
                  ),
                  EnabledExecution(
                    execution: {
                      'type': 'PruneSystem',
                      'params': {'server': serverId},
                    },
                  ),
                ],
              ),
              const ProcedureStage(
                name: 'Cooldown',
                enabled: false,
                executions: [
                  EnabledExecution(
                    enabled: false,
                    execution: {
                      'type': 'Sleep',
                      'params': {'duration_ms': 2500},
                    },
                  ),
                ],
              ),
            ];

            final updated = _expectRight(
              await procedureRepo.updateProcedureConfig(
                procedureId: created.id,
                partialConfig: {'stages': serializeProcedureStages(stages)},
              ),
            );
            expect(updated.config.stages, hasLength(2));
            expect(updated.config.stages[0].name, 'Backup & Prune');
            expect(updated.config.stages[0].executions, hasLength(2));
            expect(updated.config.stages[1].name, 'Cooldown');
            expect(updated.config.stages[1].enabled, isFalse);

            // Reorder stages and reload from server
            final reordered = [stages[1].copyWith(enabled: true), stages[0]];
            _expectRight(
              await procedureRepo.updateProcedureConfig(
                procedureId: created.id,
                partialConfig: {'stages': serializeProcedureStages(reordered)},
              ),
            );

            final reloaded = _expectRight(
              await procedureRepo.getProcedure(created.id),
            );
            expect(reordered.length, reloaded.config.stages.length);
            expect(reloaded.config.stages[0].name, 'Cooldown');
            expect(reloaded.config.stages[0].enabled, isTrue);
            expect(reloaded.config.stages[1].name, 'Backup & Prune');
          } finally {
            await mgmtRepo.delete(
              kind: ResourceKind.procedures,
              id: created.id,
            );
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
