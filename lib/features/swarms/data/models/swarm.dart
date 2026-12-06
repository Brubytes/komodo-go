/// Docker Swarm models for Komodo Core 2.x.
library;

enum SwarmState {
  healthy('Healthy'),
  unhealthy('Unhealthy'),
  down('Down'),
  unknown('Unknown');

  SwarmState(this.label);
  final String label;

  static SwarmState fromApi(String? value) =>
      switch (value?.trim().toLowerCase()) {
        'healthy' => SwarmState.healthy,
        'unhealthy' => SwarmState.unhealthy,
        'down' => SwarmState.down,
        _ => SwarmState.unknown,
      };
}

class SwarmListItem {
  const SwarmListItem({
    required this.id,
    required this.name,
    this.template = false,
    this.tags = const [],
    this.serverIds = const [],
    this.state = SwarmState.unknown,
    this.error,
  });

  factory SwarmListItem.fromJson(Map<String, dynamic> json) {
    final info = json['info'] is Map
        ? Map<String, dynamic>.from(json['info'] as Map)
        : const <String, dynamic>{};
    return SwarmListItem(
      id: _parseId(json),
      name: json['name'] as String? ?? '',
      template: json['template'] == true,
      tags: _stringList(json['tags']),
      serverIds: _stringList(info['server_ids']),
      state: SwarmState.fromApi(info['state']?.toString()),
      error: _nullableString(info['err']),
    );
  }

  final String id;
  final String name;
  final bool template;
  final List<String> tags;
  final List<String> serverIds;
  final SwarmState state;
  final String? error;
}

class SwarmDetail {
  const SwarmDetail({
    required this.id,
    required this.name,
    this.description = '',
    this.template = false,
    this.tags = const [],
    this.serverIds = const [],
    this.links = const [],
    this.sendUnhealthyAlerts = true,
    this.updatedAt = 0,
  });

