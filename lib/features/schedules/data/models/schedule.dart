/// Schedule models returned by Komodo's `ListSchedules` RPC.
library;

enum ScheduleTargetType {
  procedure('Procedure'),
  action('Action'),
  unknown('Unknown');

  ScheduleTargetType(this.label);
  final String label;

  static ScheduleTargetType fromApi(String? value) {
    return switch (value?.trim().toLowerCase()) {
      'procedure' => ScheduleTargetType.procedure,
      'action' => ScheduleTargetType.action,
      _ => ScheduleTargetType.unknown,
    };
  }
}

class ScheduleItem {
  const ScheduleItem({
    required this.targetType,
    required this.targetId,
    required this.name,
    required this.schedule,
    this.scheduleFormat = 'English',
    this.enabled = false,
    this.scheduleTimezone = '',
    this.lastRunAt,
    this.nextScheduledRun,
    this.scheduleError,
    this.tags = const [],
  });

  factory ScheduleItem.fromJson(Map<String, dynamic> json) {
    final target = json['target'];
    var targetId = '';
    var targetType = ScheduleTargetType.unknown;
    if (target is Map) {
      targetType = ScheduleTargetType.fromApi(target['type']?.toString());
      targetId = target['id']?.toString() ?? '';
    }
    return ScheduleItem(
      targetType: targetType,
      targetId: targetId,
      name: json['name'] as String? ?? '',
      scheduleFormat: json['schedule_format'] as String? ?? 'English',
      schedule: json['schedule'] as String? ?? '',
      enabled: json['enabled'] == true,
      scheduleTimezone: json['schedule_timezone'] as String? ?? '',
      lastRunAt: (json['last_run_at'] as num?)?.toInt(),
      nextScheduledRun: (json['next_scheduled_run'] as num?)?.toInt(),
      scheduleError: _nonEmptyString(json['schedule_error']),
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }

  final ScheduleTargetType targetType;
  final String targetId;
  final String name;
  final String scheduleFormat;
  final String schedule;
  final bool enabled;
  final String scheduleTimezone;
  final int? lastRunAt;
  final int? nextScheduledRun;
  final String? scheduleError;
  final List<String> tags;

  bool get hasError => scheduleError != null && scheduleError!.isNotEmpty;
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
