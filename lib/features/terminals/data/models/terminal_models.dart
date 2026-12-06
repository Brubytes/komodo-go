/// Models for Komodo Core 2.x interactive terminals.
library;

import 'package:flutter/foundation.dart';

enum TerminalTargetKind { server, container, stack, deployment }

@immutable
class TerminalTarget {
  const TerminalTarget._({
    required this.kind,
    this.server,
    this.container,
    this.stack,
    this.service,
    this.deployment,
  });

  const TerminalTarget.server({required String server})
    : this._(kind: TerminalTargetKind.server, server: server);

  const TerminalTarget.container({
    required String server,
    required String container,
  }) : this._(
         kind: TerminalTargetKind.container,
         server: server,
         container: container,
       );

  const TerminalTarget.stack({
    required String stack,
    required String service,
  }) : this._(kind: TerminalTargetKind.stack, stack: stack, service: service);

  const TerminalTarget.deployment({required String deployment})
    : this._(kind: TerminalTargetKind.deployment, deployment: deployment);

  final TerminalTargetKind kind;
  final String? server;
  final String? container;
  final String? stack;
  final String? service;
  final String? deployment;

  String get defaultShell =>
      kind == TerminalTargetKind.container ? 'sh' : 'bash';

  String get displayLabel => switch (kind) {
    TerminalTargetKind.server => server ?? 'Server',
    TerminalTargetKind.container => container ?? 'Container',
    TerminalTargetKind.stack => '${stack ?? 'Stack'}/${service ?? ''}',
    TerminalTargetKind.deployment => deployment ?? 'Deployment',
  };

  Map<String, dynamic> toJson() => switch (kind) {
    TerminalTargetKind.server => <String, dynamic>{
      'type': 'Server',
      'params': <String, dynamic>{'server': server},
    },
    TerminalTargetKind.container => <String, dynamic>{
      'type': 'Container',
      'params': <String, dynamic>{'server': server, 'container': container},
    },
    TerminalTargetKind.stack => <String, dynamic>{
      'type': 'Stack',
      'params': <String, dynamic>{'stack': stack, 'service': service},
    },
    TerminalTargetKind.deployment => <String, dynamic>{
      'type': 'Deployment',
      'params': <String, dynamic>{'deployment': deployment},
    },
  };

  /// Serializes the target into Komodo's `serde_qs` bracket query format
  /// (with literal unencoded `[` and `]`, which Komodo Core requires).
  String toRawQueryString() {
    String enc(String? value) => Uri.encodeQueryComponent(value ?? '');
    return switch (kind) {
      TerminalTargetKind.server =>
        'target[type]=Server&target[params][server]=${enc(server)}',
      TerminalTargetKind.container =>
        'target[type]=Container&target[params][server]=${enc(server)}&target[params][container]=${enc(container)}',
      TerminalTargetKind.stack =>
        'target[type]=Stack&target[params][stack]=${enc(stack)}&target[params][service]=${enc(service)}',
      TerminalTargetKind.deployment =>
        'target[type]=Deployment&target[params][deployment]=${enc(deployment)}',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is TerminalTarget &&
      other.kind == kind &&
      other.server == server &&
      other.container == container &&
      other.stack == stack &&
      other.service == service &&
      other.deployment == deployment;

  @override
  int get hashCode =>
      Object.hash(kind, server, container, stack, service, deployment);
}

class TerminalInfo {
  const TerminalInfo({
    required this.name,
    this.command = '',
    this.storedSizeKb = 0,
    this.createdAt = 0,
  });

  factory TerminalInfo.fromJson(Map<String, dynamic> json) {
    return TerminalInfo(
      name: json['name'] as String? ?? '',
      command: json['command'] as String? ?? '',
      storedSizeKb: (json['stored_size_kb'] as num?)?.toDouble() ?? 0,
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
    );
  }

  final String name;
  final String command;
  final double storedSizeKb;
  final int createdAt;
}
