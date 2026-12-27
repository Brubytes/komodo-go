import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/notifications/presentation/providers/notification_filters_provider.dart';

void main() {
  group('AlertFilters', () {
    test('default shows open alerts and history selects resolved alerts', () {
      const filters = AlertFilters();
      expect(filters.isDefault, isTrue);
      expect(filters.toApiQuery(), {'resolved': false});
      expect(filters.copyWith(unresolvedOnly: false).toApiQuery(), {
        'resolved': true,
      });
    });

    test('open alerts sort by severity then newest first', () {
      Alert alert(String id, int ts, String level, {bool resolved = false}) =>
          Alert.fromJson({
            'id': id,
            'ts': ts,
            'level': level,
            'resolved': resolved,
          });
      final items = [
        alert('older', 1, 'Warning'),
        alert('resolved', 5, 'Critical', resolved: true),
        alert('newer', 4, 'Warning'),
        alert('urgent', 2, 'Critical'),
        alert('ok', 3, 'Ok'),
      ];
      expect(const AlertFilters().apply(items).map((a) => a.id), [
        'urgent',
        'newer',
        'older',
        'ok',
      ]);
      expect(
        const AlertFilters(unresolvedOnly: false).apply(items).single.id,
        'resolved',
      );
    });

    test('builds Mongo query for unresolved, severity, and target type', () {
      const filters = AlertFilters(
        level: SeverityLevel.critical,
        targetType: ResourceTargetType.server,
      );
      expect(filters.isDefault, isFalse);
      expect(filters.toApiQuery(), <String, dynamic>{
        'resolved': false,
        'level': 'CRITICAL',
        'target.type': 'Server',
      });
    });

    test('supports value equality for Riverpod family keys', () {
      const a = AlertFilters(
        level: SeverityLevel.warning,
      );
      const b = AlertFilters(
        level: SeverityLevel.warning,
      );
      const c = AlertFilters(level: SeverityLevel.ok);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });

  group('UpdateFilters', () {
    test('default filters produce null API query', () {
      const filters = UpdateFilters();
      expect(filters.isDefault, isTrue);
      expect(filters.toApiQuery(), isNull);
    });

    test('maps failed status to Complete + success:false', () {
      const filters = UpdateFilters(
        status: UpdateStatus.failed,
        targetType: ResourceTargetType.stack,
      );
      expect(filters.toApiQuery(), <String, dynamic>{
        'status': 'Complete',
        'success': false,
        'target.type': 'Stack',
      });
    });

    test('maps running, queued, and success statuses', () {
      expect(
        const UpdateFilters(status: UpdateStatus.running).toApiQuery(),
        <String, dynamic>{'status': 'InProgress'},
      );
      expect(
        const UpdateFilters(status: UpdateStatus.queued).toApiQuery(),
        <String, dynamic>{'status': 'Queued'},
      );
      expect(
        const UpdateFilters(status: UpdateStatus.success).toApiQuery(),
        <String, dynamic>{'status': 'Complete', 'success': true},
      );
    });

    test('supports value equality for Riverpod family keys', () {
      const a = UpdateFilters(
        status: UpdateStatus.failed,
        targetType: ResourceTargetType.deployment,
      );
      const b = UpdateFilters(
        status: UpdateStatus.failed,
        targetType: ResourceTargetType.deployment,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });
  });
}
