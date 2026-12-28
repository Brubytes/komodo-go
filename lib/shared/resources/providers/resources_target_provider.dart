import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'resources_target_provider.g.dart';

/// Resource families in the order the Komodo web UI lists them.
enum ResourceType {
  servers('Servers', AppIcons.server),
  swarms('Swarms', AppIcons.swarms),
  stacks('Stacks', AppIcons.stacks),
  deployments('Deployments', AppIcons.deployments),
  builds('Builds', AppIcons.builds),
  repos('Repos', AppIcons.repos),
  procedures('Procedures', AppIcons.procedures),
  actions('Actions', AppIcons.actions),
  syncs('Syncs', AppIcons.syncs),
  schedules('Schedules', AppIcons.schedules);

  ResourceType(this.label, this.icon);

  final String label;
  final IconData icon;
}

@Riverpod(keepAlive: true)
class ResourcesTarget extends _$ResourcesTarget {
  @override
  ResourceType? build() => null;

  ResourceType? get target => state;

  set target(ResourceType? value) {
    state = value;
  }

  void clear() {
    state = null;
  }
}
