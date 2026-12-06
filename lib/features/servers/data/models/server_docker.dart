/// Docker resource models and maintenance actions for a Komodo server.
library;

/// Summary row returned by `ListImages` (2.3+) / `ListDockerImages` (2.2).
class DockerImageListItem {
  const DockerImageListItem({
    required this.id,
    required this.name,
    this.created,
    this.size,
    this.inUse = false,
  });

  factory DockerImageListItem.fromJson(Map<String, dynamic> json) {
    return DockerImageListItem(
      id: _readString(json, 'id'),
      name: _readString(json, 'name'),
      created: _readInt(json['created']),
      size: _readInt(json['size']),
      inUse: json['in_use'] == true,
    );
  }

  final String id;
  final String name;
  final int? created;
  final int? size;
  final bool inUse;

  /// The repo:tag name, or empty when the image has no usable tag
  /// (`<none>`, `<none>:<none>`, or the image ID itself).
  String get usableName {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.startsWith('<none>')) return '';
    if (trimmed == id.trim() || trimmed.startsWith('sha256:')) return '';
    return trimmed;
  }

  String get displayName {
    if (usableName.isNotEmpty) return usableName;
    return shortId.isNotEmpty ? shortId : 'Unnamed image';
  }

  String get shortId {
    final clean = id.startsWith('sha256:') ? id.substring(7) : id;
    if (clean.length <= 12) return clean;
    return clean.substring(0, 12);
  }

  /// Identifier to pass to `InspectImage` and `ListImageHistory`.
  String get apiIdentifier {
    if (id.trim().isNotEmpty) return id.trim();
    return name.trim();
  }

  /// Identifier to pass to `DeleteImage`: the repo:tag name, so removing one
  /// tag of a multi-tagged image works, falling back to the image ID when the
  /// image has no usable name.
  String get deleteIdentifier =>
      usableName.isNotEmpty ? usableName : apiIdentifier;

  /// Untagged image (no usable repo:tag name).
  bool get isDangling => usableName.isEmpty;
}

/// Detailed image inspection returned by `InspectImage` / `InspectDockerImage`.
class DockerImageInspection {
  const DockerImageInspection({
    required this.id,
    required this.raw,
    this.repoTags = const [],
    this.repoDigests = const [],
    this.comment = '',
    this.created,
    this.author = '',
    this.architecture = '',
    this.variant = '',
    this.os = '',
    this.osVersion = '',
    this.size,
    this.graphDriverName = '',
    this.layers = const [],
    this.user = '',
    this.workingDir = '',
    this.cmd = const [],
    this.entrypoint = const [],
    this.env = const [],
    this.exposedPorts = const [],
    this.volumes = const [],
    this.labels = const {},
  });

  factory DockerImageInspection.fromJson(Map<String, dynamic> json) {
    final config = _readMap(json['Config'] ?? json['config']);
    final rootFs = _readMap(json['RootFS'] ?? json['root_fs']);
    final graphDriver = _readMap(json['GraphDriver'] ?? json['graph_driver']);
    return DockerImageInspection(
      id: _readString(json, 'Id', fallbackKey: 'id'),
      repoTags: _readStringList(json['RepoTags'] ?? json['repo_tags']),
      repoDigests: _readStringList(json['RepoDigests'] ?? json['repo_digests']),
      comment: _readString(json, 'Comment', fallbackKey: 'comment'),
      created: _readNullableString(json, 'Created', fallbackKey: 'created'),
      author: _readString(json, 'Author', fallbackKey: 'author'),
      architecture: _readString(
        json,
        'Architecture',
        fallbackKey: 'architecture',
      ),
      variant: _readString(json, 'Variant', fallbackKey: 'variant'),
      os: _readString(json, 'Os', fallbackKey: 'os'),
      osVersion: _readString(json, 'OsVersion', fallbackKey: 'os_version'),
      size: _readInt(json['Size'] ?? json['size']),
      graphDriverName: _readString(graphDriver, 'Name', fallbackKey: 'name'),
      layers: _readStringList(rootFs['Layers'] ?? rootFs['layers']),
      user: _readString(config, 'User', fallbackKey: 'user'),
      workingDir: _readString(config, 'WorkingDir', fallbackKey: 'working_dir'),
      cmd: _readStringList(config['Cmd'] ?? config['cmd']),
      entrypoint: _readStringList(config['Entrypoint'] ?? config['entrypoint']),
      env: _readStringList(config['Env'] ?? config['env']),
      exposedPorts: _readKeysOrStrings(
        config['ExposedPorts'] ?? config['exposed_ports'],
      ),
      volumes: _readKeysOrStrings(config['Volumes'] ?? config['volumes']),
      labels: _readStringMap(config['Labels'] ?? config['labels']),
      raw: Map<String, dynamic>.from(json),
    );
  }

