import 'package:freezed_annotation/freezed_annotation.dart';

part 'build.freezed.dart';
part 'build.g.dart';

/// Build list item returned by `ListBuilds` (`BuildListItem` in `komodo_client`).
@freezed
sealed class BuildListItem with _$BuildListItem {
  const factory BuildListItem({
    required String id,
    required String name,
    required BuildListItemInfo info,
    @Default(false) bool template,
    @Default([]) List<String> tags,
  }) = _BuildListItem;

  factory BuildListItem.fromJson(Map<String, dynamic> json) =>
      _$BuildListItemFromJson(json);
}

/// Build info returned by `ListBuilds` (`BuildListItemInfo` in `komodo_client`).
@freezed
sealed class BuildListItemInfo with _$BuildListItemInfo {
  const factory BuildListItemInfo({
    @JsonKey(fromJson: _buildStateFromJson, toJson: _buildStateToJson)
    @Default(BuildState.unknown)
    BuildState state,
    @JsonKey(name: 'last_built_at') @Default(0) int lastBuiltAt,
    @Default(BuildVersion()) BuildVersion version,
    @JsonKey(name: 'builder_id') @Default('') String builderId,
    @JsonKey(name: 'linked_repo') @Default('') String linkedRepo,
    @JsonKey(name: 'linked_repo_name') @Default('') String linkedRepoName,
    @Default('') String repo,
    @Default('') String branch,
    @JsonKey(name: 'repo_link') @Default('') String repoLink,
    @JsonKey(name: 'built_hash') String? builtHash,
    @JsonKey(name: 'latest_hash') String? latestHash,
    @JsonKey(name: 'image_registry_domain') String? imageRegistryDomain,
  }) = _BuildListItemInfo;

  factory BuildListItemInfo.fromJson(Map<String, dynamic> json) =>
      _$BuildListItemInfoFromJson(json);
}

/// Build returned by `GetBuild` (`Build` in `komodo_client`).
@freezed
sealed class KomodoBuild with _$KomodoBuild {
  const factory KomodoBuild({
    @JsonKey(readValue: _readId) required String id,
    required String name,
    required BuildConfig config,
    required BuildInfo info,
    @Default('') String description,
    @Default(false) bool template,
    @Default([]) List<String> tags,
  }) = _KomodoBuild;

  factory KomodoBuild.fromJson(Map<String, dynamic> json) =>
      _$KomodoBuildFromJson(json);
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

/// Semantic version used by build resources (`Version` in `komodo_client`).
@freezed
sealed class BuildVersion with _$BuildVersion {
  const factory BuildVersion({
    @Default(0) int major,
    @Default(0) int minor,
    @Default(0) int patch,
  }) = _BuildVersion;

  factory BuildVersion.fromJson(Map<String, dynamic> json) =>
      _$BuildVersionFromJson(json);
}

/// Shell command hook used by Build `pre_build`.
@freezed
sealed class BuildCommand with _$BuildCommand {
  const factory BuildCommand({
    @Default('') String path,
    @Default('') String command,
  }) = _BuildCommand;

  factory BuildCommand.fromJson(Map<String, dynamic> json) =>
      _$BuildCommandFromJson(json);
}

/// Image registry entry configured on a Build (`ImageRegistryConfig`).
@freezed
sealed class BuildImageRegistry with _$BuildImageRegistry {
  const factory BuildImageRegistry({
    @Default('') String domain,
    @Default('') String account,
    @Default('') String organization,
  }) = _BuildImageRegistry;

  factory BuildImageRegistry.fromJson(Map<String, dynamic> json) =>
      _$BuildImageRegistryFromJson(json);
}

/// Historical built version returned by `ListBuildVersions`.
@freezed
sealed class BuildVersionEntry with _$BuildVersionEntry {
  const factory BuildVersionEntry({
    @Default(BuildVersion()) BuildVersion version,
    @Default(0) int ts,
  }) = _BuildVersionEntry;

  factory BuildVersionEntry.fromJson(Map<String, dynamic> json) =>
      _$BuildVersionEntryFromJson(json);
}

/// Daily bucket in `GetBuildMonthlyStats`.
@freezed
sealed class BuildMonthlyStatsDay with _$BuildMonthlyStatsDay {
  const factory BuildMonthlyStatsDay({
    @Default(0) double time,
    @Default(0) double count,
    @Default(0) double ts,
  }) = _BuildMonthlyStatsDay;

