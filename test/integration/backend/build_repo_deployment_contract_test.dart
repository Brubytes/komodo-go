import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/builds/data/repositories/build_repository.dart';
import 'package:komodo_go/features/deployments/data/repositories/deployment_repository.dart';
import 'package:komodo_go/features/repos/data/repositories/repo_repository.dart';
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
    'Build, Repo & Deployment linking (real backend)',
    () {
      late KomodoApiClient client;
      late ResourceManagementRepository mgmtRepo;
      late BuildRepository buildRepo;
      late RepoRepository repoRepo;
      late DeploymentRepository deploymentRepo;

      setUp(() {
        client = buildTestClient(requireConfig(config), RpcRecorder());
        mgmtRepo = ResourceManagementRepository(client);
        buildRepo = BuildRepository(client);
        repoRepo = RepoRepository(client);
        deploymentRepo = DeploymentRepository(client);
      });

      test(
        'updates Build extended config, reads versions/stats, and links Deployment to Build',
        () async {
          final token = _randomToken(Random());
          final build = _expectRight(
            await mgmtRepo.create(
              kind: ResourceKind.builds,
              name: 'contract-build-ext-$token',
              config: const {},
            ),
          );
          final deployment = _expectRight(
            await mgmtRepo.create(
              kind: ResourceKind.deployments,
              name: 'contract-dep-link-$token',
              config: const {},
            ),
          );

          try {
            final updatedBuild = _expectRight(
              await buildRepo.updateBuildConfig(
                buildId: build.id,
                partialConfig: <String, dynamic>{
                  'git_provider': 'gitlab.com',
                  'git_account': 'ci-bot',
                  'image_registry': [
                    {
                      'domain': 'ghcr.io',
                      'account': 'ci-bot',
                      'organization': 'acme',
                    },
                  ],
                  'pre_build': {'path': '.', 'command': 'echo pre'},
                  'build_args': 'FOO=bar',
                  'secret_args': 'TOKEN=secret',
                  'labels': 'app=contract',
                  'dockerfile': 'FROM alpine:3.20\nRUN echo ok',
                },
              ),
            );
            expect(updatedBuild.config.gitProvider, 'gitlab.com');
            expect(updatedBuild.config.imageRegistry, hasLength(1));
            expect(updatedBuild.config.imageRegistry.first.domain, 'ghcr.io');
            expect(updatedBuild.config.preBuild.command.trim(), 'echo pre');
            expect(updatedBuild.config.buildArgs.trim(), 'FOO=bar');
            expect(updatedBuild.config.labels.trim(), 'app=contract');
            expect(updatedBuild.config.dockerfile, contains('FROM alpine'));

            final versions = _expectRight(
              await buildRepo.listBuildVersions(build.id),
            );
            expect(versions, isA<List<Object?>>());

            final stats = _expectRight(await buildRepo.getBuildMonthlyStats());
            expect(stats.days, isNotEmpty);

            final linkedDep = _expectRight(
              await deploymentRepo.updateDeploymentConfig(
                deploymentId: deployment.id,
                partialConfig: <String, dynamic>{
                  'image': {
                    'type': 'Build',
                    'params': {
                      'build_id': build.id,
                      'version': {'major': 0, 'minor': 0, 'patch': 0},
                    },
                  },
                },
              ),
            );
            expect(linkedDep.linkedBuildId, build.id);
          } finally {
            await mgmtRepo.delete(
              kind: ResourceKind.deployments,
              id: deployment.id,
            );
            await mgmtRepo.delete(kind: ResourceKind.builds, id: build.id);
          }
        },
      );

      test(
        'updates Repo on_clone, on_pull, environment, and env_file_path',
        () async {
          final token = _randomToken(Random());
          final repo = _expectRight(
            await mgmtRepo.create(
              kind: ResourceKind.repos,
              name: 'contract-repo-ext-$token',
              config: const {},
            ),
          );
          try {
            final updated = _expectRight(
              await repoRepo.updateRepoConfig(
                repoId: repo.id,
                partialConfig: <String, dynamic>{
                  'on_clone': {'path': '.', 'command': 'echo cloned'},
                  'on_pull': {'path': '.', 'command': 'echo pulled'},
                  'environment': 'APP_ENV=prod',
                  'env_file_path': '.env.prod',
                },
              ),
            );
            expect(updated.config.onClone.command.trim(), 'echo cloned');
            expect(updated.config.onPull.command.trim(), 'echo pulled');
            expect(updated.config.environment.trim(), 'APP_ENV=prod');
            expect(updated.config.envFilePath, '.env.prod');
          } finally {
            await mgmtRepo.delete(kind: ResourceKind.repos, id: repo.id);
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
