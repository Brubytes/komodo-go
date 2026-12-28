import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:komodo_go/composition/resources/resource_catalog_provider.dart';
import 'package:komodo_go/composition/resources/resource_manage_actions.dart';
import 'package:komodo_go/composition/resources/resource_name_resolver_provider.dart';
import 'package:komodo_go/composition/servers/server_resources_section.dart';
import 'package:komodo_go/core/router/app_router.dart';
import 'package:komodo_go/features/actions/presentation/providers/actions_provider.dart';
import 'package:komodo_go/features/actions/presentation/views/action_detail_view.dart';
import 'package:komodo_go/features/notifications/data/models/resource_target.dart';
import 'package:komodo_go/features/notifications/presentation/providers/alerts_provider.dart';
import 'package:komodo_go/features/procedures/presentation/providers/procedures_provider.dart';
import 'package:komodo_go/features/procedures/presentation/views/procedure_detail_view.dart';
import 'package:komodo_go/features/servers/presentation/providers/servers_provider.dart';
import 'package:komodo_go/features/servers/presentation/views/server_detail_view.dart';
import 'package:komodo_go/shared/resources/models/resource_kind.dart';
import 'package:komodo_go/shared/resources/models/resource_metadata.dart';
import 'package:komodo_go/shared/resources/models/resource_option.dart';
import 'package:komodo_go/shared/resources/providers/resource_name_resolver_provider.dart';
import 'package:material_ui/material_ui.dart';

class AdvancedActionDetailView extends ConsumerWidget {
  const AdvancedActionDetailView({
    required this.actionId,
    required this.actionName,
    super.key,
  });

  final String actionId;
  final String actionName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final action = ref.watch(actionDetailProvider(actionId)).value;
    return ActionDetailView(
      actionId: actionId,
      actionName: actionName,
      manageGroups: [
        if (action != null)
          buildResourceManageGroup(
            context: context,
            ref: ref,
            metadata: ResourceMetadata(
              kind: ResourceKind.actions,
              id: action.id,
              name: action.name,
              description: action.description,
              template: action.template,
              tags: action.tags,
            ),
            onMutated: () {
              ref
                ..invalidate(actionsProvider)
                ..invalidate(actionDetailProvider(actionId));
            },
          ),
      ],
    );
  }
}

class AdvancedProcedureDetailView extends ConsumerWidget {
  const AdvancedProcedureDetailView({
    required this.procedureId,
    required this.procedureName,
    super.key,
  });

  final String procedureId;
  final String procedureName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final procedure = ref.watch(procedureDetailProvider(procedureId)).value;
    final resourceOptions =
        ref.watch(resourceOptionsProvider).value ?? const <ResourceOption>[];
    return ProviderScope(
      overrides: [
        resourceNameResolverProvider.overrideWith(
          (ref) => ref.watch(composedResourceNameResolverProvider),
        ),
      ],
      child: ProcedureDetailView(
        procedureId: procedureId,
        procedureName: procedureName,
        resourceOptions: resourceOptions,
        manageGroups: [
          if (procedure != null)
            buildResourceManageGroup(
              context: context,
              ref: ref,
              metadata: ResourceMetadata(
                kind: ResourceKind.procedures,
                id: procedure.id,
                name: procedure.name,
                description: procedure.description,
                template: procedure.template,
                tags: procedure.tags,
              ),
              onMutated: () {
                ref
                  ..invalidate(proceduresProvider)
                  ..invalidate(procedureDetailProvider(procedureId));
              },
            ),
        ],
      ),
    );
  }
}

class AdvancedServerDetailView extends ConsumerWidget {
  const AdvancedServerDetailView({
    required this.serverId,
    required this.serverName,
    super.key,
  });

  final String serverId;
  final String serverName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(serverDetailProvider(serverId)).value;
    final alertId = ref.watch(
      alertsProvider.select(
        (alerts) => alerts.value?.items
            .where(
              (alert) =>
                  !alert.resolved &&
                  alert.id.isNotEmpty &&
                  alert.target?.type == ResourceTargetType.server &&
                  alert.target?.id == serverId,
            )
            .firstOrNull
            ?.id,
      ),
    );
    return ServerDetailView(
      serverId: serverId,
      serverName: serverName,
      resources: ServerResourcesSection(serverId: serverId),
      onViewAlert: alertId == null
          ? null
          : () => context.push(
              '${AppRoutes.alertDetails}/${Uri.encodeComponent(alertId)}',
            ),
      manageGroups: [
        if (server != null)
          buildResourceManageGroup(
            context: context,
            ref: ref,
            metadata: ResourceMetadata(
              kind: ResourceKind.servers,
              id: server.id,
              name: server.name,
              description: server.description ?? '',
              template: server.template,
              tags: server.tags,
            ),
            onMutated: () {
              ref
                ..invalidate(serversProvider)
                ..invalidate(serverDetailProvider(serverId));
            },
          ),
      ],
    );
  }
}
