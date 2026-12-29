import 'package:freezed_annotation/freezed_annotation.dart';

part 'server.freezed.dart';
part 'server.g.dart';

/// Represents a server managed by Komodo.
@freezed
sealed class Server with _$Server {
  const factory Server({
    @JsonKey(readValue: _readId) required String id,
    required String name,
    String? description,
    @Default([]) List<String> tags,
    @Default(false) bool template,
    ServerInfo? info,
    ServerConfig? config,
  }) = _Server;

  const Server._();

  factory Server.fromJson(Map<String, dynamic> json) => _$ServerFromJson(json);

  /// Gets the server address from either info or config.
  /// `GetServer` returns an `info` without an address (only public keys), so
  /// an empty `info.address` must fall back to the config's address.
  String get address {
    final infoAddress = info?.address ?? '';
    if (infoAddress.isNotEmpty) return infoAddress;
    return config?.address ?? '';
  }

  /// Gets the server state from info.
  ServerState get state => info?.state ?? ServerState.unknown;
}

/// Reads the id from either 'id' or '_id.$oid' format.
Object? _readId(Map<dynamic, dynamic> json, String key) {
  if (json.containsKey('id')) {
    return json['id'];
  }
  if (json.containsKey('_id')) {
    final id = json['_id'];
    if (id is Map && id.containsKey(r'$oid')) {
      return id[r'$oid'];
    }
    return id;
  }
  return null;
}

/// Server configuration (from detail endpoint).
@freezed
sealed class ServerConfig with _$ServerConfig {
  const factory ServerConfig({
    @Default('') String address,
    @JsonKey(name: 'external_address') @Default('') String externalAddress,
    @Default('') String region,
    @Default(true) bool enabled,
    @JsonKey(name: 'timeout_seconds') @Default(0) int timeoutSeconds,

    /// Server passkey (sensitive) - do not display in UI.
    @Default('') String passkey,
    @JsonKey(name: 'ignore_mounts') @Default([]) List<String> ignoreMounts,
    @JsonKey(name: 'stats_monitoring') @Default(true) bool statsMonitoring,
    @JsonKey(name: 'auto_prune') @Default(false) bool autoPrune,
    @Default([]) List<String> links,
    @JsonKey(name: 'send_unreachable_alerts')
    @Default(true)
    bool sendUnreachableAlerts,
    @JsonKey(name: 'send_cpu_alerts') @Default(true) bool sendCpuAlerts,
    @JsonKey(name: 'send_mem_alerts') @Default(true) bool sendMemAlerts,
    @JsonKey(name: 'send_disk_alerts') @Default(true) bool sendDiskAlerts,
    @JsonKey(name: 'send_version_mismatch_alerts')
    @Default(true)
    bool sendVersionMismatchAlerts,
    @JsonKey(name: 'cpu_warning') @Default(0) double cpuWarning,
    @JsonKey(name: 'cpu_critical') @Default(0) double cpuCritical,
    @JsonKey(name: 'mem_warning') @Default(0) double memWarning,
    @JsonKey(name: 'mem_critical') @Default(0) double memCritical,
    @JsonKey(name: 'disk_warning') @Default(0) double diskWarning,
    @JsonKey(name: 'disk_critical') @Default(0) double diskCritical,
    @JsonKey(name: 'maintenance_windows')
    @Default([])
    List<MaintenanceWindow> maintenanceWindows,
  }) = _ServerConfig;

  factory ServerConfig.fromJson(Map<String, dynamic> json) =>
      _$ServerConfigFromJson(json);
}

@freezed
sealed class MaintenanceWindow with _$MaintenanceWindow {
  const factory MaintenanceWindow({
    @Default('') String name,
    @Default('') String description,
    @JsonKey(
      name: 'schedule_type',
      fromJson: _maintenanceScheduleTypeFromJson,
      toJson: _maintenanceScheduleTypeToJson,
    )
    @Default(MaintenanceScheduleType.daily)
    MaintenanceScheduleType scheduleType,
    @JsonKey(name: 'day_of_week') @Default('') String dayOfWeek,
    @Default('') String date,
    @Default(0) int hour,
    @Default(0) int minute,
    @JsonKey(name: 'duration_minutes') @Default(0) int durationMinutes,
    @Default('') String timezone,
    @Default(false) bool enabled,
  }) = _MaintenanceWindow;

  factory MaintenanceWindow.fromJson(Map<String, dynamic> json) =>
      _$MaintenanceWindowFromJson(json);
}

enum MaintenanceScheduleType { daily, weekly, oneTime }

MaintenanceScheduleType _maintenanceScheduleTypeFromJson(Object? value) {
  if (value is! String) return MaintenanceScheduleType.daily;
  final normalized = value.trim().toLowerCase().replaceAll('_', '');
  return switch (normalized) {
    'daily' => MaintenanceScheduleType.daily,
    'weekly' => MaintenanceScheduleType.weekly,
    'onetime' => MaintenanceScheduleType.oneTime,
    _ => MaintenanceScheduleType.daily,
  };
}

