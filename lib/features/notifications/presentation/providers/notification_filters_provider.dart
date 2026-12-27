import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';

/// Filters for the Alerts tab. History contains resolved alerts only.
@immutable
class AlertFilters {
  const AlertFilters({
    this.unresolvedOnly = true,
    this.level,
    this.targetType,
  });

  final bool unresolvedOnly;
  final SeverityLevel? level;
  final ResourceTargetType? targetType;

  bool get isDefault => unresolvedOnly && level == null && targetType == null;

  bool get criticalOnly => level == SeverityLevel.critical;

  AlertFilters copyWith({
    bool? unresolvedOnly,
    SeverityLevel? level,
    bool clearLevel = false,
    ResourceTargetType? targetType,
    bool clearTargetType = false,
  }) {
    return AlertFilters(
      unresolvedOnly: unresolvedOnly ?? this.unresolvedOnly,
      level: clearLevel ? null : (level ?? this.level),
      targetType: clearTargetType ? null : (targetType ?? this.targetType),
    );
  }

  Map<String, dynamic> toApiQuery() {
    return <String, dynamic>{
      'resolved': !unresolvedOnly,
      if (level != null) 'level': level!.apiValue,
      if (targetType != null) 'target.type': targetType!.apiType,
    };
  }

  List<Alert> apply(List<Alert> alerts) {
    final matching = alerts
        .where((alert) => alert.resolved != unresolvedOnly)
        .where((alert) => level == null || alert.level == level)
        .where(
          (alert) => targetType == null || alert.target?.type == targetType,
        )
        .toList();
    if (unresolvedOnly) {
      int rank(SeverityLevel level) => switch (level) {
        SeverityLevel.critical => 0,
        SeverityLevel.warning => 1,
        SeverityLevel.ok => 2,
        SeverityLevel.unknown => 3,
      };
      matching.sort((a, b) {
        final severity = rank(a.level).compareTo(rank(b.level));
        if (severity != 0) return severity;
        final newest = b.ts.compareTo(a.ts);
        return newest != 0 ? newest : a.id.compareTo(b.id);
      });
    }
    return matching;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AlertFilters &&
            other.unresolvedOnly == unresolvedOnly &&
            other.level == level &&
            other.targetType == targetType;
  }

  @override
  int get hashCode => Object.hash(unresolvedOnly, level, targetType);
}

class AlertFiltersNotifier extends Notifier<AlertFilters> {
  @override
  AlertFilters build() => const AlertFilters();

  AlertFilters get filters => state;
  set filters(AlertFilters value) => state = value;
}

final alertFiltersProvider =
    NotifierProvider<AlertFiltersNotifier, AlertFilters>(
      AlertFiltersNotifier.new,
    );

/// Filters for the Updates tab. All updates are shown by default.
@immutable
class UpdateFilters {
  const UpdateFilters({this.status, this.targetType});

  final UpdateStatus? status;
  final ResourceTargetType? targetType;

  bool get isDefault => status == null && targetType == null;

  bool get failedOnly => status == UpdateStatus.failed;

  UpdateFilters copyWith({
    UpdateStatus? status,
    bool clearStatus = false,
    ResourceTargetType? targetType,
    bool clearTargetType = false,
  }) {
    return UpdateFilters(
      status: clearStatus ? null : (status ?? this.status),
      targetType: clearTargetType ? null : (targetType ?? this.targetType),
    );
  }

  /// Builds the MongoDB query document for `ListUpdates`, or `null` when
  /// no filter is active.
  Map<String, dynamic>? toApiQuery() {
    if (isDefault) return null;
    final query = <String, dynamic>{};
    switch (status) {
      case UpdateStatus.failed:
        query['status'] = 'Complete';
        query['success'] = false;
      case UpdateStatus.success:
        query['status'] = 'Complete';
        query['success'] = true;
      case UpdateStatus.running:
        query['status'] = 'InProgress';
      case UpdateStatus.queued:
        query['status'] = 'Queued';
      case UpdateStatus.canceled:
        query['status'] = 'Canceled';
      case UpdateStatus.unknown || null:
        break;
    }
    if (targetType != null) {
      query['target.type'] = targetType!.apiType;
    }
    return query.isEmpty ? null : query;
  }

  List<UpdateListItem> apply(List<UpdateListItem> updates) {
    return updates
        .where((update) => status == null || update.status == status)
        .where(
          (update) => targetType == null || update.target?.type == targetType,
        )
        .toList();
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UpdateFilters &&
            other.status == status &&
            other.targetType == targetType;
  }

  @override
  int get hashCode => Object.hash(status, targetType);
}

class UpdateFiltersNotifier extends Notifier<UpdateFilters> {
  @override
  UpdateFilters build() => const UpdateFilters();

  UpdateFilters get filters => state;
  set filters(UpdateFilters value) => state = value;
}

final updateFiltersProvider =
    NotifierProvider<UpdateFiltersNotifier, UpdateFilters>(
      UpdateFiltersNotifier.new,
    );

/// Target types exposed in notification filter pickers.
const notificationFilterTargetTypes = <ResourceTargetType>[
  ResourceTargetType.server,
  ResourceTargetType.stack,
  ResourceTargetType.deployment,
  ResourceTargetType.build,
  ResourceTargetType.repo,
  ResourceTargetType.procedure,
  ResourceTargetType.action,
  ResourceTargetType.resourceSync,
];