  final String id;
  final List<String> repoTags;
  final List<String> repoDigests;
  final String comment;
  final String? created;
  final String author;
  final String architecture;
  final String variant;
  final String os;
  final String osVersion;
  final int? size;
  final String graphDriverName;
  final List<String> layers;
  final String user;
  final String workingDir;
  final List<String> cmd;
  final List<String> entrypoint;
  final List<String> env;
  final List<String> exposedPorts;
  final List<String> volumes;
  final Map<String, String> labels;
  final Map<String, dynamic> raw;

  String get platformDisplay {
    final parts = <String>[
      if (os.isNotEmpty) os,
      if (architecture.isNotEmpty) architecture,
      if (variant.isNotEmpty) variant,
    ];
    return parts.isEmpty ? '—' : parts.join('/');
  }
}

/// Layer entry returned by `ListImageHistory` / `ListDockerImageHistory`.
class DockerImageHistoryEntry {
  const DockerImageHistoryEntry({
    required this.id,
    required this.createdBy,
    this.created,
    this.tags = const [],
    this.size = 0,
    this.comment = '',
  });

  factory DockerImageHistoryEntry.fromJson(Map<String, dynamic> json) {
    return DockerImageHistoryEntry(
      id: _readString(json, 'Id', fallbackKey: 'id'),
      created: _readInt(json['Created'] ?? json['created']),
      createdBy: _readString(json, 'CreatedBy', fallbackKey: 'created_by'),
      tags: _readStringList(json['Tags'] ?? json['tags']),
      size: _readInt(json['Size'] ?? json['size']) ?? 0,
      comment: _readString(json, 'Comment', fallbackKey: 'comment'),
    );
  }

  final String id;
  final int? created;
  final String createdBy;
  final List<String> tags;
  final int size;
  final String comment;
}

/// Summary row returned by `ListVolumes` (2.3+) / `ListDockerVolumes` (2.2).
class DockerVolumeListItem {
  const DockerVolumeListItem({
    required this.name,
    this.driver = '',
    this.mountpoint = '',
    this.created,
    this.scope = '',
    this.size,
    this.inUse = false,
  });

  factory DockerVolumeListItem.fromJson(Map<String, dynamic> json) {
    return DockerVolumeListItem(
      name: _readString(json, 'name', fallbackKey: 'Name'),
      driver: _readString(json, 'driver', fallbackKey: 'Driver'),
      mountpoint: _readString(json, 'mountpoint', fallbackKey: 'Mountpoint'),
      created: _readNullableString(json, 'created', fallbackKey: 'CreatedAt'),
      scope: _readString(json, 'scope', fallbackKey: 'Scope'),
      size: _readInt(json['size']),
      inUse: json['in_use'] == true,
    );
  }

  final String name;
  final String driver;
  final String mountpoint;
  final String? created;
  final String scope;
  final int? size;
  final bool inUse;
}

/// Detailed volume inspection returned by `InspectVolume` / `InspectDockerVolume`.
class DockerVolumeInspection {
  const DockerVolumeInspection({
    required this.name,
    required this.raw,
    this.driver = '',
    this.mountpoint = '',
    this.createdAt,
    this.scope = '',
    this.labels = const {},
    this.options = const {},
    this.usageSize,
    this.usageRefCount,
  });

