/// Health of a container as reported by its Docker healthcheck
/// (`ContainerListItem.health`, Komodo Core 2.4+).
enum ContainerHealth {
  /// No healthcheck configured, or reported by an older Komodo.
  none,
  starting,
  healthy,
  unhealthy;

  /// Parses Docker's health status (`""`, `none`, `starting`, `healthy`,
  /// `unhealthy`); anything else is [none].
  static ContainerHealth fromJson(Object? value) {
    if (value is! String) return ContainerHealth.none;
    return switch (value.trim().toLowerCase()) {
      'starting' => ContainerHealth.starting,
      'healthy' => ContainerHealth.healthy,
      'unhealthy' => ContainerHealth.unhealthy,
      _ => ContainerHealth.none,
    };
  }

  static String toJson(ContainerHealth value) => switch (value) {
    ContainerHealth.none => '',
    _ => value.name,
  };

  /// Whether the container has a healthcheck to report on.
  bool get isReported => this != ContainerHealth.none;

  String get label => switch (this) {
    ContainerHealth.none => 'No healthcheck',
    ContainerHealth.starting => 'Health starting',
    ContainerHealth.healthy => 'Healthy',
    ContainerHealth.unhealthy => 'Unhealthy',
  };
}
