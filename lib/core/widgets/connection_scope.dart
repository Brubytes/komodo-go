import 'package:flutter/widgets.dart';

/// Expose only the active display name to headers and modal routes.
class ConnectionScope extends InheritedWidget {
  const ConnectionScope({required this.name, required super.child, super.key});

  final String? name;

  static String? nameOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ConnectionScope>()?.name;

  @override
  bool updateShouldNotify(ConnectionScope oldWidget) => oldWidget.name != name;
}