  factory BuildMonthlyStatsDay.fromJson(Map<String, dynamic> json) =>
      _$BuildMonthlyStatsDayFromJson(json);
}

/// Monthly build statistics returned by `GetBuildMonthlyStats`.
@freezed
sealed class BuildMonthlyStats with _$BuildMonthlyStats {
  const factory BuildMonthlyStats({
    @JsonKey(name: 'total_time') @Default(0) double totalTime,
    @JsonKey(name: 'total_count') @Default(0) double totalCount,
    @Default([]) List<BuildMonthlyStatsDay> days,
  }) = _BuildMonthlyStats;

  factory BuildMonthlyStats.fromJson(Map<String, dynamic> json) =>
      _$BuildMonthlyStatsFromJson(json);
}

/// Build configuration (`BuildConfig` in `komodo_client`).
@freezed
sealed class BuildConfig with _$BuildConfig {
  const factory BuildConfig({
    @JsonKey(name: 'builder_id') @Default('') String builderId,
    @Default(BuildVersion()) BuildVersion version,
    @JsonKey(name: 'auto_increment_version')
    @Default(false)
    bool autoIncrementVersion,
    @JsonKey(name: 'image_name') @Default('') String imageName,
    @JsonKey(name: 'image_tag') @Default('') String imageTag,
    @JsonKey(name: 'linked_repo') @Default('') String linkedRepo,
    @JsonKey(name: 'git_provider') @Default('') String gitProvider,
    @JsonKey(name: 'git_https') @Default(true) bool gitHttps,
    @JsonKey(name: 'git_account') @Default('') String gitAccount,
    @Default('') String repo,
    @Default('') String branch,
    @Default('') String commit,
    @JsonKey(name: 'webhook_enabled') @Default(false) bool webhookEnabled,
    @JsonKey(name: 'webhook_secret') @Default('') String webhookSecret,
    @JsonKey(name: 'files_on_host') @Default(false) bool filesOnHost,
    @JsonKey(name: 'build_path') @Default('') String buildPath,
    @JsonKey(name: 'dockerfile_path') @Default('') String dockerfilePath,
    @JsonKey(name: 'image_registry')
    @Default([])
    List<BuildImageRegistry> imageRegistry,
    @JsonKey(name: 'skip_secret_interp') @Default(false) bool skipSecretInterp,
    @JsonKey(name: 'use_buildx') @Default(false) bool useBuildx,
    @JsonKey(name: 'extra_args') @Default([]) List<String> extraArgs,
    @JsonKey(name: 'pre_build') @Default(BuildCommand()) BuildCommand preBuild,
    @Default('') String dockerfile,
    @JsonKey(name: 'build_args') @Default('') String buildArgs,
    @JsonKey(name: 'secret_args') @Default('') String secretArgs,
    @Default('') String labels,
  }) = _BuildConfig;

  factory BuildConfig.fromJson(Map<String, dynamic> json) =>
      _$BuildConfigFromJson(json);
}

/// Build info returned by `GetBuild` (`BuildInfo` in `komodo_client`).
@freezed
sealed class BuildInfo with _$BuildInfo {
  const factory BuildInfo({
    @JsonKey(name: 'last_built_at') @Default(0) int lastBuiltAt,
    @JsonKey(name: 'built_hash') String? builtHash,
    @JsonKey(name: 'built_message') String? builtMessage,
    @JsonKey(name: 'built_contents') String? builtContents,
    @JsonKey(name: 'remote_path') String? remotePath,
    @JsonKey(name: 'remote_contents') String? remoteContents,
    @JsonKey(name: 'remote_error') String? remoteError,
    @JsonKey(name: 'latest_hash') String? latestHash,
    @JsonKey(name: 'latest_message') String? latestMessage,
  }) = _BuildInfo;

  factory BuildInfo.fromJson(Map<String, dynamic> json) =>
      _$BuildInfoFromJson(json);
}

/// The state of a build.
enum BuildState { building, ok, failed, unknown }

BuildState _buildStateFromJson(Object? value) {
  if (value is! String) return BuildState.unknown;
  final normalized = value.trim().toLowerCase().replaceAll('_', '');
  return switch (normalized) {
    'building' => BuildState.building,
    'ok' => BuildState.ok,
    'failed' => BuildState.failed,
    _ => BuildState.unknown,
  };
}

String _buildStateToJson(BuildState value) {
  return switch (value) {
    BuildState.building => 'Building',
    BuildState.ok => 'Ok',
    BuildState.failed => 'Failed',
    BuildState.unknown => 'Unknown',
  };
}

extension BuildStateX on BuildState {
  bool get isRunning => this == BuildState.building;

  String get displayName {
    return switch (this) {
      BuildState.building => 'Building',
      BuildState.ok => 'Ok',
      BuildState.failed => 'Failed',
      BuildState.unknown => 'Unknown',
    };
  }
}

extension BuildVersionX on BuildVersion {
  String get label => '$major.$minor.$patch';
}
