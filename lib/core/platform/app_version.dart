import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// App version and build number reported by the host platform bundle/package.
@immutable
class AppVersion {
  const AppVersion({required this.version, required this.buildNumber});

  final String version;
  final String buildNumber;

  /// Human-readable label, e.g. `v0.8.1 (13)` or `v0.8.1`.
  String get display {
    final trimmedVersion = version.trim();
    if (trimmedVersion.isEmpty) return '';
    final prefixed = trimmedVersion.toLowerCase().startsWith('v')
        ? trimmedVersion
        : 'v$trimmedVersion';
    final trimmedBuild = buildNumber.trim();
    if (trimmedBuild.isEmpty) return prefixed;
    return '$prefixed ($trimmedBuild)';
  }

  /// Short label without build number, e.g. `v0.8.1`.
  String get shortDisplay {
    final trimmedVersion = version.trim();
    if (trimmedVersion.isEmpty) return '';
    return trimmedVersion.toLowerCase().startsWith('v')
        ? trimmedVersion
        : 'v$trimmedVersion';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AppVersion &&
            other.version == version &&
            other.buildNumber == buildNumber;
  }

  @override
  int get hashCode => Object.hash(version, buildNumber);
}

const _appVersionChannel = MethodChannel('app.komodo_go/app_version');

/// Fetches the running app's version and build number from the platform.
///
/// Returns `null` on unsupported platforms or in unit tests without a native
/// channel handler.
Future<AppVersion?> loadAppVersion({
  MethodChannel channel = _appVersionChannel,
}) async {
  try {
    final raw = await channel.invokeMethod<Map<Object?, Object?>>('getVersion');
    if (raw == null) return null;
    final version = raw['version']?.toString().trim() ?? '';
    final buildNumber = raw['buildNumber']?.toString().trim() ?? '';
    if (version.isEmpty) return null;
    return AppVersion(version: version, buildNumber: buildNumber);
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

final appVersionProvider = FutureProvider<AppVersion?>((ref) {
  return loadAppVersion();
});
