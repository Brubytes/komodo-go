import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:komodo_go/core/utils/byte_format.dart';
import 'package:komodo_go/core/widgets/detail/detail_widgets.dart';
import 'package:komodo_go/core/widgets/main_app_bar.dart';
import 'package:komodo_go/features/servers/data/models/server.dart';
import 'package:komodo_go/features/servers/data/models/system_information.dart';
import 'package:komodo_go/features/servers/data/models/system_stats.dart';
import 'package:komodo_go/features/servers/presentation/widgets/server_card.dart';
import 'package:material_ui/material_ui.dart';

/// App bar status line for a server: state plus periphery version.
MainAppBarStatus? serverAppBarStatus({
  required Server? server,
  required Server? listServer,
}) {
  final source = listServer ?? server;
  if (source?.info == null) return null;
  final state = source!.state;
  final version = _serverVersion(server: server, listServer: listServer);
  return MainAppBarStatus(
    label: serverStatusSpec(state).label,
    detail: state == ServerState.notOk
        ? 'Unreachable'
        : version == null
        ? null
        : 'v$version',
    tone: serverStateTone(state),
  );
}

String? _serverVersion({
  required Server? server,
  required Server? listServer,
}) {
  final version = (listServer?.info?.version.isNotEmpty ?? false)
      ? listServer!.info!.version
      : server?.info?.version;
  if (version == null || version.isEmpty) return null;
  return version.startsWith('v') ? version.substring(1) : version;
}

/// Whether Core currently gets no stats from the server.
bool isServerOffline(ServerState? state) =>
    state == ServerState.notOk || state == ServerState.disabled;

class ServerHeader extends StatelessWidget {
  const ServerHeader({
    required this.server,
    required this.listServer,
    required this.stats,
    required this.systemInformation,
    super.key,
  });

  final Server? server;
  final Server? listServer;
  final SystemStats? stats;
  final SystemInformation? systemInformation;

  @override
  Widget build(BuildContext context) {
    final stats = this.stats;
    final cores = systemInformation?.coreCount;
    final load = stats?.loadAverage?.one;
    final address = serverAddress(server, listServer);
    final offline = isServerOffline((listServer ?? server)?.state);

    return DetailResourceHeader(
      facts: [
        if (address.isNotEmpty && (offline || stats == null))
          DetailFact(
            icon: AppIcons.globe,
            label: 'Address',
            value: address,
            fullValue: address,
          ),
        if (offline)
          const DetailFact(
            icon: AppIcons.stats,
            label: 'Stats',
            value: 'No current stats',
          )
        else if (cores != null)
          DetailFact(
            icon: AppIcons.cpu,
            label: 'CPU',
            value: '$cores ${cores == 1 ? 'Core' : 'Cores'}',
          ),
        if (load != null)
          DetailFact(
            icon: AppIcons.stats,
            label: 'Load (1m)',
            value: load.toStringAsFixed(2),
          ),
        if (stats != null && stats.memTotalGb > 0)
          DetailFact(
            icon: AppIcons.memory,
            label: 'Memory',
            value: formatGigabytes(stats.memTotalGb),
          ),
        if (stats != null && stats.diskTotalGb > 0)
          DetailFact(
            icon: AppIcons.hardDrive,
            label: 'Disk',
            value: formatGigabytes(stats.diskTotalGb),
          ),
      ],
      tags: server?.tags ?? const <String>[],
      description: server?.description,
    );
  }
}

String serverAddress(Server? server, Server? listServer) {
  final listed = listServer?.address ?? '';
  return listed.isNotEmpty ? listed : server?.address ?? '';
}
