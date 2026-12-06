import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/core/api/api_client.dart';
import 'package:komodo_go/core/api/komodo_api_capabilities.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:komodo_go/features/schedules/data/repositories/schedule_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements KomodoApiClient;

class _FakeRpcRequest extends Fake implements RpcRequest<dynamic>;

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeRpcRequest());
  });

  group('ScheduleRepository', () {
    late _MockApiClient client;
    late ScheduleRepository repository;

    setUp(() {
      client = _MockApiClient();
      repository = ScheduleRepository(client);
      when(
        () => client.capabilities,
      ).thenReturn(KomodoApiCapabilities.v23AndNewer);
    });

    test('listSchedules parses Procedure and Action schedules', () async {
      when(() => client.read(any())).thenAnswer(
        (_) async => [
          {
            'target': {'type': 'Procedure', 'id': 'proc-1'},
            'name': 'Backup Core Database',
            'schedule_format': 'English',
            'schedule': 'Every day at 01:00',
            'enabled': true,
            'schedule_timezone': 'UTC',
            'last_run_at': 1700000000000,
            'next_scheduled_run': 1700086400000,
            'schedule_error': null,
            'tags': ['tag-1'],
          },
          {
            'target': {'type': 'Action', 'id': 'act-1'},
            'name': 'Broken Job',
            'schedule_format': 'Cron',
            'schedule': 'invalid',
            'enabled': true,
            'schedule_error': 'Invalid cron expression',
          },
        ],
      );

      final result = await repository.listSchedules();
      final items = result.fold((f) => fail('Got $f'), (v) => v);

      expect(items, hasLength(2));
      expect(items.first.targetType, ScheduleTargetType.procedure);
      expect(items.first.targetId, 'proc-1');
      expect(items.first.hasError, isFalse);
      expect(items.last.targetType, ScheduleTargetType.action);
      expect(items.last.hasError, isTrue);

      final req =
          verify(() => client.read(captureAny())).captured.single
              as RpcRequest<dynamic>;
      expect(req.type, 'ListSchedules');
      expect((req.params as Map<String, dynamic>)['page'], 0);
    });

    test('listSchedules reads every page on Core 2.3+', () async {
      Map<String, dynamic> item(int i) => {
        'target': {'type': 'Procedure', 'id': 'proc-$i'},
        'name': 'Schedule $i',
        'schedule_format': 'Cron',
        'schedule': '0 0 * * *',
        'enabled': true,
      };
      when(() => client.read(any())).thenAnswer((invocation) async {
        final request =
            invocation.positionalArguments.single as RpcRequest<dynamic>;
        final page = (request.params as Map<String, dynamic>)['page'] as int;
        if (page == 0) return List<dynamic>.generate(50, item);
        return [item(50)];
      });

      final result = await repository.listSchedules();
      final items = result.fold((f) => fail('Got $f'), (v) => v);

      expect(items, hasLength(51));
      verify(() => client.read(any())).called(2);
    });

    test('listSchedules sends one unpaginated request on Core 2.2', () async {
      when(() => client.capabilities).thenReturn(KomodoApiCapabilities.v22);
      when(() => client.read(any())).thenAnswer((_) async => <dynamic>[]);

      await repository.listSchedules();

      final req =
          verify(() => client.read(captureAny())).captured.single
              as RpcRequest<dynamic>;
      expect(req.params, isNot(contains('page')));
    });
  });
}
