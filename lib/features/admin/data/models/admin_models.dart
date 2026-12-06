/// Models for Komodo Admin & Core Maintenance (Users, Groups, Onboarding Keys,
/// Core Info, and TOML Export).
library;

/// Extracts a string ID from either a plain string or MongoDB Extended JSON
/// `{"$oid": "..."}`.
String parseKomodoObjectId(Map<String, dynamic> json) {
  final raw = json['_id'] ?? json['id'];
  if (raw is String) return raw;
  if (raw is Map) {
    final oid = raw[r'$oid'];
    if (oid is String) return oid;
  }
  return '';
}

class KomodoUser {
  const KomodoUser({
    required this.id,
    required this.username,
    this.enabled = true,
    this.superAdmin = false,
    this.admin = false,
    this.createServerPermissions = false,
    this.createBuildPermissions = false,
    this.configType = 'Local',
    this.serviceDescription = '',
    this.updatedAt = 0,
  });

  factory KomodoUser.fromJson(Map<String, dynamic> json) {
    final config = json['config'];
    var configType = 'Local';
    var serviceDescription = '';
    if (config is Map) {
      configType = config['type']?.toString() ?? 'Local';
      final data = config['data'];
      if (data is Map && data['description'] is String) {
        serviceDescription = data['description'] as String;
      }
    }
    return KomodoUser(
      id: parseKomodoObjectId(json),
      username: json['username'] as String? ?? '',
      enabled: json['enabled'] == true,
      superAdmin: json['super_admin'] == true,
      admin: json['admin'] == true,
      createServerPermissions: json['create_server_permissions'] == true,
      createBuildPermissions: json['create_build_permissions'] == true,
      configType: configType,
      serviceDescription: serviceDescription,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String username;
  final bool enabled;
  final bool superAdmin;
  final bool admin;
  final bool createServerPermissions;
  final bool createBuildPermissions;
  final String configType;
  final String serviceDescription;
  final int updatedAt;

  bool get isServiceUser => configType.toLowerCase() == 'service';
}

class KomodoUserGroup {
  const KomodoUserGroup({
    required this.id,
    required this.name,
    this.everyone = false,
    this.users = const [],
    this.updatedAt = 0,
  });

  factory KomodoUserGroup.fromJson(Map<String, dynamic> json) {
    return KomodoUserGroup(
      id: parseKomodoObjectId(json),
      name: json['name'] as String? ?? '',
      everyone: json['everyone'] == true,
      users: (json['users'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String name;
  final bool everyone;
  final List<String> users;
  final int updatedAt;
}

class ServiceUserApiKey {
  const ServiceUserApiKey({
    required this.key,
    required this.userId,
    required this.name,
    this.createdAt = 0,
    this.expires = 0,
  });

  factory ServiceUserApiKey.fromJson(Map<String, dynamic> json) {
    return ServiceUserApiKey(
      key: json['key'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      expires: (json['expires'] as num?)?.toInt() ?? 0,
    );
  }

  final String key;
  final String userId;
  final String name;
  final int createdAt;
  final int expires;
}

class CreatedApiKeySecret {
  const CreatedApiKeySecret({required this.key, required this.secret});

  factory CreatedApiKeySecret.fromJson(Map<String, dynamic> json) {
    return CreatedApiKeySecret(
      key: json['key'] as String? ?? '',
      secret: json['secret'] as String? ?? '',
    );
  }

  final String key;
  final String secret;
}

class OnboardingKey {
  const OnboardingKey({
    required this.publicKey,
    required this.name,
    this.enabled = true,
    this.expires = 0,
    this.onboarded = const [],
    this.createdAt = 0,
    this.tags = const [],
    this.privileged = false,
    this.copyServer = '',
    this.createBuilder = false,
  });

  factory OnboardingKey.fromJson(Map<String, dynamic> json) {
    return OnboardingKey(
      publicKey: json['public_key'] as String? ?? '',
      name: json['name'] as String? ?? '',
      enabled: json['enabled'] == true,
      expires: (json['expires'] as num?)?.toInt() ?? 0,
      onboarded: (json['onboarded'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      privileged: json['privileged'] == true,
      copyServer: json['copy_server'] as String? ?? '',
      createBuilder: json['create_builder'] == true,
    );
  }

  final String publicKey;
  final String name;
  final bool enabled;
  final int expires;
  final List<String> onboarded;
  final int createdAt;
  final List<String> tags;
  final bool privileged;
  final String copyServer;
  final bool createBuilder;

  String get shortPublicKey =>
      publicKey.length <= 24 ? publicKey : '${publicKey.substring(0, 24)}…';
}

class CreatedOnboardingKey {
  const CreatedOnboardingKey({
    required this.privateKey,
    required this.created,
  });

  factory CreatedOnboardingKey.fromJson(Map<String, dynamic> json) {
    final createdMap = json['created'] is Map
        ? Map<String, dynamic>.from(json['created'] as Map)
        : const <String, dynamic>{};
    return CreatedOnboardingKey(
      privateKey: json['private_key'] as String? ?? '',
      created: OnboardingKey.fromJson(createdMap),
    );
  }

  final String privateKey;
  final OnboardingKey created;
}

class KomodoCoreInfo {
  const KomodoCoreInfo({
    this.title = '',
    this.monitoringInterval = '',
    this.webhookBaseUrl = '',
    this.transparentMode = false,
    this.uiWriteDisabled = false,
    this.disableNonAdminCreate = false,
    this.timezone = '',
    this.publicKey = '',
    this.defaultPaginationLimit = 50,
  });

  factory KomodoCoreInfo.fromJson(Map<String, dynamic> json) {
    return KomodoCoreInfo(
      title: json['title'] as String? ?? '',
      monitoringInterval: json['monitoring_interval'] as String? ?? '',
      webhookBaseUrl: json['webhook_base_url'] as String? ?? '',
      transparentMode: json['transparent_mode'] == true,
      uiWriteDisabled: json['ui_write_disabled'] == true,
      disableNonAdminCreate: json['disable_non_admin_create'] == true,
      timezone: json['timezone'] as String? ?? '',
      publicKey: json['public_key'] as String? ?? '',
      defaultPaginationLimit:
          (json['default_pagination_limit'] as num?)?.toInt() ?? 50,
    );
  }

  final String title;
  final String monitoringInterval;
  final String webhookBaseUrl;
  final bool transparentMode;
  final bool uiWriteDisabled;
  final bool disableNonAdminCreate;
  final String timezone;
  final String publicKey;
  final int defaultPaginationLimit;
}
