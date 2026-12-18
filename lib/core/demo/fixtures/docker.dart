part of '../demo_backend.dart';

final List<Map<String, dynamic>> _containers = [
  _containerListItem(
    serverId: 'server-1',
    name: 'komodo-web-1',
    image: 'nginx:1.27-alpine',
    status: 'Up 3 days',
    state: 'Running',
    cpu: '0.4%',
    mem: '0.2%',
    memUsage: '24MiB / 32GiB',
    net: '48MB / 212MB',
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'komodo-api-1',
    image: 'ghcr.io/komodo/api:1.2.3',
    status: 'Up 3 days',
    state: 'Running',
    cpu: '3.8%',
    mem: '1.6%',
    memUsage: '512MiB / 32GiB',
    net: '212MB / 96MB',
    port: (3000, 3000),
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'komodo-worker-1',
    image: 'ghcr.io/komodo/worker:2.0.1',
    status: 'Up 3 days',
    state: 'Running',
    cpu: '1.9%',
    mem: '1.1%',
    memUsage: '352MiB / 32GiB',
    net: '18MB / 11MB',
    port: null,
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'postgres',
    image: 'postgres:16-alpine',
    status: 'Up 12 days',
    state: 'Running',
    cpu: '2.2%',
    mem: '3.4%',
    memUsage: '1.1GiB / 32GiB',
    net: '96MB / 188MB',
    port: (5432, 5432),
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'redis',
    image: 'redis:7-alpine',
    status: 'Up 12 days',
    state: 'Running',
    cpu: '0.6%',
    mem: '0.3%',
    memUsage: '96MiB / 32GiB',
    net: '64MB / 58MB',
    port: (6379, 6379),
  ),
  _containerListItem(
    serverId: 'server-1',
    name: 'traefik',
    image: 'traefik:v3.1',
    status: 'Up 12 days',
    state: 'Running',
    cpu: '1.2%',
    mem: '0.4%',
    memUsage: '128MiB / 32GiB',
    net: '1.4GB / 1.1GB',
    port: (443, 443),
  ),
  _containerListItem(
    serverId: 'server-2',
    name: 'edge-traefik',
    image: 'traefik:v3.1',
    status: 'Up 8 days',
    state: 'Running',
    cpu: '2.7%',
    mem: '1.2%',
    memUsage: '96MiB / 8GiB',
    net: '3.2GB / 2.9GB',
    port: (443, 443),
  ),
  _containerListItem(
    serverId: 'server-2',
    name: 'edge-cache',
    image: 'redis:7-alpine',
    status: 'Up 8 days',
    state: 'Running',
    cpu: '0.9%',
    mem: '2.0%',
    memUsage: '160MiB / 8GiB',
    net: '780MB / 760MB',
    port: (6379, 6379),
  ),
  _containerListItem(
    serverId: 'server-5',
    name: 'buildkit',
    image: 'moby/buildkit:v0.15.1',
    status: 'Up 5 hours',
    state: 'Running',
    cpu: '41.3%',
    mem: '18.7%',
    memUsage: '3.0GiB / 16GiB',
    net: '2.1GB / 640MB',
    port: null,
  ),
  _containerListItem(
    serverId: 'server-5',
    name: 'registry',
    image: 'registry:2.8',
    status: 'Up 5 days',
    state: 'Running',
    cpu: '0.3%',
    mem: '0.5%',
    memUsage: '82MiB / 16GiB',
    net: '5.4GB / 4.8GB',
    port: (5000, 5000),
  ),
  _containerListItem(
    serverId: 'server-6',
    name: 'prometheus',
    image: 'prom/prometheus:v2.54.1',
    status: 'Up 9 days',
    state: 'Running',
    cpu: '5.6%',
    mem: '24.8%',
    memUsage: '2.0GiB / 8GiB',
    net: '8.2GB / 1.3GB',
    port: (9090, 9090),
  ),
  _containerListItem(
    serverId: 'server-6',
    name: 'grafana',
    image: 'grafana/grafana:10.2.2',
    status: 'Up 9 days',
    state: 'Running',
    cpu: '1.1%',
    mem: '3.9%',
    memUsage: '312MiB / 8GiB',
    net: '410MB / 920MB',
    port: (3000, 3000),
  ),
  _containerListItem(
    serverId: 'server-6',
    name: 'uptime-kuma',
    image: 'louislam/uptime-kuma:1.23',
    status: 'Up 9 days',
    state: 'Running',
    cpu: '0.8%',
    mem: '2.6%',
    memUsage: '208MiB / 8GiB',
    net: '1.2GB / 340MB',
    port: (3001, 3001),
  ),
  _containerListItem(
    serverId: 'server-7',
    name: 'jellyfin',
    image: 'jellyfin/jellyfin:10.9.11',
    status: 'Up 21 days',
    state: 'Running',
    cpu: '4.4%',
    mem: '5.1%',
    memUsage: '832MiB / 16GiB',
    net: '38GB / 2.2GB',
    port: (8096, 8096),
  ),
  _containerListItem(
    serverId: 'server-7',
    name: 'vaultwarden',
    image: 'vaultwarden/server:1.32.0',
    status: 'Up 21 days',
    state: 'Running',
    cpu: '0.1%',
    mem: '0.4%',
    memUsage: '64MiB / 16GiB',
    net: '22MB / 31MB',
    port: (80, 8222),
  ),
];