  factory SwarmDetail.fromJson(Map<String, dynamic> json) {
    final config = json['config'] is Map
        ? Map<String, dynamic>.from(json['config'] as Map)
        : const <String, dynamic>{};
    return SwarmDetail(
      id: _parseId(json),
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      template: json['template'] == true,
      tags: _stringList(json['tags']),
      serverIds: _stringList(config['server_ids']),
      links: _stringList(config['links']),
      sendUnhealthyAlerts: config['send_unhealthy_alerts'] != false,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final String description;
  final bool template;
  final List<String> tags;
  final List<String> serverIds;
  final List<String> links;
  final bool sendUnhealthyAlerts;
  final int updatedAt;
}

class SwarmNodeItem {
  const SwarmNodeItem({
    required this.id,
    required this.hostname,
    this.name,
    this.role = '',
    this.availability = '',
    this.state = '',
    this.managerAddr,
    this.labels = const {},
    this.createdAt,
    this.updatedAt,
  });

  factory SwarmNodeItem.fromJson(Map<String, dynamic> json) {
    return SwarmNodeItem(
      id: _str(json, 'ID', 'id'),
      name: _nullableString(json['Name'] ?? json['name']),
      hostname: _str(json, 'Hostname', 'hostname'),
      role: _str(json, 'Role', 'role'),
      availability: _str(json, 'Availability', 'availability'),
      state: _str(json, 'State', 'state'),
      managerAddr: _nullableString(json['ManagerAddr'] ?? json['manager_addr']),
      labels: _stringMap(json['Labels'] ?? json['labels']),
      createdAt: _nullableString(json['CreatedAt'] ?? json['created_at']),
      updatedAt: _nullableString(json['UpdatedAt'] ?? json['updated_at']),
    );
  }

  final String id;
  final String? name;
  final String hostname;
  final String role;
  final String availability;
  final String state;
  final String? managerAddr;
  final Map<String, String> labels;
  final String? createdAt;
  final String? updatedAt;

  String get displayName =>
      (name != null && name!.isNotEmpty) ? name! : hostname;
  bool get isManager => role.toLowerCase() == 'manager';
  bool get isReady => state.toLowerCase() == 'ready';
}

class SwarmServiceItem {
  const SwarmServiceItem({
    required this.id,
    required this.name,
    this.image = '',
    this.runtime = '',
    this.mode = '',
    this.replicas,
    this.runningTasks = 0,
    this.desiredTasks = 0,
    this.completedTasks = 0,
    this.state = SwarmState.unknown,
    this.configs = const [],
    this.secrets = const [],
    this.createdAt,
    this.updatedAt,
  });

  factory SwarmServiceItem.fromJson(Map<String, dynamic> json) {
    return SwarmServiceItem(
      id: _str(json, 'ID', 'id'),
      name: _str(json, 'Name', 'name'),
      image: _str(json, 'Image', 'image'),
      runtime: _str(json, 'Runtime', 'runtime'),
      mode: _str(json, 'Mode', 'mode'),
      replicas: _int(json['Replicas'] ?? json['replicas']),
      runningTasks: _int(json['RunningTasks'] ?? json['running_tasks']) ?? 0,
      desiredTasks: _int(json['DesiredTasks'] ?? json['desired_tasks']) ?? 0,
      completedTasks:
          _int(json['CompletedTasks'] ?? json['completed_tasks']) ?? 0,
      state: SwarmState.fromApi((json['State'] ?? json['state'])?.toString()),
      configs: _stringList(json['Configs']),
      secrets: _stringList(json['Secrets']),
      createdAt: _nullableString(json['CreatedAt']),
      updatedAt: _nullableString(json['UpdatedAt']),
    );
  }

  final String id;
  final String name;
  final String image;
  final String runtime;
  final String mode;
  final int? replicas;
  final int runningTasks;
  final int desiredTasks;
  final int completedTasks;
  final SwarmState state;
  final List<String> configs;
  final List<String> secrets;
  final String? createdAt;
  final String? updatedAt;

  /// Strips `@sha256:...` digest suffix for compact display.
  String get shortImage {
    final atIndex = image.indexOf('@sha256:');
    return atIndex == -1 ? image : image.substring(0, atIndex);
  }
}

class SwarmTaskItem {
  const SwarmTaskItem({
    required this.id,
    this.name,
    this.nodeId = '',
    this.serviceId = '',
    this.containerId = '',
    this.state = '',
    this.desiredState = '',
    this.createdAt,
    this.updatedAt,
  });

  factory SwarmTaskItem.fromJson(Map<String, dynamic> json) {
    return SwarmTaskItem(
      id: _str(json, 'ID', 'id'),
      name: _nullableString(json['Name']),
      nodeId: _str(json, 'NodeID', 'node_id'),
      serviceId: _str(json, 'ServiceID', 'service_id'),
      containerId: _str(json, 'ContainerID', 'container_id'),
      state: _str(json, 'State', 'state'),
      desiredState: _str(json, 'DesiredState', 'desired_state'),
      createdAt: _nullableString(json['CreatedAt']),
      updatedAt: _nullableString(json['UpdatedAt']),
    );
  }

  final String id;
  final String? name;
  final String nodeId;
  final String serviceId;
  final String containerId;
  final String state;
  final String desiredState;
  final String? createdAt;
  final String? updatedAt;

  String get shortContainerId =>
      containerId.length <= 12 ? containerId : containerId.substring(0, 12);
}

class SwarmConfigItem {
  const SwarmConfigItem({
    required this.id,
    required this.name,
    this.inUse = false,
    this.createdAt,
    this.updatedAt,
  });

  factory SwarmConfigItem.fromJson(Map<String, dynamic> json) {
    return SwarmConfigItem(
      id: _str(json, 'ID', 'id'),
      name: _str(json, 'Name', 'name'),
      inUse: json['InUse'] == true || json['in_use'] == true,
      createdAt: _nullableString(json['CreatedAt']),
      updatedAt: _nullableString(json['UpdatedAt']),
    );
  }

  final String id;
  final String name;
  final bool inUse;
  final String? createdAt;
  final String? updatedAt;
}

class SwarmSecretItem {
  const SwarmSecretItem({
    required this.id,
    required this.name,
    this.driver,
    this.inUse = false,
    this.createdAt,
    this.updatedAt,
  });

  factory SwarmSecretItem.fromJson(Map<String, dynamic> json) {
    return SwarmSecretItem(
      id: _str(json, 'ID', 'id'),
      name: _str(json, 'Name', 'name'),
      driver: _nullableString(json['Driver']),
      inUse: json['InUse'] == true || json['in_use'] == true,
      createdAt: _nullableString(json['CreatedAt']),
      updatedAt: _nullableString(json['UpdatedAt']),
    );
  }

  final String id;
  final String name;
  final String? driver;
  final bool inUse;
  final String? createdAt;
  final String? updatedAt;
}

class SwarmServiceLog {
  const SwarmServiceLog({
    this.stage = '',
    this.command = '',
    this.stdout = '',
    this.stderr = '',
    this.success = true,
  });

  factory SwarmServiceLog.fromJson(Map<String, dynamic> json) {
    return SwarmServiceLog(
      stage: json['stage'] as String? ?? '',
      command: json['command'] as String? ?? '',
      stdout: json['stdout'] as String? ?? '',
      stderr: json['stderr'] as String? ?? '',
      success: json['success'] != false,
    );
  }

  final String stage;
  final String command;
  final String stdout;
  final String stderr;
  final bool success;

  String get combinedOutput {
    final parts = <String>[
      if (stdout.trim().isNotEmpty) stdout.trimRight(),
      if (stderr.trim().isNotEmpty) stderr.trimRight(),
    ];
    return parts.join('\n');
  }
}

String _parseId(Map<String, dynamic> json) {
  final raw = json['id'] ?? json['_id'];
  if (raw is String) return raw;
  if (raw is Map && raw[r'$oid'] is String) return raw[r'$oid'] as String;
  return '';
}

String _str(Map<String, dynamic> json, String primary, String fallback) {
  final value = json[primary] ?? json[fallback];
  return value is String ? value : '';
}

/// Lenient int parsing: accepts numbers and numeric strings.
int? _int(Object? value) => switch (value) {
  final num n => n.toInt(),
  final String s => int.tryParse(s.trim()),
  _ => null,
};

String? _nullableString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}

Map<String, String> _stringMap(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final e in value.entries) e.key.toString(): e.value?.toString() ?? '',
  };
}