  factory DockerVolumeInspection.fromJson(Map<String, dynamic> json) {
    final usage = _readMap(json['UsageData'] ?? json['usage_data']);
    return DockerVolumeInspection(
      name: _readString(json, 'Name', fallbackKey: 'name'),
      driver: _readString(json, 'Driver', fallbackKey: 'driver'),
      mountpoint: _readString(json, 'Mountpoint', fallbackKey: 'mountpoint'),
      createdAt: _readNullableString(
        json,
        'CreatedAt',
        fallbackKey: 'created_at',
      ),
      scope: _readString(json, 'Scope', fallbackKey: 'scope'),
      labels: _readStringMap(json['Labels'] ?? json['labels']),
      options: _readStringMap(json['Options'] ?? json['options']),
      usageSize: _readInt(usage['Size'] ?? usage['size']),
      usageRefCount: _readInt(usage['RefCount'] ?? usage['ref_count']),
      raw: Map<String, dynamic>.from(json),
    );
  }

  final String name;
  final String driver;
  final String mountpoint;
  final String? createdAt;
  final String scope;
  final Map<String, String> labels;
  final Map<String, String> options;
  final int? usageSize;
  final int? usageRefCount;
  final Map<String, dynamic> raw;
}

/// Summary row returned by `ListNetworks` (2.3+) / `ListDockerNetworks` (2.2).
class DockerNetworkListItem {
  const DockerNetworkListItem({
    required this.id,
    required this.name,
    this.created,
    this.scope = '',
    this.driver = '',
    this.enableIpv6 = false,
    this.ipamDriver = '',
    this.ipamSubnet,
    this.ipamGateway,
    this.internal = false,
    this.attachable = false,
    this.ingress = false,
    this.inUse = false,
  });

  factory DockerNetworkListItem.fromJson(Map<String, dynamic> json) {
    return DockerNetworkListItem(
      id: _readString(json, 'id', fallbackKey: 'Id'),
      name: _readString(json, 'name', fallbackKey: 'Name'),
      created: _readNullableString(json, 'created', fallbackKey: 'Created'),
      scope: _readString(json, 'scope', fallbackKey: 'Scope'),
      driver: _readString(json, 'driver', fallbackKey: 'Driver'),
      enableIpv6: json['enable_ipv6'] == true || json['EnableIPv6'] == true,
      ipamDriver: _readString(json, 'ipam_driver'),
      ipamSubnet: _readNullableString(json, 'ipam_subnet'),
      ipamGateway: _readNullableString(json, 'ipam_gateway'),
      internal: json['internal'] == true || json['Internal'] == true,
      attachable: json['attachable'] == true || json['Attachable'] == true,
      ingress: json['ingress'] == true || json['Ingress'] == true,
      inUse: json['in_use'] == true,
    );
  }

  final String id;
  final String name;
  final String? created;
  final String scope;
  final String driver;
  final bool enableIpv6;
  final String ipamDriver;
  final String? ipamSubnet;
  final String? ipamGateway;
  final bool internal;
  final bool attachable;
  final bool ingress;
  final bool inUse;

  bool get isBuiltIn => const {
    'bridge',
    'host',
    'none',
    'docker_gwbridge',
    'ingress',
  }.contains(name);

  String get shortId => id.length <= 12 ? id : id.substring(0, 12);
}

class DockerNetworkIpamConfig {
  const DockerNetworkIpamConfig({this.subnet, this.ipRange, this.gateway});

  factory DockerNetworkIpamConfig.fromJson(Map<String, dynamic> json) {
    return DockerNetworkIpamConfig(
      subnet: _readNullableString(json, 'Subnet', fallbackKey: 'subnet'),
      ipRange: _readNullableString(json, 'IPRange', fallbackKey: 'ip_range'),
      gateway: _readNullableString(json, 'Gateway', fallbackKey: 'gateway'),
    );
  }

  final String? subnet;
  final String? ipRange;
  final String? gateway;
}

class DockerNetworkContainerEndpoint {
  const DockerNetworkContainerEndpoint({
    required this.containerId,
    required this.name,
    this.endpointId = '',
    this.macAddress = '',
    this.ipv4Address = '',
    this.ipv6Address = '',
  });