Map<String, dynamic> _containerListItem({
  required String serverId,
  required String name,
  required String image,
  required String status,
  required String state,
  String cpu = '2.4%',
  String mem = '1.8%',
  String memUsage = '128MiB / 8GiB',
  String net = '1.2MB / 980kB',
  (int, int)? port = (80, 8080),
}) {
  return <String, dynamic>{
    'server_id': serverId,
    'name': name,
    'id': 'container-$name',
    'image': image,
    'status': status,
    'state': state,
    'networks': <String>['bridge'],
    'ports': [
      if (port != null)
        <String, dynamic>{
          'ip': '0.0.0.0',
          'private_port': port.$1,
          'public_port': port.$2,
          'type': 'tcp',
        },
    ],
    'stats': <String, dynamic>{
      'cpu_perc': cpu,
      'mem_perc': mem,
      'mem_usage': memUsage,
      'net_io': net,
      'block_io': '0B / 0B',
      'pids': '12',
    },
  };
}

Map<String, dynamic> _containerLog() {
  final now = DateTime.now().toUtc();
  String ts(int secondsAgo) => now
      .subtract(Duration(seconds: secondsAgo))
      .toIso8601String()
      .substring(11, 19);
  final lines = <String>[
    '${ts(240)} INFO  Starting service v1.2.3',
    '${ts(240)} INFO  Connected to database',
    '${ts(239)} INFO  Listening on 0.0.0.0:3000',
    for (var i = 0; i < 24; i++)
      '${ts(220 - i * 9)} INFO  GET ${const ['/healthz', '/v1/servers', '/v1/stacks', '/v1/alerts'][i % 4]} 200 ${3 + (i * 7) % 19}ms',
    '${ts(12)} INFO  Ready to accept connections',
  ];
  return <String, dynamic>{
    'stage': 'logs',
    'command': 'docker logs',
    'stdout': lines.join('\n'),
    'stderr': '',
    'success': true,
    'start_ts': DateTime.now().millisecondsSinceEpoch - 3000,
    'end_ts': DateTime.now().millisecondsSinceEpoch - 1000,
  };
}

final List<Map<String, dynamic>> _demoDockerImages = [
  <String, dynamic>{
    'id': 'sha256:9c7a54a9a43cca047013b82af109fe963fde787f63f9e016fdc3384500c2823d',
    'parent_id': '',
    'name': 'ghcr.io/moghtech/komodo-core:2.3.4',
    'tags': ['ghcr.io/moghtech/komodo-core:2.3.4'],
    'digests': [
      'ghcr.io/moghtech/komodo-core@sha256:bc21487101ae47172509130ee1092cc273a831968d64b617776d1f69c81e42ab',
    ],
    'created':
        DateTime.now()
            .subtract(const Duration(days: 3))
            .millisecondsSinceEpoch ~/
        1000,
    'size': 148291584,
    'in_use': true,
  },
  <String, dynamic>{
    'id': 'sha256:ed2dcc5679354d1c17b64f71343e311652c575a6551bbce979eab00644a14eee',
    'parent_id': '',
    'name': 'postgres:16-alpine',
    'tags': ['postgres:16-alpine'],
    'digests': [
      'postgres@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662',
    ],
    'created':
        DateTime.now()
            .subtract(const Duration(days: 12))
            .millisecondsSinceEpoch ~/
        1000,
    'size': 251658240,
    'in_use': true,
  },
  <String, dynamic>{
    'id': 'sha256:b7c873bd97bdc9046fc894e0b216c8aef31e0db4c5b761fb53022e40577ab6c0',
    'parent_id': '',
    'name': 'caddy:2.8-alpine',
    'tags': ['caddy:2.8-alpine'],
    'digests': <String>[],
    'created':
        DateTime.now()
            .subtract(const Duration(days: 28))
            .millisecondsSinceEpoch ~/
        1000,
    'size': 49283072,
    'in_use': false,
  },
];