String _maintenanceScheduleTypeToJson(MaintenanceScheduleType value) {
  return switch (value) {
    MaintenanceScheduleType.daily => 'Daily',
    MaintenanceScheduleType.weekly => 'Weekly',
    MaintenanceScheduleType.oneTime => 'OneTime',
  };
}

/// Server information from the API (from list endpoint).
@freezed
sealed class ServerInfo with _$ServerInfo {
  const factory ServerInfo({
    @JsonKey(fromJson: _serverStateFromJson, toJson: _serverStateToJson)
    @Default(ServerState.unknown)
    ServerState state,
    @Default('') String region,
    @Default('') String address,
    @JsonKey(name: 'external_address') @Default('') String externalAddress,
    @Default('') String version,
    @JsonKey(name: 'send_unreachable_alerts')
    @Default(true)
    bool sendUnreachableAlerts,
    @JsonKey(name: 'send_cpu_alerts') @Default(true) bool sendCpuAlerts,
    @JsonKey(name: 'send_mem_alerts') @Default(true) bool sendMemAlerts,
    @JsonKey(name: 'send_disk_alerts') @Default(true) bool sendDiskAlerts,
    @JsonKey(name: 'send_version_mismatch_alerts')
    @Default(true)
    bool sendVersionMismatchAlerts,
    @JsonKey(name: 'terminals_disabled') @Default(false) bool terminalsDisabled,
    @JsonKey(
      name: 'container_terminals_disabled',
      readValue: readContainerTerminalsDisabled,
    )
    @Default(false)
    bool containerExecDisabled,

    /// Current usage (Komodo 2.3+); null while the server is unreachable.
    @JsonKey(name: 'stats') ServerUsage? usage,

    /// From when [usage] needs attention (Komodo 2.4+).
    @JsonKey(name: 'alerting_thresholds') ServerThresholds? thresholds,
  }) = _ServerInfo;

  factory ServerInfo.fromJson(Map<String, dynamic> json) =>
      _$ServerInfoFromJson(json);
}

/// The part of a server's system stats that `ListServers` includes.
@freezed
sealed class ServerUsage with _$ServerUsage {
  const factory ServerUsage({
    @JsonKey(name: 'cpu_perc') @Default(0) double cpuPercent,
    @JsonKey(name: 'mem_used_gb') @Default(0) double memUsedGb,
    @JsonKey(name: 'mem_total_gb') @Default(0) double memTotalGb,
    @JsonKey(name: 'disk_used_gb') @Default(0) double diskUsedGb,
    @JsonKey(name: 'disk_total_gb') @Default(0) double diskTotalGb,
  }) = _ServerUsage;

  const ServerUsage._();

  factory ServerUsage.fromJson(Map<String, dynamic> json) =>
      _$ServerUsageFromJson(json);

  double get memPercent => memTotalGb > 0 ? memUsedGb / memTotalGb * 100 : 0;

  double get diskPercent =>
      diskTotalGb > 0 ? diskUsedGb / diskTotalGb * 100 : 0;
}

/// Usage in percent from which Komodo raises alerts.
@freezed
sealed class ServerThresholds with _$ServerThresholds {
  const factory ServerThresholds({
    @JsonKey(name: 'cpu_warning') double? cpuWarning,
    @JsonKey(name: 'cpu_critical') double? cpuCritical,
    @JsonKey(name: 'mem_warning') double? memWarning,
    @JsonKey(name: 'mem_critical') double? memCritical,
    @JsonKey(name: 'disk_warning') double? diskWarning,
    @JsonKey(name: 'disk_critical') double? diskCritical,
  }) = _ServerThresholds;

  factory ServerThresholds.fromJson(Map<String, dynamic> json) =>
      _$ServerThresholdsFromJson(json);
}

/// Komodo 2.x names this flag `container_terminals_disabled`; older Core
/// versions used `container_exec_disabled`.
Object? readContainerTerminalsDisabled(
  Map<dynamic, dynamic> json,
  String key,
) => json['container_terminals_disabled'] ?? json['container_exec_disabled'];

/// The state of a server.
enum ServerState { ok, notOk, disabled, unknown }

ServerState _serverStateFromJson(Object? value) {
  if (value is! String) return ServerState.unknown;
  final normalized = value.trim().toLowerCase().replaceAll('_', '');
  return switch (normalized) {
    'ok' => ServerState.ok,
    'notok' => ServerState.notOk,
    'disabled' => ServerState.disabled,
    _ => ServerState.unknown,
  };
}

String _serverStateToJson(ServerState value) {
  return switch (value) {
    ServerState.ok => 'Ok',
    ServerState.notOk => 'NotOk',
    ServerState.disabled => 'Disabled',
    ServerState.unknown => 'Unknown',
  };
}
