import 'package:komodo_go/core/ui/app_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Identity of a Komodo resource family.
///
/// The first five values already key shared list filters. The remaining values
/// make all-resource selectors and name resolution feature-agnostic.
enum ResourceKind {
  servers('Server', 'Servers', AppIcons.server),
  stacks('Stack', 'Stacks', AppIcons.stacks),
  deployments('Deployment', 'Deployments', AppIcons.deployments),
  builds('Build', 'Builds', AppIcons.builds),
  repos('Repo', 'Repos', AppIcons.repos),
  procedures('Procedure', 'Procedures', AppIcons.procedures),
  actions('Action', 'Actions', AppIcons.actions),
  syncs('ResourceSync', 'Syncs', AppIcons.syncs),
  builders('Builder', 'Builders', AppIcons.factory),
  alerters('Alerter', 'Alerters', AppIcons.notifications),
  system('System', 'System', AppIcons.server),
  unknown('Resource', 'Resources', AppIcons.widgets);

  ResourceKind(this.variant, this.label, this.icon);

  final String variant;
  final String label;
  final IconData icon;
}

extension ResourceKindX on ResourceKind {
  String get singularLabel => switch (this) {
    ResourceKind.syncs => 'Sync',
    _ => variant,
  };

  static ResourceKind fromVariant(String value) {
    final normalized = value.trim().toLowerCase().replaceAll('_', '');
    return switch (normalized) {
      'system' => ResourceKind.system,
      'server' => ResourceKind.servers,
      'stack' => ResourceKind.stacks,
      'deployment' => ResourceKind.deployments,
      'build' => ResourceKind.builds,
      'repo' => ResourceKind.repos,
      'procedure' => ResourceKind.procedures,
      'action' => ResourceKind.actions,
      'resourcesync' => ResourceKind.syncs,
      'builder' => ResourceKind.builders,
      'alerter' => ResourceKind.alerters,
      _ => ResourceKind.unknown,
    };
  }
}