final List<Map<String, dynamic>> _demoDockerVolumes = [
  <String, dynamic>{
    'name': 'postgres-data',
    'driver': 'local',
    'mountpoint': '/var/lib/docker/volumes/postgres-data/_data',
    'created': DateTime.now()
        .subtract(const Duration(days: 45))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'size': 1845493760,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'caddy-certs',
    'driver': 'local',
    'mountpoint': '/var/lib/docker/volumes/caddy-certs/_data',
    'created': DateTime.now()
        .subtract(const Duration(days: 30))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'size': 12582912,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'old-cache-vol',
    'driver': 'local',
    'mountpoint': '/var/lib/docker/volumes/old-cache-vol/_data',
    'created': DateTime.now()
        .subtract(const Duration(days: 90))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'size': 314572800,
    'in_use': false,
  },
];

final List<Map<String, dynamic>> _demoDockerNetworks = [
  <String, dynamic>{
    'name': 'app-edge',
    'id': 'd0b4c9195a8faa5bb8c90b75f46a922b47301974e773bdb191a729c5f6fe0898',
    'created': DateTime.now()
        .subtract(const Duration(days: 30))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'bridge',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': '172.18.0.0/16',
    'ipam_gateway': '172.18.0.1',
    'internal': false,
    'attachable': true,
    'ingress': false,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'db-internal',
    'id': 'a4f1c9195a8faa5bb8c90b75f46a922b47301974e773bdb191a729c5f6fe9901',
    'created': DateTime.now()
        .subtract(const Duration(days: 20))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'bridge',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': '172.19.0.0/16',
    'ipam_gateway': '172.19.0.1',
    'internal': true,
    'attachable': false,
    'ingress': false,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'bridge',
    'id': '1330ebdf0ff897faf895bdb9872401baa9d3850b690c8ad6ca867b94ca077677',
    'created': DateTime.now()
        .subtract(const Duration(days: 120))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'bridge',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': '172.17.0.0/16',
    'ipam_gateway': '172.17.0.1',
    'internal': false,
    'attachable': false,
    'ingress': false,
    'in_use': true,
  },
  <String, dynamic>{
    'name': 'host',
    'id': '9cf135640d38249e13f2ef545f9a46dbb4c5657d3cf41cd86013cbb827bae656',
    'created': DateTime.now()
        .subtract(const Duration(days: 120))
        .toUtc()
        .toIso8601String(),
    'scope': 'local',
    'driver': 'host',
    'enable_ipv6': false,
    'ipam_driver': 'default',
    'ipam_subnet': null,
    'ipam_gateway': null,
    'internal': false,
    'attachable': false,
    'ingress': false,
    'in_use': false,
  },
];

Map<String, dynamic> _demoInspectImage(String? idOrName) {
  final found = _demoDockerImages.firstWhere(
    (img) => img['id'] == idOrName || img['name'] == idOrName,
    orElse: () => _demoDockerImages.first,
  );
  return <String, dynamic>{
    'Id': found['id'],
    'RepoTags': found['tags'],
    'RepoDigests': found['digests'],
    'Comment': 'buildkit.dockerfile.v0',
    'Created': DateTime.fromMillisecondsSinceEpoch(
      ((found['created'] as num?)?.toInt() ?? 0) * 1000,
      isUtc: true,
    ).toIso8601String(),
    'Architecture': 'arm64',
    'Variant': 'v8',
    'Os': 'linux',
    'Size': found['size'],
    'GraphDriver': <String, dynamic>{'Name': 'overlay2'},
    'Config': <String, dynamic>{
      'User': 'root',
      'WorkingDir': '/app',
      'Env': <String>[
        'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
        'RUST_LOG=info',
      ],
      'Cmd': <String>['/usr/local/bin/server'],
      'ExposedPorts': <String>['9120/tcp'],
      'Volumes': <String>['/data'],
      'Labels': <String, dynamic>{
        'org.opencontainers.image.source': 'https://github.com/moghtech/komodo',
      },
    },
    'RootFS': <String, dynamic>{
      'Type': 'layers',
      'Layers': <String>[
        'sha256:c414b70900bff0fc663162f3cff355e6efe10fd87a218fbb99cec3bc8fb1ffa2',
        'sha256:1b42a9d2218c9012f0ab2c112a5e8f7002b2d0317c891e11fa08c32e2291c0aa',
      ],
    },
  };
}

