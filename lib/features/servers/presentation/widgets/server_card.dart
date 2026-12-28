import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/widgets/detail/detail_pills.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card.dart';
import 'package:komodo_go/core/widgets/resource_list/resource_card_support.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:material_ui/material_ui.dart';

/// Card widget displaying server information.
class ServerCard extends StatelessWidget {
  const ServerCard({
    required this.server,
    required this.displayTags,
    this.onTap,
    super.key,
  });

  final Server server;
  final List<String> displayTags;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final state = server.info?.state ?? ServerState.unknown;
    final region = (server.info?.region ?? server.config?.region ?? '').trim();
    final version = (server.info?.version ?? '').trim();

    return ResourceCard(
      key: ValueKey('server_card_${server.id}'),
      title: server.name,
      icon: AppIcons.server,
      status: serverStatusSpec(state),
      meta: [
        if (server.address.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.network, label: server.address),
        if (region.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.mapPin, label: region),
        if (version.isNotEmpty)
          ResourceIconLabel(icon: AppIcons.package, label: version),
      ],
      pills: [
        if (server.template) const TextPill(label: 'Template'),
        ...resourceTagPills(displayTags),
      ],
      onTap: onTap,
    );
  }
}

/// State of a server in the web UI's words and colors.
ResourceStatusSpec serverStatusSpec(ServerState state) {
  final (label, icon) = switch (state) {
    ServerState.ok => ('Ok', AppIcons.ok),
    ServerState.notOk => ('Not Ok', AppIcons.error),
    ServerState.disabled => ('Disabled', AppIcons.paused),
    ServerState.unknown => ('Unknown', AppIcons.unknown),
  };
  return ResourceStatusSpec(
    label: label,
    icon: icon,
    tone: serverStateTone(state),
  );
}

PillTone serverStateTone(ServerState state) => switch (state) {
  ServerState.ok => PillTone.success,
  ServerState.notOk => PillTone.alert,
  ServerState.disabled => PillTone.info,
  ServerState.unknown => PillTone.unknown,
};

/// State color of the server with [id], or null while it is unknown.
PillTone? serverToneOf(Iterable<Server> servers, String? id) {
  for (final server in servers) {
    if (server.id == id) return serverStateTone(server.state);
  }
  return null;
}
