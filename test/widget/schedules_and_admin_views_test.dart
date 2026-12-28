import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/core/error/failures.dart';
import 'package:komodo_go/features/admin/data/models/admin_models.dart';
import 'package:komodo_go/features/admin/data/repositories/admin_repository.dart';
import 'package:komodo_go/features/admin/presentation/providers/admin_provider.dart';
import 'package:komodo_go/features/admin/presentation/views/core_maintenance_view.dart';
import 'package:komodo_go/features/admin/presentation/views/onboarding_keys_view.dart';
import 'package:komodo_go/features/admin/presentation/views/users_groups_view.dart';
import 'package:komodo_go/features/schedules/data/models/schedule.dart';
import 'package:komodo_go/features/schedules/presentation/providers/schedules_provider.dart';
import 'package:komodo_go/features/schedules/presentation/views/schedules_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockAdminRepository extends Mock implements AdminRepository;

class _FakeSchedules extends Schedules {
  _FakeSchedules(this._items);
  final List<ScheduleItem> _items;

  @override
  Future<List<ScheduleItem>> build() async => _items;
}

void main() {
  testWidgets('SchedulesView filters All, Enabled, and Errors', (tester) async {
    final items = [
      const ScheduleItem(
        targetType: ScheduleTargetType.procedure,
        targetId: 'p-1',
        name: 'Nightly Backup',
        schedule: 'Every day at 01:00',
        enabled: true,
      ),
      const ScheduleItem(
        targetType: ScheduleTargetType.action,
        targetId: 'a-1',
        name: 'Broken Cron',
        schedule: 'bad expr',
        enabled: true,
        scheduleError: 'Invalid cron expression',
      ),
      const ScheduleItem(
        targetType: ScheduleTargetType.action,
        targetId: 'a-2',
        name: 'Paused Job',
        schedule: '0 4 * * 0',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          schedulesProvider.overrideWith(() => _FakeSchedules(items)),
        ],
        child: const MaterialApp(home: SchedulesView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All (3)'), findsOneWidget);
    expect(find.text('Enabled (2)'), findsOneWidget);
    expect(find.text('Errors (1)'), findsOneWidget);
    expect(find.text('Nightly Backup'), findsOneWidget);
    expect(find.text('Paused Job'), findsOneWidget);

    await tester.tap(find.text('Errors (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Broken Cron'), findsOneWidget);
    expect(find.text('Invalid cron expression'), findsOneWidget);
    expect(find.text('Nightly Backup'), findsNothing);
  });

  testWidgets('UsersGroupsView switches between Users and Groups', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminUsersProvider.overrideWith(
            (_) async => const [
              KomodoUser(
                id: 'u-1',
                username: 'admin',
                superAdmin: true,
                admin: true,
              ),
              KomodoUser(
                id: 'u-2',
                username: 'ci-bot',
                configType: 'Service',
                serviceDescription: 'CI deployments',
              ),
            ],
          ),
          adminUserGroupsProvider.overrideWith(
            (_) async => const [
              KomodoUserGroup(
                id: 'g-1',
                name: 'Platform Ops',
                users: ['u-1'],
              ),
            ],
          ),
        ],
        child: const MaterialApp(home: UsersGroupsView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Users (2)'), findsOneWidget);
    expect(find.text('Groups (1)'), findsOneWidget);
    expect(find.text('admin'), findsOneWidget);
    expect(find.text('ci-bot'), findsOneWidget);

    await tester.tap(find.text('Groups (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Platform Ops'), findsOneWidget);
  });

  testWidgets('a failed permission change is visible above the user sheet', (
    tester,
  ) async {
    final repository = _MockAdminRepository();
    when(
      () => repository.updateUserBasePermissions(
        userId: 'u-2',
        createServerPermissions: true,
      ),
    ).thenAnswer((_) async => const Left(Failure.server(message: 'nope')));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(repository),
          adminUsersProvider.overrideWith(
            (_) async => const [KomodoUser(id: 'u-2', username: 'jo')],
          ),
          adminUserGroupsProvider.overrideWith((_) async => const []),
        ],
        child: const MaterialApp(home: UsersGroupsView()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('jo'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create servers'));
    await tester.tap(find.text('Create servers'));
    await tester.pumpAndSettle();

    expect(find.textContaining('nope'), findsOneWidget);
    expect(find.textContaining('nope').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'OnboardingKeysView renders Core public key and onboarding keys',
    (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            komodoCoreInfoProvider.overrideWith(
              (_) async => const KomodoCoreInfo(
                title: 'Core',
                publicKey: 'MCowCorePubKey123',
              ),
            ),
            onboardingKeysProvider.overrideWith(
              (_) async => const [
                OnboardingKey(
                  publicKey: 'MCowNodeKey123',
                  name: 'eu-nodes',
                  onboarded: ['srv-1'],
                  createBuilder: true,
                ),
              ],
            ),
          ],
          child: const MaterialApp(home: OnboardingKeysView()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Core public key'), findsOneWidget);
      expect(find.text('eu-nodes'), findsOneWidget);
      expect(find.text('Rotate all server keys'), findsOneWidget);
    },
  );

  testWidgets('CoreMaintenanceView renders Core info and maintenance cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          komodoCoreInfoProvider.overrideWith(
            (_) async => const KomodoCoreInfo(
              title: 'Komodo Production',
              monitoringInterval: '15-sec',
              timezone: 'Europe/Brussels',
            ),
          ),
        ],
        child: const MaterialApp(home: CoreMaintenanceView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Komodo Production'), findsOneWidget);
    expect(find.text('15-sec'), findsOneWidget);
    expect(find.text('Backup Core database'), findsOneWidget);
    expect(find.text('Clear repo cache'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Export resources to TOML'),
      200,
    );
    expect(find.text('Export resources to TOML'), findsOneWidget);
  });
}