  factory DockerNetworkContainerEndpoint.fromJson(
    Map<String, dynamic> json, {
    String fallbackContainerId = '',
  }) {
    final containerId = _readString(
      json,
      'ContainerID',
      fallbackKey: 'container_id',
    );
    return DockerNetworkContainerEndpoint(
      containerId: containerId.isNotEmpty ? containerId : fallbackContainerId,
      name: _readString(json, 'Name', fallbackKey: 'name'),
      endpointId: _readString(json, 'EndpointID', fallbackKey: 'endpoint_id'),
      macAddress: _readString(json, 'MacAddress', fallbackKey: 'mac_address'),
      ipv4Address: _readString(
        json,
        'IPv4Address',
        fallbackKey: 'ipv4_address',
      ),
      ipv6Address: _readString(
        json,
        'IPv6Address',
        fallbackKey: 'ipv6_address',
      ),
    );
  }

  final String containerId;
  final String name;
  final String endpointId;
  final String macAddress;
  final String ipv4Address;
  final String ipv6Address;
}

/// Detailed network inspection returned by `InspectNetwork` / `InspectDockerNetwork`.
class DockerNetworkInspection {
  const DockerNetworkInspection({
    required this.id,
    required this.name,
    required this.raw,
    this.created,
    this.scope = '',
    this.driver = '',
    this.enableIpv6 = false,
    this.internal = false,
    this.attachable = false,
    this.ingress = false,
    this.ipamDriver = '',
    this.ipamConfigs = const [],
    this.containers = const [],
    this.options = const {},
    this.labels = const {},
  });

  factory DockerNetworkInspection.fromJson(Map<String, dynamic> json) {
    final ipam = _readMap(json['IPAM'] ?? json['ipam']);
    final rawConfigs = ipam['Config'] ?? ipam['config'];
    final ipamConfigs = <DockerNetworkIpamConfig>[
      if (rawConfigs is List)
        for (final item in rawConfigs.whereType<Map<dynamic, dynamic>>())
          DockerNetworkIpamConfig.fromJson(Map<String, dynamic>.from(item)),
    ];

    final rawContainers = json['Containers'] ?? json['containers'];
    final containers = <DockerNetworkContainerEndpoint>[];
    if (rawContainers is List) {
      for (final item in rawContainers.whereType<Map<dynamic, dynamic>>()) {
        containers.add(
          DockerNetworkContainerEndpoint.fromJson(
            Map<String, dynamic>.from(item),
          ),
        );
      }
    } else if (rawContainers is Map) {
      for (final entry in rawContainers.entries) {
        if (entry.value is Map) {
          containers.add(
            DockerNetworkContainerEndpoint.fromJson(
              Map<String, dynamic>.from(entry.value as Map),
              fallbackContainerId: entry.key.toString(),
            ),
          );
        }
      }
    }

    return DockerNetworkInspection(
      id: _readString(json, 'Id', fallbackKey: 'id'),
      name: _readString(json, 'Name', fallbackKey: 'name'),
      created: _readNullableString(json, 'Created', fallbackKey: 'created'),
      scope: _readString(json, 'Scope', fallbackKey: 'scope'),
      driver: _readString(json, 'Driver', fallbackKey: 'driver'),
      enableIpv6: json['EnableIPv6'] == true || json['enable_ipv6'] == true,
      internal: json['Internal'] == true || json['internal'] == true,
      attachable: json['Attachable'] == true || json['attachable'] == true,
      ingress: json['Ingress'] == true || json['ingress'] == true,
      ipamDriver: _readString(ipam, 'Driver', fallbackKey: 'driver'),
      ipamConfigs: ipamConfigs,
      containers: containers,
      options: _readStringMap(json['Options'] ?? json['options']),
      labels: _readStringMap(json['Labels'] ?? json['labels']),
      raw: Map<String, dynamic>.from(json),
    );
  }

  final String id;
  final String name;
  final String? created;
  final String scope;
  final String driver;
  final bool enableIpv6;
  final bool internal;
  final bool attachable;
  final bool ingress;
  final String ipamDriver;
  final List<DockerNetworkIpamConfig> ipamConfigs;
  final List<DockerNetworkContainerEndpoint> containers;
  final Map<String, String> options;
  final Map<String, String> labels;
  final Map<String, dynamic> raw;
}