List<Map<String, dynamic>> _demoImageHistory(String? idOrName) {
  final found = _demoDockerImages.firstWhere(
    (img) => img['id'] == idOrName || img['name'] == idOrName,
    orElse: () => _demoDockerImages.first,
  );
  final created = (found['created'] as num?)?.toInt() ?? 0;
  final totalSize = (found['size'] as num?)?.toInt() ?? 0;
  return [
    <String, dynamic>{
      'Id': found['id'],
      'Created': created,
      'CreatedBy': 'CMD ["/usr/local/bin/server"]',
      'Tags': found['tags'],
      'Size': 0,
      'Comment': 'buildkit.dockerfile.v0',
    },
    <String, dynamic>{
      'Id': '<missing>',
      'Created': created - 60,
      'CreatedBy':
          'COPY --from=builder /target/release/app /usr/local/bin/server',
      'Tags': <String>[],
      'Size': (totalSize * 0.7).round(),
      'Comment': 'buildkit.dockerfile.v0',
    },
    <String, dynamic>{
      'Id': '<missing>',
      'Created': created - 3600,
      'CreatedBy': 'ADD alpine-minirootfs.tar.gz / # buildkit',
      'Tags': <String>[],
      'Size': (totalSize * 0.3).round(),
      'Comment': 'buildkit.dockerfile.v0',
    },
  ];
}

Map<String, dynamic> _demoInspectVolume(String? name) {
  final found = _demoDockerVolumes.firstWhere(
    (v) => v['name'] == name,
    orElse: () => _demoDockerVolumes.first,
  );
  return <String, dynamic>{
    'Name': found['name'],
    'Driver': found['driver'],
    'Mountpoint': found['mountpoint'],
    'CreatedAt': found['created'],
    'Scope': found['scope'],
    'Labels': <String, dynamic>{'com.docker.compose.project': 'komodo-demo'},
    'Options': <String, dynamic>{},
    'UsageData': <String, dynamic>{
      'Size': found['size'],
      'RefCount': found['in_use'] == true ? 1 : 0,
    },
  };
}

Map<String, dynamic> _demoInspectNetwork(String? name) {
  final found = _demoDockerNetworks.firstWhere(
    (n) => n['name'] == name || n['id'] == name,
    orElse: () => _demoDockerNetworks.first,
  );
  return <String, dynamic>{
    'Name': found['name'],
    'Id': found['id'],
    'Created': found['created'],
    'Scope': found['scope'],
    'Driver': found['driver'],
    'EnableIPv6': found['enable_ipv6'],
    'Internal': found['internal'],
    'Attachable': found['attachable'],
    'Ingress': found['ingress'],
    'IPAM': <String, dynamic>{
      'Driver': found['ipam_driver'],
      'Config': [
        if (found['ipam_subnet'] != null)
          <String, dynamic>{
            'Subnet': found['ipam_subnet'],
            'Gateway': found['ipam_gateway'],
          },
      ],
    },
    'Containers': [
      if (found['in_use'] == true)
        <String, dynamic>{
          'ContainerID': '6f5b7a0a014aa3dedf331792daf78f6750684db2',
          'Name': 'api-gateway',
          'EndpointID': 'c5983145775e9a27a10910e33a4901193794fe83',
          'MacAddress': '02:42:ac:12:00:02',
          'IPv4Address': '172.18.0.2/16',
          'IPv6Address': '',
        },
    ],
    'Options': <String, dynamic>{},
    'Labels': <String, dynamic>{},
  };
}
