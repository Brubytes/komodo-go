import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/providers/dio_provider.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/presentation/providers/target_name_cache_provider.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_ref.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'target_display_name_provider.g.dart';

/// How long a generic fallback ("Server") is shown before the next look at the
/// target tries to resolve its name again.
@visibleForTesting
Duration fallbackNameLifetime = const Duration(seconds: 30);

/// Display name of an alert/update target, resolved once per target.
///
/// Kept alive so list tiles that scroll out and back in get the name in the
/// same frame. An auto-disposed provider would restart as loading, and a tile
/// whose height depends on the name would resize above the viewport, which
/// makes a lazy list correct its scroll offset (visible as flicker while
/// scrolling up). Entries are tiny and the name cache is unbounded per
/// connection anyway. Only a fallback name is looked up again.
@Riverpod(keepAlive: true)
Future<String> targetDisplayName(Ref ref, ResourceTarget target) async {
  final connectionId = ref.watch(
    activeConnectionProvider.select((active) => active?.connectionId),
  );
  if (connectionId == null || connectionId.isEmpty) {
    return target.displayName;
  }

  final cache = ref.read(targetNameCacheProvider.notifier);
  final existing = cache.peek(connectionId: connectionId, target: target);
  if (existing != null && existing.isNotEmpty) {
    return existing;
  }

  final name = await cache.getOrFetch(
    connectionId: connectionId,
    target: target,
    fetch: () => _fetchName(ref, target),
    shouldCache: (name) => name != target.displayName,
  );
  if (name == target.displayName && ref.mounted) {
    final age = Stopwatch()..start();
    ref.onResume(() {
      if (age.elapsed < fallbackNameLifetime) return;
      // Riverpod forbids using `ref` directly inside a life-cycle callback.
      scheduleMicrotask(() {
        if (ref.mounted) ref.invalidateSelf();
      });
    });
  }
  return name;
}

Future<String> _fetchName(Ref ref, ResourceTarget target) async {
  final resolver = ref.watch(resourceNameResolverProvider);
  final name = await resolver(_resourceRefFor(target));
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty ? target.displayName : trimmed;
}

ResourceRef _resourceRefFor(ResourceTarget target) {
  return ResourceRef(kind: _kindFor(target.type), id: target.id);
}

ResourceKind _kindFor(ResourceTargetType type) {
  return switch (type) {
    ResourceTargetType.system => ResourceKind.system,
    ResourceTargetType.server => ResourceKind.servers,
    ResourceTargetType.stack => ResourceKind.stacks,
    ResourceTargetType.deployment => ResourceKind.deployments,
    ResourceTargetType.build => ResourceKind.builds,
    ResourceTargetType.repo => ResourceKind.repos,
    ResourceTargetType.procedure => ResourceKind.procedures,
    ResourceTargetType.action => ResourceKind.actions,
    ResourceTargetType.builder => ResourceKind.builders,
    ResourceTargetType.alerter => ResourceKind.alerters,
    ResourceTargetType.resourceSync => ResourceKind.syncs,
    ResourceTargetType.unknown => ResourceKind.unknown,
  };
}
