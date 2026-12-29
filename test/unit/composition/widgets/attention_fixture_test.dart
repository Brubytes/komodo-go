import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:komodo_go/composition/home/home_attention_provider.dart';
import 'package:komodo_go/features/actions/data/models/action.dart';
import 'package:komodo_go/features/builds/data/models/build.dart';
import 'package:komodo_go/features/deployments/data/models/deployment.dart';
import 'package:komodo_go/features/notifications/data/models/alert.dart';
import 'package:komodo_go/features/notifications/data/models/update_list_item.dart';
import 'package:komodo_go/features/procedures/data/models/procedure.dart';
import 'package:komodo_go/features/repos/data/models/repo.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/stacks/data/models/stack.dart';
import 'package:komodo_go/features/syncs/data/models/sync.dart';

/// The widgets repeat the dashboard's rules in Swift and Kotlin. All three are
/// tested against this fixture (`RunnerTests.swift`, `AttentionTest.kt`).
void main() {
  test('the dashboard agrees with the fixture shared with the widgets', () {
    final fixture = jsonDecode(
      File('test/fixtures/widgets/attention.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final input = fixture['input'] as Map<String, dynamic>;
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) => [
      for (final item in input[key] as List<dynamic>)
        parse(item as Map<String, dynamic>),
    ];

    final snapshot = buildHomeAttention(
      now: DateTime.fromMillisecondsSinceEpoch(input['now'] as int),
      servers: list('ListServers', Server.fromJson),
      stacks: list('ListStacks', StackListItem.fromJson),
      deployments: list('ListDeployments', Deployment.fromJson),
      builds: list('ListBuilds', BuildListItem.fromJson),
      repos: list('ListRepos', RepoListItem.fromJson),
      procedures: list('ListProcedures', ProcedureListItem.fromJson),
      actions: list('ListActions', ActionListItem.fromJson),
      syncs: list('ListResourceSyncs', ResourceSyncListItem.fromJson),
      alerts: list('alerts', Alert.fromJson),
      updates: list('updates', UpdateListItem.fromJson),
      dismissedUpdateIds: {
        for (final id in input['dismissedUpdateIds'] as List<dynamic>)
          id as String,
      },
    );

    // A failed update carries the operation here; its row resolves the name.
    String title(HomeAttentionItem item) {
      final target = item.updateTarget;
      if (target == null) return item.title;
      return (input['ListStacks'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .firstWhere((s) => s['id'] == target.id)['name']
          as String;
    }

    Uri? uri(Object? route) => route == null ? null : Uri.parse('$route');
    final expected = (fixture['expected'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(
      [
        for (final item in snapshot.items)
          (
            title(item),
            item.reason,
            item.isCritical,
            item.timestamp?.millisecondsSinceEpoch,
            uri(item.route)?.path,
            uri(item.route)?.queryParameters['name'],
          ),
      ],
      [
        for (final item in expected)
          (
            item['title'],
            item['reason'],
            item['critical'],
            item['since'],
            uri(item['route'])?.path,
            uri(item['route'])?.queryParameters['name'],
          ),
      ],
    );
  });
}