/// Server-level Docker prune operations exposed by Komodo `/execute`.
enum ServerPruneKind {
  images(
    rpcType: 'PruneImages',
    label: 'Prune images',
    description: 'Remove unused Docker images not referenced by any container.',
    successMessage: 'Pruned unused images',
    destructive: false,
  ),
  containers(
    rpcType: 'PruneContainers',
    label: 'Prune containers',
    description: 'Remove all stopped containers on this server.',
    successMessage: 'Pruned stopped containers',
    destructive: false,
  ),
  volumes(
    rpcType: 'PruneVolumes',
    label: 'Prune volumes',
    description: 'Remove all unused Docker volumes. Unreferenced data will be permanently lost.',
    successMessage: 'Pruned unused volumes',
    destructive: true,
  ),
  networks(
    rpcType: 'PruneNetworks',
    label: 'Prune networks',
    description: 'Remove all unused Docker networks.',
    successMessage: 'Pruned unused networks',
    destructive: false,
  ),
  buildx(
    rpcType: 'PruneBuildx',
    label: 'Prune Buildx cache',
    description: 'Clear the Docker Buildx cache on this server.',
    successMessage: 'Pruned Buildx cache',
    destructive: false,
  ),
  builders(
    rpcType: 'PruneDockerBuilders',
    label: 'Prune builder cache',
    description: 'Remove dangling Docker builder cache.',
    successMessage: 'Pruned Docker builder cache',
    destructive: false,
  ),
  system(
    rpcType: 'PruneSystem',
    label: 'Prune entire system',
    description: 'Remove all stopped containers, unused networks, dangling images, and build cache.',
    successMessage: 'Pruned Docker system',
    destructive: true,
  );

  ServerPruneKind({
    required this.rpcType,
    required this.label,
    required this.description,
    required this.successMessage,
    required this.destructive,
  });

  final String rpcType;
  final String label;
  final String description;
  final String successMessage;
  final bool destructive;
}

/// Bulk container lifecycle operations across all containers on a server.
enum ServerContainerBulkAction {
  startAll(
    rpcType: 'StartAllContainers',
    label: 'Start all containers',
    confirmMessage: 'Start all stopped containers on this server?',
    confirmLabel: 'Start all',
    successMessage: 'Started all containers',
    destructive: false,
  ),
  restartAll(
    rpcType: 'RestartAllContainers',
    label: 'Restart all containers',
    confirmMessage: 'Restart all running containers on this server? Active connections may drop briefly.',
    confirmLabel: 'Restart all',
    successMessage: 'Restarted all containers',
    destructive: false,
  ),
  pauseAll(
    rpcType: 'PauseAllContainers',
    label: 'Pause all containers',
    confirmMessage: 'Pause all running containers on this server?',
    confirmLabel: 'Pause all',
    successMessage: 'Paused all containers',
    destructive: true,
  ),
  unpauseAll(
    rpcType: 'UnpauseAllContainers',
    label: 'Unpause all containers',
    confirmMessage: 'Resume all paused containers on this server?',
    confirmLabel: 'Unpause all',
    successMessage: 'Unpaused all containers',
    destructive: false,
  ),
  stopAll(
    rpcType: 'StopAllContainers',
    label: 'Stop all containers',
    confirmMessage: 'Stop all running containers on this server? Running services will go offline.',
    confirmLabel: 'Stop all',
    successMessage: 'Stopped all containers',
    destructive: true,
  );

  ServerContainerBulkAction({
    required this.rpcType,
    required this.label,
    required this.confirmMessage,
    required this.confirmLabel,
    required this.successMessage,
    required this.destructive,
  });

  final String rpcType;
  final String label;
  final String confirmMessage;
  final String confirmLabel;
  final String successMessage;
  final bool destructive;
}

String _readString(
  Map<String, dynamic> json,
  String key, {
  String? fallbackKey,
}) {
  final value = json[key] ?? (fallbackKey != null ? json[fallbackKey] : null);
  return value is String ? value : '';
}

String? _readNullableString(
  Map<String, dynamic> json,
  String key, {
  String? fallbackKey,
}) {
  final value = json[key] ?? (fallbackKey != null ? json[fallbackKey] : null);
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _readInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

List<String> _readStringList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}

List<String> _readKeysOrStrings(Object? value) {
  if (value is List) return value.whereType<String>().toList(growable: false);
  if (value is Map) {
    return value.keys.map((k) => k.toString()).toList(growable: false);
  }
  return const [];
}

Map<String, dynamic> _readMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

Map<String, String> _readStringMap(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      entry.key.toString(): entry.value?.toString() ?? '',
  };
}
