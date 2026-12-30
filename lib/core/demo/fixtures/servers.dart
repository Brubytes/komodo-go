// Demo fixtures mirror nested, dynamically typed API responses.
// ignore_for_file: avoid_dynamic_calls

part of '../demo_backend.dart';

final List<Map<String, dynamic>> _servers = [
  _serverItem(
    id: 'server-1',
    name: 'Primary Node',
    address: '10.0.0.10',
    region: 'us-east-1',
    state: 'Ok',
    description: 'Production application host',
  ),
  _serverItem(
    id: 'server-2',
    name: 'Edge Node',
    address: '10.0.0.22',
    region: 'eu-west-1',
    state: 'Ok',
    description: 'Edge proxy and cache',
  ),
  _serverItem(
    id: 'server-3',
    name: 'Staging Node',
    address: '10.0.1.12',
    region: 'us-west-2',
    state: 'NotOk',
    description: 'Pre-production environment',
  ),
  _serverItem(
    id: 'server-4',
    name: 'DR Node',
    address: '10.0.2.5',
    region: 'ap-southeast-1',
    state: 'Ok',
    description: 'Disaster recovery replica',
  ),
  _serverItem(
    id: 'server-5',
    name: 'Build Node',
    address: '10.0.0.31',
    region: 'us-east-2',
    state: 'Ok',
    description: 'CI image builds',
  ),
  _serverItem(
    id: 'server-6',
    name: 'Monitoring Node',
    address: '10.0.3.8',
    region: 'eu-central-1',
    state: 'Ok',
    description: 'Metrics, logs and uptime checks',
  ),
  _serverItem(
    id: 'server-7',
    name: 'Homelab NAS',
    address: '192.168.1.50',
    region: 'home',
    state: 'Ok',
    description: 'Media and backups at home',
  ),
];

const _alertingThresholds = <String, dynamic>{
  'cpu_warning': 70,
  'cpu_critical': 90,
  'mem_warning': 75,
  'mem_critical': 90,
  'disk_warning': 80,
  'disk_critical': 92,
};

Map<String, dynamic> _serverItem({
  required String id,
  required String name,
  required String address,
  required String region,
  required String state,
  String description = 'Demo server running Komodo',
}) {
  return <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'tags': <String>[],
    'template': false,
    'info': <String, dynamic>{
      'state': state,
      'region': region,
      'address': address,
      'external_address': address,
      'version': '1.2.3',
      'send_unreachable_alerts': true,
      'send_cpu_alerts': true,
      'send_mem_alerts': true,
      'send_disk_alerts': true,
      'send_version_mismatch_alerts': true,
      'terminals_disabled': false,
      'container_terminals_disabled': false,
      'stats': state == 'Ok' ? _minimalStats(_serverProfiles[id]!) : null,
      'alerting_thresholds': _alertingThresholds,
    },
  };
}

Map<String, dynamic> _minimalStats(_DemoServerProfile profile) =>
    <String, dynamic>{
      'cpu_perc': profile.cpu,
      'mem_used_gb': profile.memUsedGb,
      'mem_total_gb': profile.memTotalGb,
      'disk_used_gb': profile.disks.fold<double>(0, (sum, d) => sum + d.$2),
      'disk_total_gb': profile.disks.fold<double>(0, (sum, d) => sum + d.$3),
    };

Map<String, dynamic> _serverDetail({required String? id}) {
  final match = id == null ? null : _serverById(id) ?? _serverByName(id);
  final server = match ?? _servers.first;
  return <String, dynamic>{
    ...server,
    'config': <String, dynamic>{
      'address': server['info']?['address'] ?? '10.0.0.10',
      'external_address': server['info']?['external_address'] ?? '10.0.0.10',
      'region': server['info']?['region'] ?? 'us-east-1',
      'enabled': true,
      'timeout_seconds': 30,
      'passkey': '',
      'ignore_mounts': <String>[],
      'stats_monitoring': true,
      'auto_prune': false,
      'links': <String>[],
      'send_unreachable_alerts': true,
      'send_cpu_alerts': true,
      'send_mem_alerts': true,
      'send_disk_alerts': true,
      'send_version_mismatch_alerts': true,
      ..._alertingThresholds,
      'maintenance_windows': <Object>[],
    },
  };
}

