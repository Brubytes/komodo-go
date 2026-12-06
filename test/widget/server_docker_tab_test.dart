import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/features/servers/data/models/server_docker.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail/server_docker_tab.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail/server_maintenance_sheets.dart';

void main() {
  final sampleImages = [
    const DockerImageListItem(
      id: 'sha256:ed2dcc5679354d1c17b64f71343e311652c575a6',
      name: 'alpine:3.21',
      tags: ['alpine:3.21'],
      size: 8130729,
      inUse: true,
    ),
    const DockerImageListItem(
      id: 'sha256:b7c873bd97bdc9046fc894e0b216c8aef31e0db4',
      name: 'busybox:1.36',
      tags: ['busybox:1.36'],
      size: 4105262,
    ),
  ];

  final sampleVolumes = [
    const DockerVolumeListItem(
      name: 'postgres-data',
      driver: 'local',
      mountpoint: '/var/lib/docker/volumes/postgres-data/_data',
      scope: 'local',
      size: 104857600,
      inUse: true,
    ),
  ];

  final sampleNetworks = [
    const DockerNetworkListItem(
      id: 'd0b4c9195a8faa5bb8c90b75f46a922b',
      name: 'app-net',
      driver: 'bridge',
      scope: 'local',
      ipamSubnet: '172.18.0.0/16',
      inUse: true,
    ),
    const DockerNetworkListItem(
      id: '1330ebdf0ff897faf895bdb9872401ba',
      name: 'bridge',
      driver: 'bridge',
      scope: 'local',
      ipamSubnet: '172.17.0.0/16',
      inUse: true,
    ),
  ];

  Widget buildHarness({
    Future<void> Function(ServerPruneKind kind)? onPrune,
    Future<void> Function()? onCreateNetwork,
    Future<void> Function(DockerImageListItem image)? onDeleteImage,
    Future<void> Function(DockerVolumeListItem volume)? onDeleteVolume,
    Future<void> Function(DockerNetworkListItem network)? onDeleteNetwork,
  }) {
    return ProviderScope(
      overrides: [
        serverImagesProvider('srv-1').overrideWith((_) async => sampleImages),
        serverVolumesProvider('srv-1').overrideWith((_) async => sampleVolumes),
        serverNetworksProvider(
          'srv-1',
        ).overrideWith((_) async => sampleNetworks),
        serverImageInspectionProvider(
          serverId: 'srv-1',
          image: sampleImages.first.apiIdentifier,
        ).overrideWith(
          (_) async => const DockerImageInspection(
            id: 'sha256:ed2dcc567935',
            os: 'linux',
            architecture: 'arm64',
            variant: 'v8',
            size: 8130729,
            graphDriverName: 'overlay2',
            workingDir: '/app',
            cmd: ['/bin/sh'],
            raw: {'Id': 'sha256:ed2dcc567935'},
          ),
        ),
        serverImageHistoryProvider(
          serverId: 'srv-1',
          image: sampleImages.first.apiIdentifier,
        ).overrideWith(
          (_) async => const [
            DockerImageHistoryEntry(
              id: 'sha256:ed2dcc567935',
              createdBy: 'CMD ["/bin/sh"]',
            ),
            DockerImageHistoryEntry(
              id: '<missing>',
              createdBy: 'ADD alpine-minirootfs.tar.gz /',
              size: 8130729,
            ),
          ],
        ),
        serverNetworkInspectionProvider(
          serverId: 'srv-1',
          network: 'app-net',
        ).overrideWith(
          (_) async => const DockerNetworkInspection(
            id: 'd0b4c9195a8faa5bb8c90b75f46a922b',
            name: 'app-net',
            driver: 'bridge',
            scope: 'local',
            ipamDriver: 'default',
            ipamConfigs: [
              DockerNetworkIpamConfig(
                subnet: '172.18.0.0/16',
                gateway: '172.18.0.1',
              ),
            ],
            containers: [
              DockerNetworkContainerEndpoint(
                containerId: 'abc',
                name: 'demo-alpine',
                ipv4Address: '172.18.0.2/16',
              ),
            ],
            raw: {'Name': 'app-net'},
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ServerDockerTab(
              serverId: 'srv-1',
              serverName: 'Local OrbStack',
              showProgress: false,
              onPrune: onPrune ?? (_) async {},
              onCreateNetwork: onCreateNetwork ?? () async {},
              onDeleteImage: onDeleteImage ?? (_) async {},
              onDeleteVolume: onDeleteVolume ?? (_) async {},
              onDeleteNetwork: onDeleteNetwork ?? (_) async {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('switches between Images, Volumes, and Networks segments', (
    tester,
  ) async {
    ServerPruneKind? prunedKind;
    var createNetworkCalled = false;

    await tester.pumpWidget(
      buildHarness(
        onPrune: (kind) async => prunedKind = kind,
        onCreateNetwork: () async => createNetworkCalled = true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Images (2)'), findsOneWidget);
    expect(find.text('Volumes (1)'), findsOneWidget);
    expect(find.text('Networks (2)'), findsOneWidget);
    expect(find.text('alpine:3.21'), findsOneWidget);
    expect(find.text('busybox:1.36'), findsOneWidget);
    expect(find.text('1 unused'), findsOneWidget);

    await tester.tap(find.text('Prune'));
    await tester.pumpAndSettle();
    expect(prunedKind, ServerPruneKind.images);

    await tester.tap(find.text('Volumes (1)'));
    await tester.pumpAndSettle();
    expect(find.text('postgres-data'), findsOneWidget);

    await tester.tap(find.text('Networks (2)'));
    await tester.pumpAndSettle();
    expect(find.text('app-net'), findsOneWidget);
    expect(find.text('bridge'), findsOneWidget);
    expect(find.text('Built-in'), findsOneWidget);

    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    expect(createNetworkCalled, isTrue);
  });

  testWidgets('tapping an image opens inspection sheet with layer history', (
    tester,
  ) async {
    await tester.pumpWidget(buildHarness());
    await tester.pumpAndSettle();

    await tester.tap(find.text('alpine:3.21'));
    await tester.pumpAndSettle();

    expect(find.text('linux/arm64/v8'), findsOneWidget);
    expect(find.text('overlay2'), findsOneWidget);
    expect(find.text('Layer history (2)'), findsOneWidget);
    expect(find.text('ADD alpine-minirootfs.tar.gz /'), findsOneWidget);
  });

  testWidgets(
    'tapping a network opens inspection sheet with IPAM & containers',
    (
      tester,
    ) async {
      await tester.pumpWidget(buildHarness());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Networks (2)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('app-net'));
      await tester.pumpAndSettle();

      expect(find.text('IPAM'), findsOneWidget);
      expect(find.text('172.18.0.1'), findsOneWidget);
      expect(find.text('Connected containers (1)'), findsOneWidget);
      expect(find.text('demo-alpine'), findsOneWidget);
    },
  );

  testWidgets('showServerPruneSheet returns chosen prune kind', (tester) async {
    ServerPruneKind? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  chosen = await showServerPruneSheet(
                    context,
                    serverName: 'Local OrbStack',
                  );
                },
                child: const Text('Open Prune'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Prune'));
    await tester.pumpAndSettle();

    expect(find.text('Prune Docker resources'), findsOneWidget);
    expect(find.text('DESTRUCTIVE'), findsOneWidget);

    await tester.tap(find.text('Prune Buildx cache'));
    await tester.pumpAndSettle();

    expect(chosen, ServerPruneKind.buildx);
  });

  testWidgets('showCreateNetworkDialog validates spaces and returns name', (
    tester,
  ) async {
    String? createdName;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  createdName = await showCreateNetworkDialog(
                    context,
                    serverName: 'Local OrbStack',
                  );
                },
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'bad name');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Network names cannot contain spaces'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  good-net  ');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(createdName, 'good-net');
  });
}