class _DemoServerProfile {
  const _DemoServerProfile({
    required this.cpu,
    required this.memUsedGb,
    required this.memTotalGb,
    required this.disks,
    required this.cores,
    required this.host,
    required this.cpuBrand,
    required this.load,
  });

  final double cpu;
  final double memUsedGb;
  final double memTotalGb;
  final List<(String mount, double used, double total)> disks;
  final int cores;
  final String host;
  final String cpuBrand;
  final double load;
}

const Map<String, _DemoServerProfile> _serverProfiles = {
  'server-1': _DemoServerProfile(
    cpu: 24.6,
    memUsedGb: 11.8,
    memTotalGb: 32,
    disks: [('/', 94, 256), ('/data', 410, 1000)],
    cores: 16,
    host: 'primary-01',
    cpuBrand: 'AMD EPYC 7443P',
    load: 1.12,
  ),
  'server-2': _DemoServerProfile(
    cpu: 17.3,
    memUsedGb: 3.1,
    memTotalGb: 8,
    disks: [('/', 22, 80)],
    cores: 4,
    host: 'edge-eu-01',
    cpuBrand: 'Intel Xeon E-2288G',
    load: 0.64,
  ),
  'server-3': _DemoServerProfile(
    cpu: 0,
    memUsedGb: 0,
    memTotalGb: 8,
    disks: [('/', 18, 80)],
    cores: 4,
    host: 'staging-01',
    cpuBrand: 'Intel Xeon E-2288G',
    load: 0,
  ),
  'server-4': _DemoServerProfile(
    cpu: 7.9,
    memUsedGb: 4.6,
    memTotalGb: 16,
    disks: [('/', 61, 256)],
    cores: 8,
    host: 'dr-apse-01',
    cpuBrand: 'AMD EPYC 7313',
    load: 0.31,
  ),
  'server-5': _DemoServerProfile(
    cpu: 46.8,
    memUsedGb: 9.4,
    memTotalGb: 16,
    disks: [('/', 118, 200)],
    cores: 8,
    host: 'build-01',
    cpuBrand: 'AMD EPYC 7313',
    load: 3.72,
  ),
  'server-6': _DemoServerProfile(
    cpu: 12.1,
    memUsedGb: 4.4,
    memTotalGb: 8,
    disks: [('/', 47, 120), ('/var/lib/prometheus', 138, 400)],
    cores: 4,
    host: 'monitor-01',
    cpuBrand: 'Intel Xeon E-2288G',
    load: 0.48,
  ),
  'server-7': _DemoServerProfile(
    cpu: 8.4,
    memUsedGb: 5.7,
    memTotalGb: 16,
    disks: [('/', 28, 120), ('/mnt/tank', 2300, 4000)],
    cores: 6,
    host: 'nas',
    cpuBrand: 'Intel N100',
    load: 0.42,
  ),
};

_DemoServerProfile _profileFor(String? serverIdOrName) {
  final server = serverIdOrName == null
      ? null
      : _serverById(serverIdOrName) ?? _serverByName(serverIdOrName);
  return _serverProfiles[server?['id']] ?? _serverProfiles['server-1']!;
}

Map<String, dynamic> _systemStats([String? serverIdOrName]) {
  final profile = _profileFor(serverIdOrName);
  final now = DateTime.now().millisecondsSinceEpoch;
  return <String, dynamic>{
    'cpu_perc': profile.cpu,
    'load_average': <String, dynamic>{
      'one': profile.load,
      'five': profile.load * 0.9,
      'fifteen': profile.load * 0.8,
    },
    'mem_free_gb': profile.memTotalGb - profile.memUsedGb,
    'mem_used_gb': profile.memUsedGb,
    'mem_total_gb': profile.memTotalGb,
    'disks': [
      for (final (mount, used, total) in profile.disks)
        <String, dynamic>{
          'mount': mount,
          'file_system': 'ext4',
          'used_gb': used,
          'total_gb': total,
        },
    ],
    'network_ingress_bytes': 123456.0,
    'network_egress_bytes': 654321.0,
    'refresh_ts': now,
    'refresh_list_ts': now,
  };
}

Map<String, dynamic> _historicalServerStats(Map<String, dynamic> params) {
  if (_readPage(params['page']) > 0) {
    return <String, dynamic>{'stats': <Object>[], 'next_page': null};
  }
  final profile = _profileFor(params['server']?.toString());
  final stepSeconds = switch (params['granularity']?.toString()) {
    '5-min' => 300,
    '1-hr' => 3600,
    _ => 60,
  };
  const samples = 60;
  final now = DateTime.now().millisecondsSinceEpoch;
  final totalDisk = profile.disks.fold<double>(0, (sum, d) => sum + d.$3);
  final usedDisk = profile.disks.fold<double>(0, (sum, d) => sum + d.$2);
  var ingress = 8.0e9;
  var egress = 5.0e9;
  final stats = <Map<String, dynamic>>[];
  for (var i = 0; i < samples; i++) {
    final age = samples - 1 - i;
    // Deterministic wobble so the charts look alive but are stable.
    final wave = math.sin(i / 4.5) * 0.35 + math.sin(i / 1.7) * 0.15;
    final cpu = (profile.cpu * (1 + wave)).clamp(0.5, 97.0);
    final mem = (profile.memUsedGb * (1 + wave * 0.12)).clamp(
      0.1,
      profile.memTotalGb,
    );
    ingress += stepSeconds * (180000 + 90000 * (1 + wave));
    egress += stepSeconds * (95000 + 60000 * (1 - wave));
    stats.add(<String, dynamic>{
      'ts': now - age * stepSeconds * 1000,
      'cpu_perc': cpu,
      'mem_used_gb': mem,
      'mem_total_gb': profile.memTotalGb,
      'disk_used_gb': usedDisk + i * 0.02,
      'disk_total_gb': totalDisk,
      'disks': [
        for (final (mount, used, total) in profile.disks)
          <String, dynamic>{
            'mount': mount,
            'file_system': 'ext4',
            'used_gb': used + i * 0.02,
            'total_gb': total,
          },
      ],
      'network_ingress_bytes': ingress,
      'network_egress_bytes': egress,
    });
  }
  return <String, dynamic>{'stats': stats, 'next_page': null};
}

Map<String, dynamic> _systemInformation([String? serverIdOrName]) {
  final profile = _profileFor(serverIdOrName);
  return <String, dynamic>{
    'name': profile.host,
    'os': 'Ubuntu 24.04 LTS',
    'kernel': '6.8.0-45-generic',
    'core_count': profile.cores,
    'host_name': profile.host,
    'cpu_brand': profile.cpuBrand,
    'terminals_disabled': false,
    'container_terminals_disabled': false,
  };
}

Map<String, dynamic>? _serverById(String id) {
  return _servers.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['id'] == id,
    orElse: () => null,
  );
}

Map<String, dynamic>? _serverByName(String name) {
  return _servers.cast<Map<String, dynamic>?>().firstWhere(
    (s) => s?['name'] == name,
    orElse: () => null,
  );
}

final List<Map<String, dynamic>> _demoTerminals = [
  <String, dynamic>{
    'name': 'main',
    'target': <String, dynamic>{
      'type': 'Server',
      'params': <String, dynamic>{'server': 'server-1'},
    },
    'command': 'bash',
    'stored_size_kb': 4.2,
    'created_at': DateTime.now()
        .subtract(const Duration(minutes: 18))
        .millisecondsSinceEpoch,
  },
  <String, dynamic>{
    'name': 'logs',
    'target': <String, dynamic>{
      'type': 'Server',
      'params': <String, dynamic>{'server': 'server-1'},
    },
    'command': 'sh',
    'stored_size_kb': 1.1,
    'created_at': DateTime.now()
        .subtract(const Duration(minutes: 5))
        .millisecondsSinceEpoch,
  },
];
